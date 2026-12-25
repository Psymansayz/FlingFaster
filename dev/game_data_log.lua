-- Development only, kept for reference: records each game, to check afterwards how the search and the route went and
-- whether the work after a catch holds up a frame. The records are kept in memory and saved when the game ends, or
-- when the plugin unloads during one (dev/dev_store.lua); read them back with dev/tools/read_dev_data.py.
-- It was written for an earlier version of the plugin and doesn't run with this one: it calls GameIds.unknownNames,
-- ControlOverlay.setGuard, ControlOverlay.isGuardShown and Competition.location, which are gone (Location.current does
-- what Competition.location did), and a big fish's catch has no weight now. main.lua required it and called
-- GameDataLog.gameStarted(x, z) when a game started, caught(catch, x, z) on each catch, countdownStarted() when a
-- countdown was first seen, gameEnded() when the game ended and shutdown() in PluginShutdown, with x, z the player's
-- tile counted from the instance's south-west corner.
--   HINT    each hint line from the fisherman and what the plugin read from it, to confirm the wiki's wording for the
--           hints not seen yet ("fairly normal" and "wide mouth")
--   START   the game's start, with the player's tile (counted from the instance's south-west corner)
--   CATCH   each catch: the player's tile, the habitat, fish, tackle, rating in percent, weight and the habitat's
--           depletion level on the status overlay
--   FRAMES  the times of the frames after each catch, in milliseconds (main.lua spreads the catch's work over them)
--   END     the game's end, with its number of catches
--   LOBBY   when a countdown starts, where the minigames button and the minigame window are, and every component of
--           the button's interface with its name, box and text, to find the game's "No minigame is currently active"
--           line that the hint to share replaces
-- At load it prints the game names the plugin uses that the game doesn't know (GameIds.unknownNames). Typing
-- "ff guard test" in chat (with chatAccess) toggles the big fish guard's cover over Cast, to check it blocks clicks.

local DevStore = require("dev/dev_store")
local GameIds = require("src/data/game_ids")
local Hints = require("src/game/hints")
local Competition = require("src/game/competition")
local ControlOverlay = require("src/ui/control_overlay")

local GameDataLog = {}

local CHAT_SUBSCRIPTION = "fishflingers_dev_chat"
local VAR_SUBSCRIPTION = "fishflingers_dev_vars"
local DIALOGUE_TICK = "fishflingers_dev_dialogue_tick"
local CATCH_FRAMES = "fishflingers_dev_catch_frames"
local FRAMES_RECORDED = 8

if #GameIds.unknownNames > 0 then
    print("[fishflingers] DEV|names the game doesn't know: " .. table.concat(GameIds.unknownNames, ", "))
end

if Plugin.HasPermission(PluginPermissions.chatAccess) then
    Event.ChatMessage.Subscribe(CHAT_SUBSCRIPTION, function(event)
        if string.lower(event.chatMessage) == "ff guard test" then
            ControlOverlay.setGuard(not ControlOverlay.isGuardShown())
        end
    end)
end

-- A dialogue box is filled the frame after its variable is sent.
Event.VarTransmit.Subscribe(VAR_SUBSCRIPTION, function(event)
    if event.var.id ~= GameIds.dialogueUpdate.id or Competition.location() ~= "lobby" then return end
    Event.ServerLogic.Subscribe(DIALOGUE_TICK, function()
        Event.ServerLogic.Unsubscribe(DIALOGUE_TICK)
        local line = ui.Interfaces:GetComponent(GameIds.npcLineText)
        if line == nil or string.find(line.content, "You'll find", 1, true) == nil then return end
        local species, word = Hints.fromFishermanLine(line.content)
        DevStore.record("HINT", tostring(word) .. " for fish " .. tostring(species) .. ": " .. line.content)
    end)
end)

local inGame = false
local catchCount = 0

function GameDataLog.gameStarted(playerOffsetX, playerOffsetZ)
    inGame, catchCount = true, 0
    DevStore.record("START", "player offset=" .. playerOffsetX .. "," .. playerOffsetZ)
end

-- Each frame's time includes the work done in the frame before it, so the frames from the catch's own on are covered.
local function recordFramesAfterCatch(number)
    local times = {}
    Event.Draw.Subscribe(CATCH_FRAMES, function(event)
        times[#times + 1] = math.floor(event.timeDeltaSecs * 1000 + 0.5)
        if #times < FRAMES_RECORDED then return end
        Event.Draw.Unsubscribe(CATCH_FRAMES)
        DevStore.record("FRAMES", "catch " .. number .. ": " .. table.concat(times, " ") .. " ms")
    end)
end

function GameDataLog.caught(catch, playerOffsetX, playerOffsetZ)
    catchCount = catchCount + 1
    recordFramesAfterCatch(catchCount)
    DevStore.record("CATCH", "number=" .. catchCount .. " offset=" .. playerOffsetX .. "," .. playerOffsetZ
        .. " habitat=" .. catch.habitat .. " fish=" .. catch.species .. " tackle=" .. catch.tackle
        .. " rating=" .. GameIds.resultRating.value .. " weight=" .. catch.weight
        .. " depletion=" .. ui.Interfaces:GetComponent(GameIds.depletionLevelText).content)
end

local function describeBox(name, componentID)
    local component = ui.Interfaces:GetComponent(componentID)
    if component == nil then return name .. " not loaded" end
    local position = component.xyGlobal
    return name .. " at " .. position.x .. "," .. position.y .. " size " .. component.width .. "x" .. component.height
        .. " visible=" .. tostring(component.visibleGlobal)
end

function GameDataLog.countdownStarted()
    DevStore.record("LOBBY", describeBox("minigames button", GameIds.minigamesButton) .. "; "
        .. describeBox("minigame window", GameIds.minigameWindow))
    local button = ui.Interfaces:GetComponent(GameIds.minigamesButton)
    local interface = button and ui.Interfaces:GetInterface(button.interfaceID)
    if interface == nil then return end
    interface:IterateStaticComponents(function(component)
        local position = component.xyGlobal
        -- Only text components have content; reading it on others may raise.
        local _, content = pcall(function() return component.content end)
        DevStore.record("LOBBY", tostring(id.Component.FromID(component.interfaceID << 16 | component.staticID))
            .. " type=" .. tostring(component.type) .. " at " .. position.x .. "," .. position.y .. " size "
            .. component.width .. "x" .. component.height .. " visible=" .. tostring(component.visibleGlobal)
            .. " text=" .. tostring(content))
    end)
end

function GameDataLog.gameEnded()
    Event.Draw.Unsubscribe(CATCH_FRAMES)
    if not inGame then return end
    inGame = false
    DevStore.record("END", "after " .. catchCount .. " catches")
    DevStore.save()
end

-- Records made outside a game (LOBBY, HINT) are saved at unload.
function GameDataLog.shutdown()
    DevStore.save()
    Event.Draw.Unsubscribe(CATCH_FRAMES)
    Event.ChatMessage.Unsubscribe(CHAT_SUBSCRIPTION)
    Event.VarTransmit.Unsubscribe(VAR_SUBSCRIPTION)
    Event.ServerLogic.Unsubscribe(DIALOGUE_TICK)
end

return GameDataLog
