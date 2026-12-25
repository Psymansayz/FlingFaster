-- Boxes drawn over the game's Fish Flingers interfaces: outlines on the buttons to click next,
-- text-based messages to the player, a cover over Cast while a big fish is hooked and the quick-cast indicator.

local GameIds = require("src/data/game_ids")
local Tackle = require("src/data/tackle")
local Solver = require("src/game/solver")
local ErrorReport = require("src/error_report")

local ControlOverlay = {}

local OUTLINE_RGBA = 0xFFD200FF
local OUTLINE_THICKNESS = -2
local OUTLINE_COUNT = 5 -- the most buttons to click at once: the bait, the hook and three weights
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

local overlay = nil -- all that the open overlay holds: made in ControlOverlay.open, dropped in close, nil while closed
local onDraw -- the move watch, set below ControlOverlay.reposition

-- A box is one of the overlay's components with what it was last given, so the client is told only of changes.
local function newBox(component)
    component.hidden = true
    return { component = component, hidden = true }
end

local function hide(box)
    if not box.hidden then box.component.hidden, box.hidden = true, true end
end

local function place(box, x, y, width, height)
    if box.x ~= x or box.y ~= y or box.width ~= width or box.height ~= height then
        box.component:SetPos(x, y)
        box.component:SetSize(width, height)
        box.x, box.y, box.width, box.height = x, y, width, height
    end
    if box.hidden then box.component.hidden, box.hidden = false, false end
end

local function newOutline(layer, rgba)
    local rectangle = ui.Rectangle.new(layer)
    rectangle.rgba = rgba
    rectangle.fill = false
    rectangle.outlineThickness = OUTLINE_THICKNESS
    return newBox(rectangle)
end

local function newMessage(layer, maxLines)
    local text = ui.Text.new(layer)
    text.font = MESSAGE_FONT
    text.rgba = OUTLINE_RGBA
    text.isShadowed = true
    text.maxLines = maxLines
    text.alignHorizontal = ui.AlignMode.CENTRE
    text.alignVertical = ui.AlignMode.CENTRE
    text.clickthrough = true
    return newBox(text)
end

-- The big fish guard that covers the cast button and eats clicks.
local function newGuard(parent)
    local cover = ui.Layer.new(parent)
    cover.clickthrough = false
    cover.enabled = true
    cover:Subscribe(ui.Hook.ONCLICK, function() return false end)
    local colour = ui.Rectangle.new(cover)
    colour:SetSize(0, 0, 1.0, 1.0)
    colour.fill = true
    colour.rgba = GUARD_RGBA
    colour.clickthrough = true
    return newBox(cover)
end

-- The boxes are in a layer of their own in GameIds.uiLayer (the guard beside it), over the game's interfaces but
-- under the full-screen dialogue.
function ControlOverlay.open()
    if overlay ~= nil then return end
    local parent = ui.Interfaces:GetComponent(GameIds.uiLayer)
    local layer, outlines = ui.Layer.new(parent), {}
    layer:SetSize(0, 0, 1.0, 1.0)
    layer.clickthrough = true
    for index = 1, OUTLINE_COUNT do outlines[index] = newOutline(layer, OUTLINE_RGBA) end
    overlay = {
        layer = layer,
        outlines = outlines, -- on the buttons to click, those left over hidden
        ratingsBox = newOutline(layer, OUTLINE_RGBA), -- the Ratings button's own outline, which flashes
        quickCastBox = newOutline(layer, QUICK_CAST_RGBA),
        message = newMessage(layer, 1),
        shareMessage = newMessage(layer, 2),
        guard = newGuard(parent),
        wanted = {}, -- as last given to ControlOverlay.show
        buttons = {}, -- the component ids to outline
        castNeeded = false, -- walked into a habitat, with no Cast click, catch or change of the line's tackle since
        castListened = false, -- whether the Cast click listener was subscribed
        flashed = false, -- whether the Ratings outline and message have their flashed look
        flashSeconds = 0, -- the time since that last changed
        buttonHidden = false, -- whether the plugin hid the game's minigames button under the message
        lineHidden = false, -- whether the plugin hid the game's no-minigame line under the hint
        watched = {}, -- components the boxes were last placed by, each with where it was then
        watching = false, -- whether the move watch runs
    }
end

-- Where the game has the component, as x, y, width, height and the component itself, or nil while it doesn't show. The
-- minigames button reads as not visible while the plugin hides it, so its parent's visibility is read then.
local function gameBox(componentID)
    local component = ui.Interfaces:GetComponent(componentID)
    if component == nil then return nil end
    local judged = component
    if componentID == GameIds.minigamesButton and overlay.buttonHidden then judged = component.parent end
    if not judged.visibleGlobal then return nil end
    local corner = component.xyGlobal
    return corner.x, corner.y, component.width, component.height, component
