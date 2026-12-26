-- Reads the competition data from the game: the countdown, catches, the control panel's choices, the
-- Ratings interface, the big fish variable, the depletion level, and hints from the fisherman and from chat.
-- These are only listened to while the player is in the minigame lobby or in a game.

local ErrorReport = require("src/error_report")
local GameIds = require("src/data/game_ids")
local Tackle = require("src/data/tackle")
local Solver = require("src/game/solver")
local Hints = require("src/game/hints")

local Competition = {}

local VAR_SUBSCRIPTION = "fishflingers_vars"
local CHAT_SUBSCRIPTION = "fishflingers_chat"
local PERMISSION_SUBSCRIPTION = "fishflingers_permission"
local DIALOGUE_FRAMES = "fishflingers_dialogue_frames"
local RATINGS_TICK = "fishflingers_ratings_tick"
local RATINGS_FRAMES = "fishflingers_ratings_frames"

local GAME_TICKS = 1000
local SECONDS_PER_TICK = 0.6

-- The number of frames we read dialogue boxes for after a dialogue varp is seen, and Ratings after each tick.
local FRAMES_TO_WATCH = 8

-- Set by main.lua.
Competition.onCatch = nil -- (catch) as read: main.lua gives it to the solver
Competition.onChoicesChanged = nil
Competition.onLineChanged = nil -- the tackle on the line changed: the line was cast with other tackle
Competition.onBigFishChanged = nil -- a big fish was hooked, or caught or let go
Competition.onKnowledgeChanged = nil -- a new hint, or a fish's habitat, tackle or weight class is read from Ratings

Competition.bigFishHooked = false
Competition.depletionLevels = {} -- as last seen at each habitat

-- Chat is read for other players' hints from 4:30 on the countdown until the game ends, but only for whole tackles from
-- a few ticks into the game.
local chatWanted, onlyWholeTackles = false, false
local heavyCatchCount = nil -- FISHCOMP_HEAVY_FISH_CAUGHT as last read
local lineTackle = nil -- the tackle on the line as last seen, as "bait,hook,distance"

-- The seconds left on the status overlay's countdown: to the next game, or in a game to its end.
function Competition.countdownSeconds()
    local minutes = ui.Interfaces:GetComponent(GameIds.countdownMinutes)
    local seconds = ui.Interfaces:GetComponent(GameIds.countdownSeconds)
    if minutes == nil or not minutes.visibleGlobal then return nil end
    local left = tonumber(minutes.content) * 60 + tonumber(seconds.content)
    return left > 0 and left or nil
end

-- The ticks since the game started, by its countdown, as the plugin may have loaded during the game.
function Competition.gameTick()
    return GAME_TICKS - (Competition.countdownSeconds() or 0) / SECONDS_PER_TICK
end

local function readCatch()
    local bigFish = GameIds.resultBigFish.value
    local catch = {
        ownBigFish = bigFish == 1,
        assist = bigFish == 2,
        species = GameIds.resultFish.value,
        habitat = GameIds.resultHabitat.value,
        tackle = Solver.tackle(GameIds.resultBait.value, GameIds.resultHook.value, GameIds.resultDistance.value),
        rating = math.floor(GameIds.resultRating.value * Solver.PERFECT / 100 + 0.5), -- in sixths
        -- A big fish weighs far more than its species' other catches (up to 250 kg, the others at most
        -- 199), so its weight isn't kept.
        weight = bigFish == 0 and GameIds.resultWeight.value or nil,
    }
    local depletionText = ui.Interfaces:GetComponent(GameIds.depletionLevelText)
    if depletionText ~= nil then Competition.depletionLevels[catch.habitat] = tonumber(depletionText.content) end
    local count = GameIds.heavyFishCaught.value
    if count > heavyCatchCount then Solver.setWeightClass(catch.species, Tackle.HEAVIEST_CLASS) end
    heavyCatchCount = count
    Competition.onCatch(catch)
