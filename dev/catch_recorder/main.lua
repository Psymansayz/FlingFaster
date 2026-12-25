-- Catch Recorder, for testing only: how many ticks each Fish Flingers catch takes at each depletion level.
-- Each catch is a line: its tick, the ticks since the catch before it, the habitat's depletion level and bar after it,
-- the habitat, tackle, rating and weight, and the clicks on interfaces and scenery since the catch before it.
-- When a game ends (or the plugin is turned off) its lines are saved in PersistentDB under "game:<n>", and the console
-- shows the ticks per catch for each level.
-- To record, copy this folder into the client's dev_plugins folder and turn the plugin on. dev/tools/catch_times.py reads
-- the games back; those saved so far are in dev/catch_records.db.

local TICK, VARS, CLICKS = "catch_recorder_tick", "catch_recorder_vars", "catch_recorder_clicks"

local Var = {
    fish = var.VarClient.FISHCOMP_RESULT_FISH,
    habitat = var.VarClient.FISHCOMP_RESULT_HABITAT,
    bait = var.VarClient.FISHCOMP_RESULT_BAIT,
    hook = var.VarClient.FISHCOMP_RESULT_HOOK,
    distance = var.VarClient.FISHCOMP_RESULT_DISTANCE,
    weight = var.VarClient.FISHCOMP_RESULT_WEIGHT,
    bigFish = var.VarClient.FISHCOMP_RESULT_BIG_FISH,
    rating = var.VarClient.FISHCOMP_RESULT_RATING, -- sent last on a catch
    totalFish = var.VarPlayer.FISHCOMP_TOTAL_FISH, -- 0 after a game
}
local LEVEL_TEXT = id.Component.FISHCOMP_OVERLAY__DEPLETION_LEVEL_TEXT
local BAR_TEXT = id.Component.FISHCOMP_OVERLAY__RED_LARGE_PROGRESS_TEXT
local CAST_VERB = "Select" -- as on the tackle buttons, but only catches with unchanged tackle are timed

local tick = 0
local lines = {}
local last = nil -- the catch before
local clicks, castClicked = {}, false -- since the catch before
local ticksByGroup = {} -- by "level <n>, Cast clicked" or "level <n>, not clicked", the ticks each catch took

local function textOf(componentID)
    local component = ui.Interfaces:GetComponent(componentID)
    return component ~= nil and component.content or "?"
end

local function forgetGame()
    lines, last, clicks, castClicked, ticksByGroup = {}, nil, {}, false, {}
end

local function finishGame()
    if #lines == 0 then return end
    local number = (PersistentDB:GetInt("games") or 0) + 1
    PersistentDB:SetString("game:" .. number, table.concat(lines, "\n"))
    PersistentDB:SetInt("games", number)
    print("[catch recorder] saved game " .. number .. ", " .. #lines .. " catches")
    local groups = {}
    for group in pairs(ticksByGroup) do groups[#groups + 1] = group end
    table.sort(groups)
    for _, group in ipairs(groups) do
        local all, sum = ticksByGroup[group], 0
        table.sort(all)
        for _, ticks in ipairs(all) do sum = sum + ticks end
        print(string.format("[catch recorder] %s: %.1f ticks a catch (%d to %d, %d catches)", group, sum / #all, all[1],
            all[#all], #all))
    end
    forgetGame()
end

-- The level and bar already count the catch itself, so a catch was fished at the level shown at the catch before it.
-- Only catches in a row at one habitat with one tackle are timed, as a walk or a change of tackle takes time too, and
-- so does a big fish.
local function onCatch()
    local catch = {
        tick = tick, level = textOf(LEVEL_TEXT), habitat = Var.habitat.value, big = Var.bigFish.value ~= 0,
        tackle = Var.bait.value .. "," .. Var.hook.value .. "," .. Var.distance.value,
    }
    local since = last ~= nil and tick - last.tick or nil
    lines[#lines + 1] = "tick=" .. tick .. " since=" .. (since or "?") .. " level=" .. catch.level .. " bar="
        .. textOf(BAR_TEXT) .. " total=" .. Var.totalFish.value .. " habitat=" .. catch.habitat .. " fish="
        .. Var.fish.value .. " tackle=" .. catch.tackle .. " rating=" .. Var.rating.value .. " weight="
        .. Var.weight.value .. " big=" .. (catch.big and 1 or 0) .. " clicks=" .. table.concat(clicks, ";")
    if last ~= nil and catch.habitat == last.habitat and catch.tackle == last.tackle and not catch.big then
        local group = "level " .. last.level .. (castClicked and ", Cast clicked" or ", not clicked")
        ticksByGroup[group] = ticksByGroup[group] or {}
        table.insert(ticksByGroup[group], since)
    end
    last, clicks, castClicked = catch, {}, false
end

Event.ServerLogic.Subscribe(TICK, function() tick = tick + 1 end)

Event.VarTransmit.Subscribe(VARS, function(event)
    local variable = event.var
    if variable.typeName == Var.rating.typeName and variable.id == Var.rating.id then
        if event.newValue ~= -1 and Var.totalFish.value > 0 then onCatch() end
    elseif variable.typeName == Var.totalFish.baseVar.typeName and variable.id == Var.totalFish.baseVar.id then
        if Var.totalFish.value == 0 then finishGame() end
    end
end)

-- Clicks on other players and on chat aren't recorded, and of the others only the verb is.
Event.MiniMenuEntrySelected.Subscribe(CLICKS, function(event)
    if last == nil then return end
    local entry = event.entry
    if entry.actionEntryType ~= MiniMenuEntryType.INTERFACE and entry.actionEntryType ~= MiniMenuEntryType.LOC then
        return
    end
    clicks[#clicks + 1] = (tick - last.tick) .. ":" .. entry.verbText
    if entry.verbText == CAST_VERB then castClicked = true end
end)

print("[catch recorder] on")

function PluginShutdown()
    Event.ServerLogic.Unsubscribe(TICK)
    Event.VarTransmit.Unsubscribe(VARS)
    Event.MiniMenuEntrySelected.Unsubscribe(CLICKS)
    finishGame()
end
