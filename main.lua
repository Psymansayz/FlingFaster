-- Fling Faster, a Fish Flingers helper.

local ErrorReport = require("src/error_report")
local Settings = require("src/settings")
local Location = require("src/game/location")
local Solver, Plan, Competition, Hints, Panel, ControlOverlay, Scoreboard, BigFishTiles, Habitats
local Navigation

local WORLD_UPDATED = "fishflingers_world_updated"
local WORLD_CREATED = "fishflingers_world_created"
local REGION_CREATED = "fishflingers_region_created"
local GAME_STATE = "fishflingers_game_state"
local LOCATION_TICK = "fishflingers_location_tick"
local LOBBY_TICK = "fishflingers_lobby_tick"
local GAME_TICK = "fishflingers_game_tick"
-- Chat goes on being read for any hint this many ticks (about 3 seconds) into a game, for hints typed just before it
-- started, and then only for whole tackles: during a game players type other things that could read as hints.
local CHAT_TICKS_INTO_GAME = 5
-- Reeling in a big fish of the player's own plays an animation of 4 ticks, which a cast made meanwhile is lost to. The
-- tick of the catch counts as one more, as it comes after the catch.
local BIG_FISH_REEL_TICKS = 5
-- The fisherman gives hints only at 4:30 or below on the countdown.
local HINTS_FROM_SECONDS = 4 * 60 + 30
-- The client's states in which the game's interfaces are unloaded, and what the plugin drew in them with them.
local LOGGED_OUT = { [GameState.LOGINSCREEN] = true, [GameState.LOBBY] = true, [GameState.SWITCH_WORLD] = true,
    [GameState.RECONNECTING_FULL] = true }

local currentLocation = nil -- where the player is: "lobby" (the waiting area), "game", or nil elsewhere
local displayWanted = false -- the table and the boxes show from a countdown or a game's start to the game's end
local advisedTackle = nil -- the tackle highlighted on the control panel
local currentHabitat = nil -- the habitat the player last caught a fish at or walked into
local standingIn = nil -- the habitat the player stands in, or nil
local navigating = false -- whether navigation runs: at Fish Flingers with its setting on
local ticksInGame = 0 -- since the player came into the game or the plugin loaded during it
local castDelay = 0 -- the ticks left until Cast may be outlined after a big fish of the player's own
local hintsOpen = false -- in the waiting area, from HINTS_FROM_SECONDS on the countdown

-- Selects the habitat and the tackle to highlight on the control panel based on the player's settings and game data.
-- A fish chosen in the table comes before the plan, and is led to even once navigation stopped with all tackles found.
-- The message under the control panel names the habitat to fish next while the player is away from it.
-- Cast is outlined only in the habitat the tackle is for.
-- Walking off or casting other tackle would lose a big fish, so while one is hooked nothing asks for either.
local function chooseAdvice()
    local destination = Plan.chooseHabitat(currentHabitat, Competition.depletionLevels,
        Settings.get("intelligentRouting"), Competition.gameTick())
    local ratingsWanted = Plan.anyHabitatUnknown()
    local habitat = navigating and destination or standingIn
    local species = Panel.chosenFish
    if species ~= nil then
        destination = Solver.habitat(species)
        habitat = destination
    elseif habitat ~= nil then
        species = Plan.chooseFish(habitat)
    end
    advisedTackle = species ~= nil and Solver.nextTackle(species) or nil
    if Competition.bigFishHooked then
        if destination ~= standingIn then destination = nil end
        ControlOverlay.show({ ratings = ratingsWanted, guard = Settings.get("bigFishGuard") })
    else
        ControlOverlay.show({ ratings = ratingsWanted, tackle = advisedTackle,
            atHabitat = habitat ~= nil and standingIn == habitat and castDelay == 0,
            destination = destination ~= standingIn and destination or nil })
    end
    if navigating then Navigation.showHabitat(destination) end
end