end

-- The same, and watches it so the boxes are placed again after a change. An interface moves and scrolls as a whole, so
-- of the components that show, one of each interface (the top bits of an id) is watched. Each that doesn't show is
-- watched for when it does.
local function watchedBox(componentID)
    local x, y, width, height, component = gameBox(componentID)
    local key = x ~= nil and componentID >> 16 or componentID
    if overlay.watched[key] == nil then
        overlay.watched[key] = { id = componentID, x = x, y = y, width = width, height = height, scrollers = {} }
    end
    return x, y, width, height, component
end

-- The part of the component that shows, as x, y, width and height in the overlay's layer, or nil while none of it does.
-- A panel too small for its buttons scrolls them, and the game's xyGlobal ignores that scroll, so the scroll of each
-- layer that scrolls is taken off and the component is cut to what the layer shows.
local function visibleBox(componentID)
    local left, top, width, height, component = watchedBox(componentID)
    if left == nil then return nil end
    local right, bottom = left + width, top + height
    local scrollers, layer = {}, component.parent
    while layer ~= nil do
        if layer.scrollable then
            local corner, x, y = layer.xyGlobal, layer.scrollX, layer.scrollY
            local scroller = { layer = layer, x = x, y = y, width = layer.width, height = layer.height }
            scrollers[#scrollers + 1] = scroller
            left, right = math.max(left - x, corner.x), math.min(right - x, corner.x + scroller.width)
            top, bottom = math.max(top - y, corner.y), math.min(bottom - y, corner.y + scroller.height)
        end
        layer = layer.parent
    end
    if #scrollers > 0 then overlay.watched[componentID >> 16].scrollers = scrollers end
    if right <= left or bottom <= top then return nil end
    local origin = overlay.layer.xyGlobal
    return left - origin.x, top - origin.y, right - left, bottom - top
end

-- Places the box over the component's visible part, grown by grow on each side. It is hidden while none of it shows, or
-- when there is no component to place it over.
local function placeOver(box, componentID, grow)
    local x, y, width, height
    if componentID then x, y, width, height = visibleBox(componentID) end
    if x == nil then return hide(box) end
    place(box, x - grow, y - grow, width + grow * 2, height + grow * 2)
end

local function placeRatingsBox()
    placeOver(overlay.ratingsBox, overlay.wanted.ratings and GameIds.ratingsButton, overlay.flashed and FLASH_GROW or 0)
end

local function messageText()
    local wanted = overlay.wanted
    if wanted.ratings then return RATINGS_MESSAGE end
    if wanted.destination ~= nil then return "GO TO " .. string.upper(Tackle.HABITATS[wanted.destination]) end
    return nil
end

local function shareMessageText()
    local wanted = overlay.wanted
    if wanted.hintToShare ~= nil then return SHARE_LABEL .. "<br>" .. wanted.hintToShare, 2 end
    if wanted.askForHint then return HINT_MESSAGE, 1 end
    return nil
end

local function setText(message, text)
    if message.text ~= text then message.component.content, message.text = text, text end
end

local function showMinigamesButton()
    local button = overlay.buttonHidden and ui.Interfaces:GetComponent(GameIds.minigamesButton)
    if button then button.hidden, overlay.buttonHidden = false, false end
end

-- The message is centred on the position of the game's minigames button. The button is hidden while the message covers
-- it. One the game builds again comes back shown, so its own state is checked each time.
local function placeMessage()
    local message, text = overlay.message, messageText()
    local x, y, width, height, button
    if text ~= nil then x, y, width, height, button = watchedBox(GameIds.minigamesButton) end
    if x == nil then
        showMinigamesButton()
        return hide(message)
    end
    if not button.hidden then button.hidden, overlay.buttonHidden = true, true end
    setText(message, text)
    local flashed = overlay.wanted.ratings and overlay.flashed or nil
    if message.flashed ~= flashed then
        message.flashed = flashed
        message.component.rgba = flashed and FLASH_RGBA or OUTLINE_RGBA
        message.component.font = flashed and FLASH_FONT or MESSAGE_FONT
    end
    local origin, textHeight = overlay.layer.xyGlobal, flashed and FLASH_LINE_HEIGHT or MESSAGE_LINE_HEIGHT
    place(message, x + (width - MESSAGE_WIDTH) // 2 - origin.x, y + (height - textHeight) // 2 - origin.y,
        MESSAGE_WIDTH, textHeight)
end

-- The game's line saying no minigame is active.
local function noMinigameLine()
    local buildLayer = ui.Interfaces:GetComponent(GameIds.minigameBuildLayer)
    return buildLayer and buildLayer:GetChild(0, 0)
end

-- In the waiting area the minigame window holds only the game's no-minigame line, so the hint to share stands in its
-- middle, and hides the line.
local function placeShareMessage()
    local message, text, lines = overlay.shareMessage, shareMessageText()
    local x, y, width, height
    if text ~= nil then x, y, width, height = watchedBox(GameIds.minigameWindow) end
    if x == nil then return hide(message) end
    local line = noMinigameLine()
    if line ~= nil and not line.hidden then line.hidden, overlay.lineHidden = true, true end
    setText(message, text)
    local origin, textHeight = overlay.layer.xyGlobal, lines * MESSAGE_LINE_HEIGHT
    place(message, x - origin.x, y + (height - textHeight) // 2 - origin.y, width, textHeight)
end

-- On a logout the game may unload the interface the boxes are in before the plugin hears of it. They are gone with it
-- then and mustn't be touched.
local function boxesGone()
    return ui.Interfaces:GetComponent(GameIds.uiLayer) == nil
end

-- After the player clicks the cast button we can stop outlining it.
local function onCastClicked()
    ErrorReport.run("a click on Cast", ControlOverlay.setCastNeeded, false)
    return true
end

-- Hears clicks on Cast while it is to be outlined. The control panel may load later than that, or be built again, so
-- this is done each time the boxes are placed.
local function listenForCast()
    if not overlay.castNeeded then return end
    local cast = ui.Interfaces:GetComponent(GameIds.castButton)
    if cast == nil then return end
    cast:Subscribe(ui.Hook.ONCLICK, CAST_CLICK, onCastClicked)
    overlay.castListened = true
end

-- Places all that shows over the game's interfaces.
function ControlOverlay.reposition()
    if overlay == nil or boxesGone() then return end
    listenForCast()
    overlay.watched = {}
    -- A panel that gets too small starts to scroll its buttons, so its own size is watched rather than a button's.
    -- While it doesn't show, neither does any button in it.
    local panelShows = (#overlay.buttons > 0 or overlay.wanted.guard) and watchedBox(GameIds.controlPanel) ~= nil
    for index, box in ipairs(overlay.outlines) do placeOver(box, panelShows and overlay.buttons[index], 0) end
    placeOver(overlay.guard, panelShows and overlay.wanted.guard and GameIds.castButton, 0)
    placeRatingsBox()
    placeMessage()
    placeShareMessage()
    local watching = next(overlay.watched) ~= nil
    if watching ~= overlay.watching then
        overlay.watching = watching
        if watching then Event.Draw.Subscribe(MOVE_WATCH, onDraw) else Event.Draw.Unsubscribe(MOVE_WATCH) end
    end
end

-- Whether anything the boxes were last placed by has moved, scrolled, changed size, appeared or gone.
local function hasMoved()
    -- The game shows its no-minigame line again when the minigame window is moved, so while the hint shows over it
    -- it is hidden again.
    if overlay.lineHidden and not overlay.shareMessage.hidden then
        local line = noMinigameLine()
        if line ~= nil and not line.hidden then return true end
    end
    for _, last in pairs(overlay.watched) do
        local x, y, width, height = gameBox(last.id)
        if x ~= last.x or y ~= last.y or width ~= last.width or height ~= last.height then return true end
        for _, scroller in ipairs(last.scrollers) do
            local layer = scroller.layer
            if layer.scrollX ~= scroller.x or layer.scrollY ~= scroller.y or layer.width ~= scroller.width
                or layer.height ~= scroller.height then
                return true
            end
        end
    end
    return false
end

-- The flash counts the time each frame took, so it keeps the same rhythm regardless of fps.
local function flashRatingsBox(seconds)
    overlay.flashSeconds = overlay.flashSeconds + seconds
    if overlay.flashSeconds < FLASH_SECONDS or boxesGone() then return end
    overlay.flashSeconds, overlay.flashed = 0, not overlay.flashed
    local outline = overlay.ratingsBox.component
    outline.rgba = overlay.flashed and FLASH_RGBA or OUTLINE_RGBA
    outline.outlineThickness = overlay.flashed and FLASH_THICKNESS or OUTLINE_THICKNESS
    placeRatingsBox()
    placeMessage()
end

onDraw = ErrorReport.guard("following the control panel", function(event)
    if hasMoved() then
        ControlOverlay.reposition()
    elseif overlay.wanted.ratings then
        flashRatingsBox(event.timeDeltaSecs)
    end
end)

function ControlOverlay.close()
    if overlay == nil then return end
    Event.Draw.Unsubscribe(QUICK_CAST_DRAW)
    Event.Draw.Unsubscribe(MOVE_WATCH)
    local cast = overlay.castListened and ui.Interfaces:GetComponent(GameIds.castButton)
    if cast then pcall(function() cast:Unsubscribe(ui.Hook.ONCLICK, CAST_CLICK) end) end
    showMinigamesButton()
    local line = overlay.lineHidden and noMinigameLine()
    if line then line.hidden = false end
    if not boxesGone() then
        pcall(function()
            local _ = _ENV -- the client refuses Destroy from a function without it, which this one wouldn't have
            overlay.layer:Destroy()
            overlay.guard.component:Destroy()
        end)
    end
    overlay = nil
end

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

-- The buttons that still need clicking to set up the wanted tackle.
-- Cast is one when the player needs to recast to update the tackle on the line and is in the correct habitat.
local function buttonsToClick()
    local tackle, buttons = overlay.wanted.tackle, {}
    if tackle == nil then return buttons end
    local bait, hook, distance = Solver.parts(tackle)
    if GameIds.chosenBait.value ~= bait then buttons[#buttons + 1] = GameIds.baitButtons[bait] end
    if GameIds.chosenHook.value ~= hook then buttons[#buttons + 1] = GameIds.hookButtons[hook] end
    for _, index in ipairs(weightButtonsToClick(distance)) do buttons[#buttons + 1] = GameIds.weightButtons[index] end
    local onTheLine = GameIds.castBait.value == bait and GameIds.castHook.value == hook
        and GameIds.castDistance.value == distance
    if #buttons == 0 and overlay.wanted.atHabitat and (overlay.castNeeded or not onTheLine) then
        buttons[1] = GameIds.castButton
    end
    return buttons
end

-- Works out the buttons to outline again, as after a change of the control panel's choices or the tackle on the line.
function ControlOverlay.refresh()
    if overlay == nil then return end
    overlay.buttons = buttonsToClick()
    ControlOverlay.reposition()
end

-- What to show. Each call gives all of it, and what isn't given isn't shown:
--   tackle: outlines the buttons that still need clicking for it
--   atHabitat: standing in the habitat the tackle is for, so Cast is outlined too
--   destination: the habitat the player is being sent to, while they are away from it
--   ratings: asks the player to open Ratings
--   askForHint: asks the player to get the fisherman's hint
--   hintToShare: the player's hint as typed shorthand to share it, once the fisherman has given it
--   guard: covers Cast, as casting again would let a big fish go
function ControlOverlay.show(wanted)
    if overlay == nil then return end
    overlay.wanted = wanted
    -- Once a game has started, the minigame window is the game's again and so is its line.
    if shareMessageText() == nil then overlay.lineHidden = false end
    ControlOverlay.refresh()
end

function ControlOverlay.setCastNeeded(needed)
    if overlay == nil or overlay.castNeeded == needed then return end
    overlay.castNeeded = needed
    ControlOverlay.refresh()
end

function ControlOverlay.stopQuickCast()
    if overlay == nil then return end
    Event.Draw.Unsubscribe(QUICK_CAST_DRAW)
    hide(overlay.quickCastBox)
end

-- The quick-cast indicator tells players when to click cast to animation cancel.
-- Draws a box around Cast that shrinks to nothing over the tick after a catch. It runs per frame only for that tick.
function ControlOverlay.startQuickCast()
    if overlay == nil then return end
    local x, y, width, height = visibleBox(GameIds.castButton)
    if x == nil then return end
    local centreX, centreY = x + width / 2, y + height / 2
    local fullWidth, fullHeight = width + QUICK_CAST_MARGIN * 2, height + QUICK_CAST_MARGIN * 2
    local elapsed = 0
    Event.Draw.Subscribe(QUICK_CAST_DRAW, ErrorReport.guard("the quick-cast box", function(event)
        if boxesGone() then return Event.Draw.Unsubscribe(QUICK_CAST_DRAW) end
        elapsed = elapsed + event.timeDeltaSecs
        local left = 1 - elapsed / QUICK_CAST_SECONDS
        if left <= 0 then return ControlOverlay.stopQuickCast() end
        local boxWidth, boxHeight = math.floor(fullWidth * left), math.floor(fullHeight * left)
        place(overlay.quickCastBox, math.floor(centreX - boxWidth / 2), math.floor(centreY - boxHeight / 2),
            boxWidth, boxHeight)
    end))
end

return ControlOverlay
