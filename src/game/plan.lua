-- Chooses the habitat to fish next and the fish to aim for there.
-- Before the tackles are all found, the plan finishes the current habitat, then goes through the docks, lake, river
-- and beach in that order. With intelligent routing, finishing includes fishing it until it depletes a level, if there
-- is time, to save the walk back. It leaves sooner when the rest of the game is only enough for the habitats still to
-- search and those are expected to have heavier fish.
-- Once they are found, it goes to the lowest depletion tier, then the nearest habitat. Without intelligent routing it
-- stops there.

local GameIds = require("src/data/game_ids")
local Tackle = require("src/data/tackle")
local Solver = require("src/game/solver")

local Plan = {}

local HABITAT = Tackle.HABITAT
local ORDER = { HABITAT.DOCKS, HABITAT.LAKE, HABITAT.RIVER, HABITAT.BEACH }

-- Intelligent routing leaves a habitat in time to find the other fish by this game tick, of the game's 1,000, even if
-- the search goes slowly.
local SEARCH_END_TICK = 900
-- The most casts it took to find the last 1 to 5 fish, their catches at 100% included, in 150,000 simulated games and
-- a search for the worst tackles.
local MOST_CASTS = { 3, 7, 12, 18, 24 }
-- A cast's ticks at a habitat depleted by one level: the catch comes 10 after the click on Cast, and choosing the
-- tackle took up to 8 in the games timed.
local TICKS_PER_CAST = 18
-- The most ticks to run from one habitat's shore to another's, at 2 tiles a tick. The nearest habitat goes by these
-- too, as the average runs come in the same order.
local TICKS_BETWEEN = {
    [HABITAT.DOCKS] = { [HABITAT.LAKE] = 13, [HABITAT.RIVER] = 15, [HABITAT.BEACH] = 32 },
    [HABITAT.LAKE] = { [HABITAT.RIVER] = 13, [HABITAT.BEACH] = 24, [HABITAT.DOCKS] = 25 },
    [HABITAT.RIVER] = { [HABITAT.LAKE] = 14, [HABITAT.BEACH] = 22, [HABITAT.DOCKS] = 27 },
    [HABITAT.BEACH] = { [HABITAT.LAKE] = 16, [HABITAT.RIVER] = 12, [HABITAT.DOCKS] = 31 },
}

-- The ticks to run to a fresh habitat and deplete it by a level, slightly under what it takes without quick-casting:
-- leaving a little late for it costs almost nothing, but a little early costs the walk back.
local TICKS_PER_HABITAT = 280
local CATCHES_PER_LEVEL = 28 -- 30, less a margin for the same reason
local GAME_TICKS = 1000
local CLASS_SUM = 21 -- of all six fish

local function allTacklesFound()
    for species = 1, #Tackle.SPECIES do
        if Solver.solvedTackle(species) == nil then return false end
    end
    return true
end

function Plan.anyHabitatUnknown()
    for species = 1, #Tackle.SPECIES do
        if Solver.habitat(species) == nil then return true end
    end
    return false
end

-- A habitat is treated as having an unfound fish either if a fish known to be there is unfound,
-- or if we don't know all the habitats and no fish there is known yet.
local function hasUnfoundFish(habitat)
    local anyKnown = false
    for species = 1, #Tackle.SPECIES do
        if Solver.habitat(species) == habitat then
            anyKnown = true
            if Solver.solvedTackle(species) == nil then return true end
        end
    end
    return not anyKnown and Plan.anyHabitatUnknown()
end

-- A found fish's class is only unknown while all its perfect catches were big fish, and counts as average then.
local function foundClass(species)
    return Solver.weightClass(species) or Tackle.AVERAGE_CLASS
end

-- Returns the heaviest found fish at the habitat, or nil.
local function heaviestFoundFish(habitat)
    local heaviest, heaviestClass = nil, nil
    for species = 1, #Tackle.SPECIES do
        if Solver.habitat(species) == habitat and Solver.solvedTackle(species) ~= nil then
            local class = foundClass(species)
            if heaviest == nil or class > heaviestClass then heaviest, heaviestClass = species, class end
        end
    end
    return heaviest
end

local function tierOf(habitat, depletionLevels)
    return depletionLevels[habitat] or 0