end

-- A dialogue box is filled the frame after its variable is sent, so the line is read during the next frames.
local FISHERMAN_LINES = { GameIds.npcLineText, GameIds.fullScreenNpcLineText }
local dialogueFramesLeft = 0
local readFishermanLine = ErrorReport.guard("reading the fisherman", function()
    dialogueFramesLeft = dialogueFramesLeft - 1
    if dialogueFramesLeft == 0 then Event.Draw.Unsubscribe(DIALOGUE_FRAMES) end
    for _, lineID in ipairs(FISHERMAN_LINES) do
        local line = ui.Interfaces:GetComponent(lineID)
        local species, word, habitat
        if line ~= nil then species, word, habitat = Hints.fromFishermanLine(line.content) end
        if species ~= nil then
            Event.Draw.Unsubscribe(DIALOGUE_FRAMES)
            local learned = Solver.addHint(species, word)
            if habitat ~= nil then
                learned = Solver.addRatings({ { species = species, habitat = habitat } }) or learned
            end
            if learned then Competition.onKnowledgeChanged() end
            return
        end
    end
end)

local function watchFishermanLine()
    dialogueFramesLeft = FRAMES_TO_WATCH
    Event.Draw.Subscribe(DIALOGUE_FRAMES, readFishermanLine)
end

-- The handlers by variable, keyed by its domain and id: a VarClient and a VarPlayer can share an id.
local handlers = {}
local function handle(variable, handler)
    handlers[variable.typeName .. variable.id] = handler
end

-- Each click on the panel sends all of these, most of them unchanged.
local function onChoiceSent(event)
    if event.newValue ~= event.oldValue then Competition.onChoicesChanged() end
end

handle(GameIds.resultRating, readCatch)
for _, variable in ipairs({ GameIds.chosenBait, GameIds.chosenHook, table.unpack(GameIds.chosenWeights) }) do
    handle(variable, onChoiceSent)
end
-- The tackle on the line is in a varp that also changes with the panel's choices, so its parts are compared.
handle(GameIds.castBait.baseVar, function()
    local line = table.concat({ GameIds.castBait.value, GameIds.castHook.value, GameIds.castDistance.value }, ",")
    if line ~= lineTackle then
        lineTackle = line
        Competition.onLineChanged()
        Competition.onChoicesChanged()
    end
end)
local BIG_FISH_ON_LINE = 10
handle(GameIds.bigFishChance.baseVar, function()
    local hooked = GameIds.bigFishChance.value == BIG_FISH_ON_LINE
    if hooked == Competition.bigFishHooked then return end
    Competition.bigFishHooked = hooked
    Competition.onBigFishChanged()
end)
handle(GameIds.dialogueUpdate, watchFishermanLine)

local onVarTransmit = ErrorReport.guard("reading the game's variables", function(event)
    local handler = handlers[event.var.typeName .. event.var.id]
    if handler ~= nil then handler(event) end
end)

-- Do not read private chat messages as they are unlikely to be hints.
local function isPrivate(chatType)
    return chatType == ChatType.PRIVATE_INCOMING or chatType == ChatType.PRIVATE_OUTGOING
        or chatType == ChatType.MOD_PRIVATE_INCOMING or chatType == ChatType.QUICKCHAT_PRIVATE_INCOMING
        or chatType == ChatType.QUICKCHAT_PRIVATE_OUTGOING
end

local onChatMessage = ErrorReport.guard("reading chat", function(event)
    if event.senderNameUnfiltered == "" or isPrivate(event.chatType) then return end
    local words, whole, species, habitat = Hints.fromChat(event.chatMessage)
    if words == nil or (onlyWholeTackles and not whole) then return end
    if Solver.addOthersHints(species, habitat, words) then Competition.onKnowledgeChanged() end
end)