-- For changes that the table doesn't show. On a logout the player may be gone before the plugin hears of it.
local function refreshAdviceInGame()
    if currentLocation == "game" and Location.isKnown() then chooseAdvice() end
end

-- Tells the player what to type to share their hint with others.
local function ownHintText()
    for _, hint in ipairs(Solver.hints()) do
        if not hint.fromOtherPlayer then return Hints.shareText(hint.species, hint.text) end
    end
    return nil
end

local function refreshAdvice()
    Panel.refresh()
    if currentLocation == "game" then
        chooseAdvice()
    else
        ControlOverlay.show({ ratings = Plan.anyHabitatUnknown(), askForHint = hintsOpen, hintToShare = ownHintText() })
    end
end

-- The table isn't built while the setting hides it.
local function showDisplay()
    ControlOverlay.open()
    Scoreboard.update()
    if not Settings.get("hideTable") then Panel.open() end
    refreshAdvice()
end

local function closeDisplay()
    if Solver == nil then return end
    if navigating then Navigation.clear() end
    ControlOverlay.close()
    Scoreboard.close()
    BigFishTiles.clear()
    Panel.close()
end

-- Takes the display down and shows it again while it is wanted.
local function resetDisplay()
    closeDisplay()
    if displayWanted then showDisplay() end
end

ErrorReport.recover = resetDisplay
local guarded = ErrorReport.guard

-- The quick-cast indicator shows only after a perfect catch with the tackle that is still advised.
local function startQuickCastAfter(catch)
    if Settings.get("quickCast") and catch.tackle == advisedTackle and catch.rating == Solver.PERFECT
        and not Competition.bigFishHooked and not catch.ownBigFish then
        ControlOverlay.startQuickCast()
    end
end

local function loadModules()
    Solver = require("src/game/solver")
    Plan = require("src/game/plan")
    Competition = require("src/game/competition")
    Hints = require("src/game/hints")
    Panel = require("src/ui/panel")
    ControlOverlay = require("src/ui/control_overlay")
    Scoreboard = require("src/ui/scoreboard")
    BigFishTiles = require("src/ui/big_fish_tiles")
    Habitats = require("src/game/habitats")
    Competition.onCatch = function(catch)
        -- After an assist or a big fish the line has to be cast again, after a big fish once it is reeled in.
        ControlOverlay.setCastNeeded(catch.assist)
        castDelay = catch.ownBigFish and BIG_FISH_REEL_TICKS or 0
        Scoreboard.update()
        currentHabitat = catch.habitat
        Solver.addCatch(catch.species, catch.habitat, catch.tackle, catch.rating, catch.weight)
        refreshAdvice()
        startQuickCastAfter(catch)
    end
    Competition.onChoicesChanged = ControlOverlay.refresh
    Competition.onLineChanged = function() ControlOverlay.setCastNeeded(false) end
    Competition.onBigFishChanged = function()
        ControlOverlay.stopQuickCast()
        refreshAdviceInGame()
    end
    Competition.onKnowledgeChanged = refreshAdvice
    Panel.onFishChosen = refreshAdviceInGame
end

-- Navigation runs at Fish Flingers while its setting is on. Its module loads when it first starts.
local function startNavigation()
    if navigating or not Settings.get("navigation") then return end
    Navigation = require("src/ui/navigation")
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
    elseif key == "bigFishTiles" then
        BigFishTiles.clear() -- the next tick of a game draws them while it is on
    elseif key == "hideTable" then
        if Settings.get(key) then Panel.close() elseif displayWanted then Panel.open() end
    end
    refreshAdvice()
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

-- Nothing learned about a game is kept after it ends or the player leaves. The table closes until the next countdown.
local function forgetGame()
    Competition.readChat(false)
    Competition.reset()
    displayWanted = false
    resetDisplay()
end