end

-- The nearest of the least depleted habitats. A heavier fish isn't walked further for, as the walk costs more fish than
-- the weight is worth.
local function bestFishingHabitat(current, depletionLevels)
    local bestHabitat, bestRank = nil, math.huge
    for habitat = 1, #Tackle.HABITATS do
        local ticks = habitat == current and 0 or TICKS_BETWEEN[current][habitat]
        local rank = (tierOf(habitat, depletionLevels) << 8) | ticks -- the tier counts first
        if rank < bestRank then bestHabitat, bestRank = habitat, rank end
    end
    return bestHabitat
end

-- Whether the fish not found yet can still be found in time after one more catch at the current habitat.
local function hasTimeToStay(current, gameTick)
    local unfound, running, from = 0, 0, current
    for species = 1, #Tackle.SPECIES do
        if Solver.solvedTackle(species) == nil then unfound = unfound + 1 end
    end
    for _, habitat in ipairs(ORDER) do
        if hasUnfoundFish(habitat) then
            running, from = running + TICKS_BETWEEN[from][habitat], habitat
        end
    end
    return gameTick + (1 + MOST_CASTS[unfound]) * TICKS_PER_CAST + running <= SEARCH_END_TICK
end

-- Whether to leave a finished habitat now, as the habitats still to search need the rest of the game and are expected
-- to have heavier fish: the fish not found yet share the weight classes that are left. The player's average ticks per
-- fish so far show a quick-caster, who needs less time.
local function shouldLeaveForHeavier(current, gameTick)
    local unfound, classesLeft, habitats = 0, CLASS_SUM, 0
    for species = 1, #Tackle.SPECIES do
        if Solver.solvedTackle(species) == nil then
            unfound = unfound + 1
        else
            classesLeft = classesLeft - foundClass(species)
        end
    end
    for _, habitat in ipairs(ORDER) do
        if hasUnfoundFish(habitat) then habitats = habitats + 1 end
    end
    local ticksEach = math.min(TICKS_PER_HABITAT, CATCHES_PER_LEVEL * gameTick / GameIds.totalFish.value)
    return foundClass(heaviestFoundFish(current)) * unfound < classesLeft
        and gameTick + habitats * ticksEach > GAME_TICKS
end

-- Returns the best habitat to fish at next, or nil once all tackles are found without intelligent routing. gameTick
-- counts from the game's start. currentHabitat is nil until the player first fishes at one or walks into one. If the
-- plugin loads during a game before that, it only leads to a habitat that is known to have a fish left to find.
function Plan.chooseHabitat(currentHabitat, depletionLevels, intelligent, gameTick)
    if currentHabitat == nil and GameIds.totalFish.value > 0
        and (Plan.anyHabitatUnknown() or allTacklesFound()) then
        return nil
    end
    local current = currentHabitat or HABITAT.DOCKS
    if hasUnfoundFish(current) then return current end
    if allTacklesFound() then
        if not intelligent then return nil end
    else
        if intelligent and currentHabitat ~= nil and tierOf(current, depletionLevels) == 0
            and hasTimeToStay(current, gameTick) and not shouldLeaveForHeavier(current, gameTick) then
            return current
        end
        for _, habitat in ipairs(ORDER) do
            if hasUnfoundFish(habitat) then return habitat end
        end
    end
    return bestFishingHabitat(current, depletionLevels)
end

-- The unfound fish with the fewest tackles left of those known to live at the habitat, or of those whose habitat isn't
-- known when it is nil.
local function unfoundFish(habitat)
    local chosen, fewest = nil, math.huge
    for species = 1, #Tackle.SPECIES do
        if Solver.habitat(species) == habitat and Solver.solvedTackle(species) == nil then
            local count = Solver.count(species)
            if count < fewest then chosen, fewest = species, count end
        end
    end
    return chosen
end

-- The fish to aim for at a habitat: the unfound one with the fewest tackles left, or the heaviest found one.
function Plan.chooseFish(habitat)
    local unfound, found = unfoundFish(habitat), heaviestFoundFish(habitat)
    if unfound == nil and found == nil then unfound = unfoundFish(nil) end
    return unfound or found
end

return Plan
