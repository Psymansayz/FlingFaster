-- Boxes drawn over the game's Fish Flingers interfaces: outlines on the buttons to click next,
-- text-based messages to the player, a cover over Cast while a big fish is hooked and the quick-cast indicator.

local GameIds = require("src/data/game_ids")
local Tackle = require("src/data/tackle")
local Solver = require("src/game/solver")
local ErrorReport = require("src/error_report")

local ControlOverlay = {}

local OUTLINE_RGBA = 0xFFD200FF
local OUTLINE_THICKNESS = -2
-- The Ratings button highlight and message flash and pulse as they're easy to miss during gameplay.
local FLASH_SECONDS = 0.3
local FLASH_RGBA = 0xFFFFFFFF
local FLASH_THICKNESS = -3
local FLASH_GROW = 3
local MESSAGE_FONT = id.Font.MUSEO_SANS_15PT_BOLD
local FLASH_FONT = id.Font.MUSEO_SANS_19PT_BOLD
local FLASH_LINE_HEIGHT = 26 -- a line of the larger font
local GUARD_RGBA = 0x7A1010E6
local QUICK_CAST_RGBA = 0x30FF30FF
local QUICK_CAST_MARGIN = 6
local QUICK_CAST_SECONDS = 0.6
local QUICK_CAST_DRAW = "fishflingers_quick_cast"
local MOVE_WATCH = "fishflingers_move_watch"
local CAST_CLICK = "fishflingers_cast_click"
local RATINGS_MESSAGE = "OPEN RATINGS"
local HINT_MESSAGE = "GET HINT"
local SHARE_LABEL = "Hint to share:"
local MESSAGE_LINE_HEIGHT = 20 -- a line of the message's font
local MESSAGE_WIDTH = 220 -- centred on the minigames button

local layer = nil
local outlines = {} -- reused outline rectangles
local outlinedButtons = {} -- the component ids to outline, in outline order
local shownTackle = nil -- the tackle the outlines lead to
local atHabitat = false -- standing in the habitat the tackle is for: Cast is outlined only there
local castNeeded = false -- arrived at the habitat, with no Cast click, catch or change of the line's tackle since
local castListened = false -- whether the Cast click listener was subscribed
local ratingsWanted = false
local ratingsBox = nil -- the Ratings button's own outline, which flashes
local flashed, flashSeconds = false, 0
local messageFlashed = false -- whether the message has the flashed look (only the ratings message flashes)
local destination = nil -- the habitat the player is being sent to, while they are away from it
local sharing = false -- in the waiting area, where the player's hint is shown for sharing
local shareText = nil -- the player's hint as typed shorthand to share it, once the fisherman has given it
local hintsOpen = false -- whether the fisherman gives hints yet (at 4:30 left on the countdown)
local guard = nil
local guardShown = false
local bigFishHooked = false
local quickCastBox = nil
local message = nil
local shareMessage = nil
local shownTexts = {} -- each text's content as last written
local buttonHidden = false -- whether the plugin hid the game's minigames button under the message
local lineHidden = false -- whether the plugin hid the game's no-minigame line under the hint
local scrollers = {} -- the scrolling layers the boxes were last placed in, by id, each with its scroll and size then
local watched = {} -- the components the boxes were last placed by, with whether each was loaded and shown, and its box
local placed = {} -- each rectangle's last written x, y, width, height and hidden
local watchingMoves = false
local onDraw -- the move watch, set below ControlOverlay.reposition

local function setPlacement(rectangle, x, y, width, height)
    local last = placed[rectangle]
    if last.hidden or last.x ~= x or last.y ~= y or last.width ~= width or last.height ~= height then
        rectangle:SetPos(x, y)
        rectangle:SetSize(width, height)
        if last.hidden then rectangle.hidden = false end
        placed[rectangle] = { x = x, y = y, width = width, height = height, hidden = false }
    end
end

local function hide(rectangle)
    if not placed[rectangle].hidden then
        rectangle.hidden = true
        placed[rectangle].hidden = true
    end
end

local function newOutline(rgba)
    local rectangle = ui.Rectangle.new(layer)
    rectangle.rgba = rgba
    rectangle.fill = false
    rectangle.outlineThickness = OUTLINE_THICKNESS
    rectangle.hidden = true
    placed[rectangle] = { hidden = true }
    return rectangle
end