-- Walking into a habitat keeps the player there while it has a fish not found, and Cast is outlined there until the
-- player casts. On a logout the player and the interfaces may be gone before the client's state changes.
local function onGameTick()
    ticksInGame = ticksInGame + 1
    if ticksInGame == CHAT_TICKS_INTO_GAME then Competition.readChat(true, true) end
    if not Location.isKnown() then return end
    Scoreboard.update()
    if Settings.get("bigFishTiles") then BigFishTiles.update() end
    ControlOverlay.reposition()
    if castDelay > 0 then
        castDelay = castDelay - 1
        if castDelay == 0 then
            ControlOverlay.setCastNeeded(true)
            chooseAdvice()
        end
    end
    local x, z = Habitats.playerTile()
    local habitat = Habitats.at(x, z)
    if habitat ~= standingIn then
        standingIn = habitat
        currentHabitat = habitat or currentHabitat
        ControlOverlay.setCastNeeded(habitat ~= nil)
        chooseAdvice()
    end
    if navigating then Navigation.update(x, z) end
end

local function startGame()
    ErrorReport.forget()
    Habitats.findCorner()
    standingIn = Habitats.at(Habitats.playerTile()) -- may be one if the plugin loads during a game
    currentHabitat = standingIn
    ticksInGame = 0
    castDelay = 0
    Competition.startGame()
    Event.ServerLogic.Subscribe(GAME_TICK, guarded("the game tick", onGameTick))
    displayWanted = true
    showDisplay()
    ControlOverlay.setCastNeeded(standingIn ~= nil)
end

-- The new location is set first, so that an error while a game ends doesn't stop the next one from starting. Back at
-- the same one after a short connection loss, the display opens again.
local function moveTo(location)
    local left = currentLocation
    if location == left then
        if displayWanted then showDisplay() end
        return
    end
    currentLocation = location
    Event.ServerLogic.Unsubscribe(LOBBY_TICK)
    Event.ServerLogic.Unsubscribe(GAME_TICK)
    if left ~= nil and location ~= "game" then forgetGame() end
    if location == nil then
        Competition.stopListening()
        stopNavigation()
    elseif left == nil then
        loadModules()
        Competition.listen()
        startNavigation()
    end
    if location == "lobby" then startLobby() elseif location == "game" then startGame() end
end

-- The fisherman's teleport into the waiting area and out of it comes with WorldUpdated, entering a game with
-- RegionCreated, and the way back from a game, at its end or through the portal, with WorldCreated. The player's tile
-- has moved by the next tick, so the location is checked then, or once the player is logged in.
local checkLocation = guarded("a change of location", function()
    if not Location.isKnown() then return end
    Event.ServerLogic.Unsubscribe(LOCATION_TICK)
    moveTo(Location.current())
end)

local function checkLocationNextTick()
    Event.ServerLogic.Subscribe(LOCATION_TICK, checkLocation)
end

-- Logging out counts as leaving Fish Flingers, as the display is gone, and logging in as coming back. A short
-- connection loss keeps the game, but its interfaces may be built again, so the display closes until it is back.
local onGameState = guarded("a change of game state", function(event)
    if LOGGED_OUT[event.newState] then
        moveTo(nil)
    elseif event.newState == GameState.RECONNECTING then
        closeDisplay()
    elseif event.newState == GameState.GAME then
        checkLocationNextTick()
    end
end)

Event.WorldUpdated.Subscribe(WORLD_UPDATED, checkLocationNextTick)
Event.WorldCreated.Subscribe(WORLD_CREATED, checkLocationNextTick)
Event.RegionCreated.Subscribe(REGION_CREATED, checkLocationNextTick)
Event.GameStateChanged.Subscribe(GAME_STATE, onGameState)
checkLocationNextTick()
checkLocation()

function PluginShutdown()
    Event.WorldUpdated.Unsubscribe(WORLD_UPDATED)
    Event.WorldCreated.Unsubscribe(WORLD_CREATED)
    Event.RegionCreated.Unsubscribe(REGION_CREATED)
    Event.GameStateChanged.Unsubscribe(GAME_STATE)
    Event.ServerLogic.Unsubscribe(LOCATION_TICK)
    ErrorReport.run("closing", moveTo)
    Settings.shutdown()
end
