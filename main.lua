-- Fling Faster, a Fish Flingers helper.

local ErrorReport = require("src/error_report")
local Settings = require("src/settings")
local Location = require("src/game/location")
local Solver, Plan, Competition, Hints, Panel, ControlOverlay, Habitats, Navigation

local WORLD_UPDATED = "fishflingers_world_updated"
local WORLD_CREATED = "fishflingers_world_created"
local REGION_CREATED = "fishflingers_region_created"
local LOCATION_TICK = "fishflingers_location_tick"
local LOBBY_TICK = "fishflingers_lobby_tick"
local GAME_TICK = "fishflingers_game_tick"
-- Chat goes on being read this many ticks (about 3 seconds) into a game, for hints typed just before it started, and
-- then stops: during a game players type other things that could read as hints.
local CHAT_TICKS_INTO_GAME = 5
-- The fisherman gives hints only at 4:30 or below on the countdown.
local HINTS_FROM_SECONDS = 4 * 60 + 30

local currentLocation = nil -- where the player is: "lobby" (the waiting area), "game", or nil elsewhere
local displayWanted = false -- the table and the boxes show from a countdown or a game's start to the game's end
local advice = nil
local currentHabitat = nil -- the habitat the player last caught a fish at or walked into
local standingIn = nil -- the habitat the player stands in, or nil
local atAdvisedHabitat = false -- whether the player stands in the habitat the tackle is for
local navigating = false -- whether navigation runs: at Fish Flingers with its setting on
local chatTicksLeft = 0 -- the game ticks left before chat stops being read
local hintsOpen = false -- in the waiting area, from HINTS_FROM_SECONDS on the countdown

-- The message under the control panel names the habitat to fish next while the player is away from it.
-- Cast is outlined only in the habitat the tackle is for, and arriving there outlines it until the player casts.
local function updateArrival()
    local arrived = advice.habitat ~= nil and standingIn == advice.habitat
    ControlOverlay.setDestination(standingIn ~= advice.destination and advice.destination or nil)
    ControlOverlay.setAtHabitat(arrived)
    if arrived ~= atAdvisedHabitat then
        atAdvisedHabitat = arrived
        ControlOverlay.setCastNeeded(arrived)
    end
end

-- Selects the habitat and the tackle to highlight on the control panel based on the player's settings and game data.
local function chooseAdvice()
    local destination, ratingsWanted = Plan.chooseHabitat(currentHabitat, Competition.depletionLevels,
        Settings.get("fishHeaviestToDepletion"), navigating and Navigation.walkDistanceFromPlayer or nil)
    if Settings.get("stopNavigationWhenFound") and Plan.allTacklesFound() then
        destination, ratingsWanted = nil, false
    end
    local habitat = navigating and destination or standingIn
    local species, testing = nil, false
    if habitat ~= nil then species, testing = Plan.chooseFish(habitat) end
    advice = { destination = destination, habitat = habitat, testing = testing,
        tackle = species ~= nil and Solver.nextTackle(species) or nil }
    ControlOverlay.showTackle(advice.tackle)
    ControlOverlay.setRatingsWanted(ratingsWanted)
    updateArrival()
    if navigating then Navigation.showHabitat(destination) end
end

-- Tells the player what to type to share their hint with others.
local function ownHintText()
    for _, hint in ipairs(Solver.hints()) do
        if not hint.fromOtherPlayer then return Hints.shareText(hint.species, hint.word) end
    end
    return nil
end

local function refreshAdvice()
    Panel.refresh()
    if currentLocation == "game" then
        chooseAdvice()
    else
        ControlOverlay.setRatingsWanted(Plan.anyHabitatUnknown())
        ControlOverlay.setSharing(true, ownHintText(), hintsOpen)
    end
end

local function updateBigFish()
    local hooked = Competition.bigFishHooked
    ControlOverlay.setBigFish(hooked, hooked and Settings.get("bigFishGuard"))
end

-- The table isn't built while the setting hides it.
local function showDisplay()
    ControlOverlay.open()
    ControlOverlay.setSharing(false, nil, false)
    updateBigFish()
    if not Settings.get("hideTable") then Panel.open() end
    refreshAdvice()
end

-- Takes the display down and shows it again while it is wanted.
local function resetDisplay()
    if Solver == nil then return end
    if navigating then Navigation.clear() end
    ControlOverlay.close()
    Panel.close()
    if displayWanted then showDisplay() end
end

ErrorReport.recover = resetDisplay
local guarded = ErrorReport.guard

-- The quick-cast indicator shows only after a perfect catch while the advice says to stay at the current habitat.
local function startQuickCastAfter(catch)
    local fishingFoundTackle = advice.tackle == catch.tackle and not advice.testing
    if Settings.get("quickCast") and fishingFoundTackle and catch.rating == Solver.PERFECT then
        ControlOverlay.startQuickCast()
    end
end

local function loadModules()
    if Solver ~= nil then return end
    Solver = require("src/game/solver")
    Plan = require("src/game/plan")
    Competition = require("src/game/competition")
    Hints = require("src/game/hints")
    Panel = require("src/ui/panel")
    ControlOverlay = require("src/ui/control_overlay")
    Habitats = require("src/game/habitats")
    Competition.onCatch = function(catch)
        ControlOverlay.setCastNeeded(false)
        currentHabitat = catch.habitat
        Solver.addCatch(catch.species, catch.habitat, catch.tackle, catch.rating, catch.weight)
        refreshAdvice()
        startQuickCastAfter(catch)
    end
    Competition.onChoicesChanged = function()
        ControlOverlay.showTackle(advice and advice.tackle)
    end
    Competition.onLineChanged = function() ControlOverlay.setCastNeeded(false) end
    Competition.onBigFishChanged = updateBigFish
    Competition.onKnowledgeChanged = refreshAdvice