local function listenToChat()
    if chatWanted and Plugin.HasPermission(PluginPermissions.chatAccess) then
        Event.ChatMessage.Subscribe(CHAT_SUBSCRIPTION, onChatMessage)
    else
        Event.ChatMessage.Unsubscribe(CHAT_SUBSCRIPTION)
    end
end

local onPermissionChanged = ErrorReport.guard("a permission change", listenToChat)

-- Turns reading chat for other players' hints on or off, or on for whole tackles only.
function Competition.readChat(wanted, wholeTackles)
    chatWanted, onlyWholeTackles = wanted, wholeTackles
    listenToChat()
end

local function textOf(componentID)
    return string.lower(ui.Interfaces:GetComponent(componentID).content)
end

-- Parse a Ratings row into the format Solver uses. The game fills in a found tackle's bait, hook and distance together.
local function readRatingsRow(row)
    local species = Tackle.SPECIES_BY_NAME[string.match(textOf(row.name), "(%a+)$")]
    local habitat = Tackle.HABITAT_BY_NAME[textOf(row.habitat)]
    if species == nil or habitat == nil then return nil end
    local bait, hook = Tackle.RATINGS_BAIT_BY_NAME[textOf(row.bait)], Tackle.HOOK_BY_NAME[textOf(row.hook)]
    local distance = tonumber(textOf(row.distance))
    return {
        species = species, habitat = habitat, tackle = bait and Solver.tackle(bait, hook, distance),
        weightClass = Tackle.WEIGHT_CLASS_BY_NAME[textOf(row.weight)],
    }
end

-- The Ratings interface is populated a few frames after the tick the player tries to open it.
local function isRatingsOpen()
    return ui.Interfaces:GetInterface(GameIds.ratingsInterface) ~= nil
end

local function readRatings()
    local rows = {}
    for _, row in ipairs(GameIds.ratingsRows) do rows[#rows + 1] = readRatingsRow(row) end
    if Solver.addRatings(rows) then Competition.onKnowledgeChanged() end
end

local ratingsFramesLeft = 0
local watchRatings = ErrorReport.guard("reading Ratings", function()
    ratingsFramesLeft = ratingsFramesLeft - 1
    local open = isRatingsOpen()
    if open or ratingsFramesLeft == 0 then Event.Draw.Unsubscribe(RATINGS_FRAMES) end
    if open then readRatings() end
end)

local onRatingsTick = ErrorReport.guard("reading Ratings", function()
    if isRatingsOpen() then return readRatings() end
    ratingsFramesLeft = FRAMES_TO_WATCH
    Event.Draw.Subscribe(RATINGS_FRAMES, watchRatings)
end)

-- Starts reading the game, only while on the island.
function Competition.listen()
    Event.VarTransmit.Subscribe(VAR_SUBSCRIPTION, onVarTransmit)
    Event.ServerLogic.Subscribe(RATINGS_TICK, onRatingsTick)
    Event.OptionalPermissionChanged.Subscribe(PERMISSION_SUBSCRIPTION, onPermissionChanged)
end

function Competition.stopListening()
    Event.VarTransmit.Unsubscribe(VAR_SUBSCRIPTION)
    Event.Draw.Unsubscribe(DIALOGUE_FRAMES)
    Event.ServerLogic.Unsubscribe(RATINGS_TICK)
    Event.Draw.Unsubscribe(RATINGS_FRAMES)
    Event.OptionalPermissionChanged.Unsubscribe(PERMISSION_SUBSCRIPTION)
end

-- Forgets everything known about a game when it ends or when leaving the island.
function Competition.reset()
    Competition.depletionLevels = {}
    lineTackle = nil
    Solver.reset()
end

-- Also called when the plugin loads during a game.
function Competition.startGame()
    heavyCatchCount = GameIds.heavyFishCaught.value -- may be non-zero if the plugin loads during a game
    Competition.bigFishHooked = GameIds.bigFishChance.value == BIG_FISH_ON_LINE -- likewise
end

return Competition