-- Where the component shows on screen, as edges (left, top, right, bottom). A panel too
-- small for its buttons scrolls them, and the game's xyGlobal ignores that scroll, so each scrolling layer's scroll is
-- taken off and the component is cut to what the layer shows. The layers are kept so the move watch notices a scroll.
local function visibleEdges(componentID)
    local component = ui.Interfaces:GetComponent(componentID)
    if component == nil or not component.visibleGlobal then return nil end
    local scrolling = {} -- the scrolling layers the component is in, innermost first
    local ancestor = component.parent
    while ancestor ~= nil do
        if ancestor.scrollable then scrolling[#scrolling + 1] = ancestor end
        ancestor = ancestor.parent
    end
    local scrollX, scrollY = 0, 0
    local left, top, right, bottom = -math.huge, -math.huge, math.huge, math.huge
    for index = #scrolling, 1, -1 do
        local scroller = scrolling[index]
        local corner = scroller.xyGlobal
        local x, y = corner.x - scrollX, corner.y - scrollY
        left, top = math.max(left, x), math.max(top, y)
        right, bottom = math.min(right, x + scroller.width), math.min(bottom, y + scroller.height)
        scrollX, scrollY = scrollX + scroller.scrollX, scrollY + scroller.scrollY
        local scrollerKey = scroller.interfaceID .. ":" .. scroller.staticID .. ":" .. scroller.dynamicID
        scrollers[scrollerKey] = {
            layer = scroller, x = scroller.scrollX, y = scroller.scrollY,
            width = scroller.width, height = scroller.height,
        }
    end
    local position = component.xyGlobal
    local x, y = position.x - scrollX, position.y - scrollY
    left, top = math.max(left, x), math.max(top, y)
    right, bottom = math.min(right, x + component.width), math.min(bottom, y + component.height)
    if right <= left or bottom <= top then return nil end
    return left, top, right, bottom
end

-- Returns the visible part of the button as a box relative to the overlay layer, or nil while none of it shows.
local function buttonBox(componentID)
    local left, top, right, bottom = visibleEdges(componentID)
    if left == nil then return nil end
    local origin = layer.xyGlobal
    return left - origin.x, top - origin.y, right - left, bottom - top
end

-- Places the rectangle over the component's visible part, grown by grow on each side (0 if nil).
local function placeOver(rectangle, componentID, grow)
    local x, y, width, height = buttonBox(componentID)
    if x == nil then return hide(rectangle) end
    grow = grow or 0
    setPlacement(rectangle, x - grow, y - grow, width + grow * 2, height + grow * 2)
end

local function newMessage(maxLines)
    local text = ui.Text.new(layer)
    text.font = MESSAGE_FONT
    text.rgba = OUTLINE_RGBA
    text.isShadowed = true
    text.maxLines = maxLines
    text.alignHorizontal = ui.AlignMode.CENTRE
    text.alignVertical = ui.AlignMode.CENTRE
    text.clickthrough = true
    text.hidden = true
    placed[text] = { hidden = true }
    return text
end

local function messageText()
    if ratingsWanted then return RATINGS_MESSAGE end
    if destination ~= nil then return "GO TO " .. string.upper(Tackle.HABITATS[destination]) end
    return nil
end

local function shareMessageText()
    if not sharing then return nil end
    if shareText == nil then
        if not hintsOpen then return nil end
        return HINT_MESSAGE, 1
    end
    return SHARE_LABEL .. "<br>" .. shareText, 2
end

local function setText(text, content)
    if shownTexts[text] ~= content then
        text.content = content
        shownTexts[text] = content
    end
end

-- The minigames button reads as not visible while the plugin hides it, so its parent's visibility is read then.
local function isShown(component, componentID)
    if componentID == GameIds.minigamesButton and buttonHidden then return component.parent.visibleGlobal end
    return component.visibleGlobal
end

-- The minigames button's screen box, or nil while it isn't shown.
local function minigamesButtonBox()
    local button = ui.Interfaces:GetComponent(GameIds.minigamesButton)
    if button == nil or not isShown(button, GameIds.minigamesButton) then return nil end
    local position = button.xyGlobal
    return position.x, position.y, button.width, button.height
end

-- Hides the minigames button while the message covers it, and shows it again only if the plugin hid it. A button the
-- game builds again comes back shown, so its own state is checked each time.
local function hideMinigamesButton(hidden)
    local button = ui.Interfaces:GetComponent(GameIds.minigamesButton)
    if button == nil then return end
    if hidden and not button.hidden then
        button.hidden = true
        buttonHidden = true
    elseif not hidden and buttonHidden then
        button.hidden = false
        buttonHidden = false
    end
end

local function noMinigameLine()
    local buildLayer = ui.Interfaces:GetComponent(GameIds.minigameBuildLayer)
    return buildLayer and buildLayer:GetChild(0, 0)
end

-- Hides the game's line saying no minigame is active while the hint text shows over it.
local function hideNoMinigameLine()
    local line = noMinigameLine()
    if line ~= nil and not line.hidden then
        line.hidden = true
        lineHidden = true
    end
end

-- The message is centred on the position of the game's minigames button, which it hides.
local function placeMessage()
    local text = messageText()
    local buttonX, buttonY, buttonWidth, buttonHeight
    if text ~= nil then buttonX, buttonY, buttonWidth, buttonHeight = minigamesButtonBox() end
    hideMinigamesButton(buttonX ~= nil)
    if buttonX == nil then
        hide(message)
        return
    end
    setText(message, text)
    local flash = ratingsWanted and flashed
    if messageFlashed ~= flash then
        messageFlashed = flash
        message.rgba = flash and FLASH_RGBA or OUTLINE_RGBA
        message.font = flash and FLASH_FONT or MESSAGE_FONT
    end
    local height = flash and FLASH_LINE_HEIGHT or MESSAGE_LINE_HEIGHT
    local origin = layer.xyGlobal
    setPlacement(message, buttonX + (buttonWidth - MESSAGE_WIDTH) // 2 - origin.x,
        buttonY + (buttonHeight - height) // 2 - origin.y, MESSAGE_WIDTH, height)
end

-- In the waiting area the minigame window holds only the game's line saying no minigame is active, so the hint to
-- share stands in its middle.
local function placeShareMessage()
    local text, lines = shareMessageText()
    local window = ui.Interfaces:GetComponent(GameIds.minigameWindow)
    local shown = text ~= nil and window ~= nil and window.visibleGlobal
    if shown then hideNoMinigameLine() end
    if not shown then
        hide(shareMessage)
        return
    end
    setText(shareMessage, text)
    local height = lines * MESSAGE_LINE_HEIGHT
    local position, origin = window.xyGlobal, layer.xyGlobal
    setPlacement(shareMessage, position.x - origin.x, position.y + (window.height - height) // 2 - origin.y,
        window.width, height)
end

-- The big fish guard that covers the cast button and eats clicks.
local function newGuard(parent)
    local cover = ui.Layer.new(parent)
    cover.clickthrough = false
    cover.enabled = true
    cover:Subscribe(ui.Hook.ONCLICK, function() return false end)
    cover.hidden = true
    placed[cover] = { hidden = true }
    local colour = ui.Rectangle.new(cover)
    colour:SetSize(0, 0, 1.0, 1.0)
    colour.fill = true
    colour.rgba = GUARD_RGBA
    colour.clickthrough = true
    return cover
end

-- The boxes are in a layer of their own in GameIds.uiLayer (the guard beside it), over the game's interfaces but
-- under the full-screen dialogue.
function ControlOverlay.open()
    if layer ~= nil then return end
    local parent = ui.Interfaces:GetComponent(GameIds.uiLayer)
    layer = ui.Layer.new(parent)
    layer:SetSize(0, 0, 1.0, 1.0)
    layer.clickthrough = true
    quickCastBox = newOutline(QUICK_CAST_RGBA)
    ratingsBox = newOutline(OUTLINE_RGBA)
    message = newMessage(1)
    shareMessage = newMessage(2)
    guard = newGuard(parent)
end

local function watchMoves(wanted)
    if watchingMoves == wanted then return end
    watchingMoves = wanted
    if wanted then Event.Draw.Subscribe(MOVE_WATCH, onDraw) else Event.Draw.Unsubscribe(MOVE_WATCH) end
end

function ControlOverlay.close()
    Event.Draw.Unsubscribe(QUICK_CAST_DRAW)
    local cast, listened = ui.Interfaces:GetComponent(GameIds.castButton), castListened
    castListened = false
    if listened and cast ~= nil then pcall(function() cast:Unsubscribe(ui.Hook.ONCLICK, CAST_CLICK) end) end
    watchMoves(false)
    hideMinigamesButton(false)
    buttonHidden = false
    local line = lineHidden and noMinigameLine()
    if line then line.hidden = false end
    lineHidden = false
    if layer ~= nil then layer:Destroy() end
    if guard ~= nil then guard:Destroy() end
    layer, guard, quickCastBox, message, shareMessage, guardShown, bigFishHooked = nil, nil, nil, nil, nil, false, false
    outlines, outlinedButtons, placed, shownTackle, atHabitat, castNeeded = {}, {}, {}, nil, false, false
    ratingsWanted, ratingsBox, flashed, flashSeconds, messageFlashed = false, nil, false, 0, false
    destination, sharing, shareText, hintsOpen, shownTexts, scrollers, watched = nil, false, nil, false, {}, {}, {}
end

local function watch(componentID)
    local component = ui.Interfaces:GetComponent(componentID)
    local anchor = { id = componentID, loaded = component ~= nil }
    if component ~= nil then
        local position = component.xyGlobal
        anchor.x, anchor.y, anchor.shown = position.x, position.y, isShown(component, componentID)
        anchor.width, anchor.height = component.width, component.height
    end
    watched[#watched + 1] = anchor
end

local function hasMoved()
    -- The game shows its no-minigame line again when the minigame window is moved, so while the hint shows over it
    -- it is hidden again.
    if lineHidden and not placed[shareMessage].hidden then
        local line = noMinigameLine()
        if line ~= nil and not line.hidden then return true end
    end
    for _, anchor in ipairs(watched) do
        local component = ui.Interfaces:GetComponent(anchor.id)
        if (component ~= nil) ~= anchor.loaded then return true end
        if component ~= nil then
            local position = component.xyGlobal
            if position.x ~= anchor.x or position.y ~= anchor.y or isShown(component, anchor.id) ~= anchor.shown
                or component.width ~= anchor.width or component.height ~= anchor.height then
                return true
            end
        end
    end
    for _, scroller in pairs(scrollers) do
        local scrolling = scroller.layer
        if scrolling.scrollX ~= scroller.x or scrolling.scrollY ~= scroller.y or scrolling.width ~= scroller.width
            or scrolling.height ~= scroller.height then
            return true
        end
    end
    return false
end

-- Places our drawn elements and watches what they sit on, so they are placed again after a move or scroll.
function ControlOverlay.reposition()
    if layer == nil then return end
    scrollers, watched = {}, {}
    for index, componentID in ipairs(outlinedButtons) do placeOver(outlines[index], componentID) end
    for index = #outlinedButtons + 1, #outlines do hide(outlines[index]) end
    if ratingsWanted then placeOver(ratingsBox, GameIds.ratingsButton, flashed and FLASH_GROW) else hide(ratingsBox) end
    if guardShown then placeOver(guard, GameIds.castButton) else hide(guard) end
    placeMessage()
    placeShareMessage()
    if guardShown or #outlinedButtons > 0 then watch(GameIds.controlPanel) end
    if messageText() ~= nil then watch(GameIds.minigamesButton) end
    if shareMessageText() ~= nil then watch(GameIds.minigameWindow) end
    if ratingsWanted then watch(GameIds.ratingsButton) end
    watchMoves(#watched > 0 or next(scrollers) ~= nil)
end

-- The flash counts the time each frame took, so it keeps the same rhythm regardless of fps.
local function flashRatingsBox(seconds)
    flashSeconds = flashSeconds + seconds
    if flashSeconds < FLASH_SECONDS then return end
    flashSeconds, flashed = 0, not flashed
    ratingsBox.rgba = flashed and FLASH_RGBA or OUTLINE_RGBA
    ratingsBox.outlineThickness = flashed and FLASH_THICKNESS or OUTLINE_THICKNESS
    placeOver(ratingsBox, GameIds.ratingsButton, flashed and FLASH_GROW)
    placeMessage()
end

onDraw = ErrorReport.guard("following the control panel", function(event)
    if hasMoved() then ControlOverlay.reposition() end
    if ratingsWanted then flashRatingsBox(event.timeDeltaSecs) end
end)

-- There are multiple ways to make 3 with the weights.
-- The weight buttons to click so that the pressed weights add up to the distance in the fewest clicks.
local function weightButtonsToClick(distance)
    local pressed = {}
    for index, variable in ipairs(GameIds.chosenWeights) do pressed[index] = variable.value ~= 0 end
    local bestClicks = nil
    for mask = 1, 7 do
        local sum, clicks = 0, {}
        for index, weight in ipairs(Tackle.WEIGHTS) do
            local wanted = mask & (1 << (index - 1)) ~= 0
            if wanted then sum = sum + weight end
            if wanted ~= pressed[index] then clicks[#clicks + 1] = index end
        end
        if sum == distance and (bestClicks == nil or #clicks < #bestClicks) then bestClicks = clicks end
    end
    return bestClicks
end

-- Outlines the buttons that still need clicking to set up the tackle.
-- Cast is outlined when the player needs to recast to update the tackle on the line and is in the correct habitat.
function ControlOverlay.showTackle(tackle)
    if layer == nil then return end
    shownTackle = tackle
    outlinedButtons = {}
    if tackle ~= nil then
        local bait, hook, distance = Solver.parts(tackle)
        if GameIds.chosenBait.value ~= bait then outlinedButtons[#outlinedButtons + 1] = GameIds.baitButtons[bait] end
        if GameIds.chosenHook.value ~= hook then outlinedButtons[#outlinedButtons + 1] = GameIds.hookButtons[hook] end
        for _, index in ipairs(weightButtonsToClick(distance)) do
            outlinedButtons[#outlinedButtons + 1] = GameIds.weightButtons[index]
        end
        local onTheLine = GameIds.castBait.value == bait and GameIds.castHook.value == hook
            and GameIds.castDistance.value == distance
        if #outlinedButtons == 0 and atHabitat and (castNeeded or not onTheLine) and not bigFishHooked then
            outlinedButtons[1] = GameIds.castButton
        end
    end
    for index = #outlines + 1, #outlinedButtons do outlines[index] = newOutline(OUTLINE_RGBA) end
    ControlOverlay.reposition()
end

-- The habitat the player is being sent to while they are away from it, or nil.
function ControlOverlay.setDestination(habitat)
    if layer == nil or destination == habitat then return end
    destination = habitat
    ControlOverlay.reposition()
end

-- Manages visibility of the hint prompts.
function ControlOverlay.setSharing(wanted, text, open)
    if layer == nil or (sharing == wanted and shareText == text and hintsOpen == open) then return end
    sharing, shareText, hintsOpen = wanted, text, open
    if not wanted then lineHidden = false end
    ControlOverlay.reposition()
end

function ControlOverlay.setAtHabitat(standing)
    if layer == nil or atHabitat == standing then return end
    atHabitat = standing
    ControlOverlay.showTackle(shownTackle)
end

-- After the player clicks the cast button we can stop outlining it.
local function onCastClicked()
    ErrorReport.run("a click on Cast", ControlOverlay.setCastNeeded, false)
    return true
end

function ControlOverlay.setCastNeeded(needed)
    if layer == nil or castNeeded == needed then return end
    castNeeded = needed
    local cast = ui.Interfaces:GetComponent(GameIds.castButton)
    if needed and cast ~= nil then
        cast:Subscribe(ui.Hook.ONCLICK, CAST_CLICK, onCastClicked)
        castListened = true
    end
    ControlOverlay.showTackle(shownTackle)
end

function ControlOverlay.setRatingsWanted(wanted)
    if layer == nil or ratingsWanted == wanted then return end
    ratingsWanted = wanted
    ControlOverlay.reposition()
end

local function stopQuickCast()
    Event.Draw.Unsubscribe(QUICK_CAST_DRAW)
    hide(quickCastBox)
end

-- While a big fish is hooked, casting would let it go, so Cast isn't outlined and the quick-cast box stops.
function ControlOverlay.setBigFish(hooked, covered)
    if layer == nil or (bigFishHooked == hooked and guardShown == covered) then return end
    bigFishHooked, guardShown = hooked, covered
    if hooked then stopQuickCast() end
    ControlOverlay.showTackle(shownTackle)
end

-- The quick-cast indicator tells players when to click cast to animation cancel.
-- Draws a box around Cast that shrinks to nothing over the tick after a catch. It runs per frame only for that tick.
function ControlOverlay.startQuickCast()
    if layer == nil or bigFishHooked then return end
    local x, y, width, height = buttonBox(GameIds.castButton)
    if x == nil then return end
    local centreX, centreY = x + width / 2, y + height / 2
    local fullWidth, fullHeight = width + QUICK_CAST_MARGIN * 2, height + QUICK_CAST_MARGIN * 2
    local elapsed = 0
    Event.Draw.Subscribe(QUICK_CAST_DRAW, ErrorReport.guard("the quick-cast box", function(event)
        elapsed = elapsed + event.timeDeltaSecs
        local left = 1 - elapsed / QUICK_CAST_SECONDS
        if left <= 0 then
            stopQuickCast()
            return
        end
        local boxWidth, boxHeight = math.floor(fullWidth * left), math.floor(fullHeight * left)
        setPlacement(quickCastBox, math.floor(centreX - boxWidth / 2), math.floor(centreY - boxHeight / 2),
            boxWidth, boxHeight)
    end))
end

return ControlOverlay