end

-- Navigation runs at Fish Flingers while its setting is on. Its module loads when it first starts.
local function startNavigation()
    if navigating or not Settings.get("navigation") then return end
    Navigation = require("src/ui/navigation")
    Navigation.prepare()
    navigating = true
end

local function stopNavigation()
    if not navigating then return end
    Navigation.release()
    navigating = false
end

-- Before the first visit the game's modules aren't loaded, and away from Fish Flingers no advice shows.
Settings.onChange = guarded("a setting", function(key)
    if currentLocation == nil then return end
    if key == "navigation" then
        if Settings.get(key) then startNavigation() else stopNavigation() end
        refreshAdvice()
    elseif key == "fishHeaviestToDepletion" or key == "stopNavigationWhenFound" then
        refreshAdvice()
    elseif key == "bigFishGuard" then
        updateBigFish()
    elseif key == "hideTable" then
        if Settings.get(key) then
            Panel.close()
        elseif displayWanted then
            Panel.open()
            Panel.refresh()
        end
    end
end)

-- A countdown means a new game is coming, so the table and the Ratings outline open. From HINTS_FROM_SECONDS onwards
-- the player is asked to get their hint and chat is read for other players' hints.
local function onLobbyTick()
    local seconds = Competition.countdownSeconds()
    if seconds == nil then return end
    local opening = seconds <= HINTS_FROM_SECONDS
    if opening then
        Event.ServerLogic.Unsubscribe(LOBBY_TICK)
        hintsOpen = true
        Competition.readChat(true)
    end
    if not displayWanted then
        displayWanted = true
        showDisplay()
    elseif opening then
        refreshAdvice()
    end
end

local function startLobby()
    hintsOpen = false
    Event.ServerLogic.Subscribe(LOBBY_TICK, guarded("watching the countdown", onLobbyTick))
    onLobbyTick()
end

-- The game ends with the player taken back to the waiting area, and the table closes until the next countdown.
local function endGame()
    Event.ServerLogic.Unsubscribe(GAME_TICK)
    chatTicksLeft = 0
    Competition.readChat(false)
    Competition.endGame()
    advice, currentHabitat, standingIn, atAdvisedHabitat, displayWanted = nil, nil, nil, false, false
    resetDisplay()
end

-- Walking into a habitat keeps the player there while it has a fish not found.
local function onGameTick()
    if chatTicksLeft > 0 then
        chatTicksLeft = chatTicksLeft - 1
        if chatTicksLeft == 0 then Competition.readChat(false) end
    end
    ControlOverlay.reposition()
    local x, z = Habitats.playerTile()
    local habitat = Habitats.at(x, z)
    if habitat ~= standingIn then
        standingIn = habitat
        currentHabitat = habitat or currentHabitat
        chooseAdvice()
    end
    if navigating then Navigation.update(x, z) end
end

local function startGame()
    ErrorReport.forget()
    chatTicksLeft = CHAT_TICKS_INTO_GAME
    Habitats.findCorner()
    Competition.startGame()
    Event.ServerLogic.Subscribe(GAME_TICK, guarded("the game tick", onGameTick))
    displayWanted = true
    showDisplay()
end

local function leaveFishFlingers()
    Competition.stopListening()
    Competition.reset()
    displayWanted = false
    resetDisplay()
    stopNavigation()
end

local function moveTo(location)
    if location == currentLocation then return end
    if currentLocation == "game" then endGame() end
    if currentLocation == "lobby" then
        Event.ServerLogic.Unsubscribe(LOBBY_TICK)
        if location ~= "game" then Competition.readChat(false) end
    end
    if location == nil then
        leaveFishFlingers()
    elseif currentLocation == nil then
        loadModules()
        Competition.listen()
        startNavigation()
    end
    currentLocation = location
    if location == "lobby" then startLobby() elseif location == "game" then startGame() end
end

-- The fisherman's teleport into the waiting area and out of it comes with WorldUpdated, entering a game with
-- RegionCreated, and the way back from a game, at its end or through the portal, with WorldCreated. The player's tile
-- has moved by the next tick, so the location is checked then.
local checkLocation = guarded("a change of location", function()
    Event.ServerLogic.Unsubscribe(LOCATION_TICK)
    moveTo(Location.current())
end)

local function checkLocationNextTick()
    Event.ServerLogic.Subscribe(LOCATION_TICK, checkLocation)
end

Event.WorldUpdated.Subscribe(WORLD_UPDATED, checkLocationNextTick)
Event.WorldCreated.Subscribe(WORLD_CREATED, checkLocationNextTick)
Event.RegionCreated.Subscribe(REGION_CREATED, checkLocationNextTick)
guarded("loading", function() moveTo(Location.current()) end)()

function PluginShutdown()
    Event.WorldUpdated.Unsubscribe(WORLD_UPDATED)
    Event.WorldCreated.Unsubscribe(WORLD_CREATED)
    Event.RegionCreated.Unsubscribe(REGION_CREATED)
    Event.ServerLogic.Unsubscribe(LOCATION_TICK)
    ErrorReport.run("closing", moveTo)
    Settings.shutdown()
end
