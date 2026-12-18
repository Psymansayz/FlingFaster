-- Chooses the habitat to fish next and the fish to aim for there. The policy is the lowest depletion tier, then the
-- heaviest fish by weight class, then the nearest habitat by walking distance.
-- Before the tackles are all found, the plan finishes the current habitat, then goes through the docks, lake,
-- river and beach in that order.

local Tackle = require("src/data/tackle")
local Solver = require("src/game/solver")

local Plan = {}

local HABITAT = Tackle.HABITAT
Plan.ORDER = { HABITAT.DOCKS, HABITAT.LAKE, HABITAT.RIVER, HABITAT.BEACH }
local ORDER = Plan.ORDER

function Plan.allTacklesFound()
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

-- A found fish's weight as one number: its weight class << 8 | its heaviest perfect catch.
local CATCH_WEIGHT_BITS = 8
local function weightOf(species)
    local class = Solver.weightClass(species) or Tackle.AVERAGE_CLASS -- average while unknown.
    return (class << CATCH_WEIGHT_BITS) | (Solver.bestWeight(species) or 0)
end

-- Returns the heaviest found fish at the habitat, or nil.
local function heaviestFoundFish(habitat)
    local heaviest, heaviestWeight = nil, -1
    for species = 1, #Tackle.SPECIES do
        if Solver.habitat(species) == habitat and Solver.solvedTackle(species) ~= nil
            and weightOf(species) > heaviestWeight then
            heaviest, heaviestWeight = species, weightOf(species)
        end
    end
    return heaviest
end

local function tierOf(habitat, depletionLevels)
    return depletionLevels[habitat] or 0
end

local function lowestTier(depletionLevels)
    local lowest = math.huge
    for habitat = 1, #Tackle.HABITATS do lowest = math.min(lowest, tierOf(habitat, depletionLevels)) end
    return lowest
end

-- A habitat's rank as one number with a byte for each part. Lower is better.
-- Depletion Tier | (inverted) Weight Class | Walking Distance | (inverted) Heaviest Catch weight
local UNKNOWN_DISTANCE = 255 -- above any walking distance on the island
local function rankOf(habitat, species, depletionLevels, walkDistanceTo)
    local class = Solver.weightClass(species) or Tackle.AVERAGE_CLASS
    local distance = walkDistanceTo and walkDistanceTo(habitat) or UNKNOWN_DISTANCE
    return (tierOf(habitat, depletionLevels) << 24) | ((Tackle.HEAVIEST_CLASS - class) << 16) | (distance << 8)
        | (255 - (Solver.bestWeight(species) or 0))
end

local function bestFishingHabitat(depletionLevels, walkDistanceTo)
    local bestHabitat, bestSpecies, bestRank = nil, nil, math.huge
    for habitat = 1, #Tackle.HABITATS do
        local species = heaviestFoundFish(habitat)
        if species ~= nil then
            local rank = rankOf(habitat, species, depletionLevels, walkDistanceTo)
            if rank < bestRank then bestHabitat, bestSpecies, bestRank = habitat, species, rank end
        end
    end
    local bestTier = tierOf(bestHabitat, depletionLevels)
    if Solver.weightClass(bestSpecies) == Tackle.HEAVIEST_CLASS then return bestHabitat, false end
    for species = 1, #Tackle.SPECIES do
        local habitat = Solver.habitat(species)
        if habitat ~= nil and tierOf(habitat, depletionLevels) == bestTier and Solver.solvedTackle(species) ~= nil
            and Solver.weightClass(species) == nil then
            return bestHabitat, true
        end
    end
    return bestHabitat, false
end

local function holdsHeaviestSpecies(habitat)
    for species = 1, #Tackle.SPECIES do
        if Solver.habitat(species) == habitat and Solver.weightClass(species) == Tackle.HEAVIEST_CLASS then
            return true
        end
    end
    return false
end

-- Returns the best habitat and whether the player should open the Ratings interface.
function Plan.chooseHabitat(currentHabitat, depletionLevels, fishHeaviest, walkDistanceTo)
    local habitatsUnknown = Plan.anyHabitatUnknown()
    local current = currentHabitat or HABITAT.DOCKS
    if hasUnfoundFish(current) then return current, habitatsUnknown end
    local onLowestTier = tierOf(current, depletionLevels) == lowestTier(depletionLevels)
    if fishHeaviest and holdsHeaviestSpecies(current) and onLowestTier then return current, habitatsUnknown end
    for _, habitat in ipairs(ORDER) do
        if hasUnfoundFish(habitat) then return habitat, habitatsUnknown end
    end
    local best, ratingsWanted = bestFishingHabitat(depletionLevels, walkDistanceTo)
    return best, ratingsWanted or habitatsUnknown
end

-- The fish to aim for at a habitat: the unfound one with the fewest tackles left, or the heaviest found one.
-- Returns the species and whether its tackle is still being tested.
function Plan.chooseFish(habitat)
    local chosen, fewest = nil, math.huge
    local placeHasKnownFish = false
    for species = 1, #Tackle.SPECIES do
        local speciesHabitat = Solver.habitat(species)
        placeHasKnownFish = placeHasKnownFish or speciesHabitat == habitat
        local count = Solver.count(species)
        if speciesHabitat == habitat and Solver.solvedTackle(species) == nil and count > 0 and count < fewest then
            chosen, fewest = species, count
        end
    end
    if chosen ~= nil then return chosen, true end
    if placeHasKnownFish then return heaviestFoundFish(habitat), false end
    for species = 1, #Tackle.SPECIES do
        local count = Solver.count(species)
        if Solver.habitat(species) == nil and count > 0 and count < fewest then chosen, fewest = species, count end
    end
    return chosen, chosen ~= nil
end

return Plan
