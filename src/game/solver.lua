-- Works out possible tackles for each fish from the catches and the hints, and picks the next tackle to try.

--                                Overview of the game and solving strategy
-- The puzzle. Each of the six fish has a secret tackle: a bait (8 choices), a hook (6) and a distance (6), so 288
-- combinations. No two fish share a bait, a hook or a distance.

-- What a catch tells you. You cast at a habitat, and the game catches whichever fish living there is closest to your
-- tackle. It then rates the catch out of 6. Each part scores 2 if it's right, 1 if it's almost right and 0 otherwise.

-- How the set of possible tackles shrinks:
-- 1. After a catch:
--    - the fish caught keeps only the tackles that would have scored exactly the rating seen in game.
--    - every other fish in the same habitat keeps only the tackles that would have scored no higher, because otherwise
--      it would have been caught instead.
-- 2. The fisherman's hints are certain, so they narrow the set directly. "Far", for example, leaves distances 5-6.
-- Those two methods give the possible set: the certain knowledge.

-- Other players' hints can also be read from chat, but due to hints coming from players they cannot be blindly trusted.
-- Instead, we start from the possible set and apply the hints from chat and check for any contradicting hints.
-- Hints that are found to be faulty or contradictory are rejected.
-- The resulting set using all believed hints and the one-use rule is the candidates set.

-- Choosing the next tackle to try. From a fish's candidates, the solver tries up to 16 evenly spaced options and picks
-- the one expected to leave the fewest candidates after trying it. It only tries tackles that could be the answer.

-- Each tackle is a packed number: bait << 8 | hook << 4 | distance, so in hex 0x734 is bait 7, hook 3, distance 4.
-- A fish's candidates are one integer per bait, with bit (hook - 1) * 6 + (distance - 1) set for each hook and
-- distance pair still possible for that bait.

local Tackle = require("src/data/tackle")

local Solver = {}

local SPECIES_COUNT = #Tackle.SPECIES
local BAIT_COUNT = #Tackle.BAITS
local HOOK_COUNT = #Tackle.HOOKS
local DISTANCE_COUNT = Tackle.DISTANCE_COUNT
local PAIR_COUNT = HOOK_COUNT * DISTANCE_COUNT
local ALL_PAIRS = (1 << PAIR_COUNT) - 1
local MOST_PAIR_SCORE = 4 -- a hook and a distance score 2 each at most
Solver.PERFECT = 6

-- Rather than checking every possible tackle to find the best one to pick,
-- sample at most 16 evenly spaced tackles for performance.
local TRIED_SAMPLE = 16

function Solver.tackle(bait, hook, distance)
    return (bait << 8) | (hook << 4) | distance
end

function Solver.parts(tackle)
    return tackle >> 8, (tackle >> 4) & 0xF, tackle & 0xF
end

-- Creates a score grid for one part in the format scores[tried][real] = score.
local function closenessScores(count, neighbours)
    local scores = {}
    for tried = 1, count do
        scores[tried] = {}
        for answer = 1, count do scores[tried][answer] = tried == answer and 2 or 0 end
    end
    for _, pair in ipairs(neighbours) do
        scores[pair[1]][pair[2]], scores[pair[2]][pair[1]] = 1, 1
    end
    return scores
end

local distanceNeighbours = {}
for distance = 1, DISTANCE_COUNT - 1 do distanceNeighbours[distance] = { distance, distance + 1 } end
local baitScores = closenessScores(BAIT_COUNT, Tackle.BAIT_NEIGHBOURS)
local hookScores = closenessScores(HOOK_COUNT, Tackle.HOOK_NEIGHBOURS)
local distanceScores = closenessScores(DISTANCE_COUNT, distanceNeighbours)

local function pairBit(hook, distance)
    return 1 << ((hook - 1) * DISTANCE_COUNT + distance - 1)
end

local HOOK_BITS, DISTANCE_BITS = {}, {} -- each hook's pairs and each distance's pairs
for hook = 1, HOOK_COUNT do
    HOOK_BITS[hook] = 0
    for distance = 1, DISTANCE_COUNT do HOOK_BITS[hook] = HOOK_BITS[hook] | pairBit(hook, distance) end
end
for distance = 1, DISTANCE_COUNT do
    DISTANCE_BITS[distance] = 0
    for hook = 1, HOOK_COUNT do DISTANCE_BITS[distance] = DISTANCE_BITS[distance] | pairBit(hook, distance) end
end

-- For a tried hook and distance, the pairs whose two scores add up to each total from 0 to 4 (exact), and to at
-- most each total (atMost). The returned masks are used to filter the candidate bits for each bait.
local pairMasks = {}
local function pairMasksOf(hook, distance)
    local key = hook * (DISTANCE_COUNT + 1) + distance
    if pairMasks[key] ~= nil then return pairMasks[key] end
    local exact, atMost = {}, {}
    for total = 0, MOST_PAIR_SCORE do exact[total] = 0 end
    for otherHook = 1, HOOK_COUNT do
        for otherDistance = 1, DISTANCE_COUNT do
            local total = hookScores[hook][otherHook] + distanceScores[distance][otherDistance]
            exact[total] = exact[total] | pairBit(otherHook, otherDistance)
        end
    end
    local sum = 0
    for total = 0, MOST_PAIR_SCORE do
        sum = sum | exact[total]
        atMost[total] = sum
    end
    pairMasks[key] = { exact = exact, atMost = atMost }
    return pairMasks[key]
end

-- Counts the bits set, such as the tackles left in a bait candidate.
local function popcount(bits)
    bits = bits - ((bits >> 1) & 0x5555555555555555)
    bits = (bits & 0x3333333333333333) + ((bits >> 2) & 0x3333333333333333)
    bits = (bits + (bits >> 4)) & 0x0F0F0F0F0F0F0F0F
    return (bits * 0x0101010101010101) >> 56
end

-- A set holding every tackle, where each fish's possible set starts.
local function fullSet()
    local set = {}
    for bait = 1, BAIT_COUNT do set[bait] = ALL_PAIRS end
    return set
end

-- Keeps the tackles rating the same as the catch's rating, or with atMost the same or lower.
local function keepRated(set, tried, rating, atMost)
    local triedBait, triedHook, triedDistance = Solver.parts(tried)
    local masks = pairMasksOf(triedHook, triedDistance)
    for bait = 1, BAIT_COUNT do
        local pairTotal = rating - baitScores[triedBait][bait]
        if pairTotal < 0 or (pairTotal > MOST_PAIR_SCORE and not atMost) then
            set[bait] = 0
        elseif atMost then
            if pairTotal < MOST_PAIR_SCORE then set[bait] = set[bait] & masks.atMost[pairTotal] end
        else
            set[bait] = set[bait] & masks.exact[pairTotal]
        end
    end
end

-- Each hint word as a mask for each bait's integer.
local hintMasks = {}
for word, hint in pairs(Tackle.HINTS) do
    local masks = {}
    if hint.part == "bait" then
        for bait = 1, BAIT_COUNT do masks[bait] = 0 end
        for _, bait in ipairs(hint.values) do masks[bait] = ALL_PAIRS end
    else
        local partBits, pairBits = hint.part == "hook" and HOOK_BITS or DISTANCE_BITS, 0
        for _, value in ipairs(hint.values) do pairBits = pairBits | partBits[value] end
        for bait = 1, BAIT_COUNT do masks[bait] = pairBits end
    end
    hintMasks[word] = masks
end

local function keepHint(set, word)
    local masks = hintMasks[word]
    for bait = 1, BAIT_COUNT do set[bait] = set[bait] & masks[bait] end
end

local habitatOf = {}
local catches = {} -- each unique { species, habitat, tackle, rating }
local hints = {} -- each { species, word, fromOtherPlayer, rejected }
local solvedTackle = {}
local bestWeight = {} -- the heaviest perfect catch of each fish
local weightClass = {} -- each fish's position in Tackle.WEIGHT_CLASSES
-- Possible and candidates are separate because we cannot blindly trust player hints in chat.
local possible = {} -- the tackles the catches and the player's own hints allow
local candidates = {} -- what is left after other players' hints and the rule that each choice is used by one fish

-- The game catches the fish its tackle is closest to, so another fish at the same habitat rates no higher.
local function learnFrom(set, species, catch)
    if catch.species == species or (catch.habitat == habitatOf[species] and catch.rating < Solver.PERFECT) then
        keepRated(set, catch.tackle, catch.rating, catch.species ~= species)
    end
end

-- Works out a fish's possible tackles again when its habitat is learned or a hint becomes the player's own.
local function rebuildPossible(species)
    local set = fullSet()
    for _, catch in pairs(catches) do learnFrom(set, species, catch) end
    for _, hint in ipairs(hints) do
        if hint.species == species and not hint.fromOtherPlayer then keepHint(set, hint.word) end
    end
    possible[species] = set
end

-- The baits, hooks and distances a fish's set still holds.
local function valuesLeft(set)
    local baits, union = 0, 0
    for bait = 1, BAIT_COUNT do
        if set[bait] ~= 0 then baits, union = baits | (1 << (bait - 1)), union | set[bait] end
    end
    local hooks, distances = 0, 0
    for hook = 1, HOOK_COUNT do
        if union & HOOK_BITS[hook] ~= 0 then hooks = hooks | (1 << (hook - 1)) end
    end
    for distance = 1, DISTANCE_COUNT do
        if union & DISTANCE_BITS[distance] ~= 0 then distances = distances | (1 << (distance - 1)) end
    end
    return baits, hooks, distances
end

-- Takes one part's values out of the set.
local function removeValues(set, part, values)
    if part == "bait" then
        for bait = 1, BAIT_COUNT do
            if values & (1 << (bait - 1)) ~= 0 then set[bait] = 0 end
        end
        return
    end
    local partBits, pairBits = part == "hook" and HOOK_BITS or DISTANCE_BITS, 0
    for value = 1, #partBits do
        if values & (1 << (value - 1)) ~= 0 then pairBits = pairBits | partBits[value] end
    end
    for bait = 1, BAIT_COUNT do set[bait] = set[bait] & ~pairBits end
end

local PARTS = { "bait", "hook", "distance" }
-- A group is any non-empty set of the 6 fish, written as a 6-bit number with bit species - 1 set for each fish in it.
local GROUP_COUNT = (1 << SPECIES_COUNT) - 1
local GROUP_SIZE, GROUP_FIRST, GROUP_REST = {}, {}, {}
for group = 1, GROUP_COUNT do
    GROUP_SIZE[group] = popcount(group)
    GROUP_FIRST[group] = popcount((group & -group) - 1) + 1
    GROUP_REST[group] = group & (group - 1)
end

-- A cache of the popcount of each number from 0 to 255 so it isn't recomputed each loop.
local VALUE_COUNT = {}
for values = 0, (1 << BAIT_COUNT) - 1 do VALUE_COUNT[values] = popcount(values) end

-- Each bait, hook and distance is used by one fish at most. So when a group of fish has only as many values of a part
-- left between them as there are species of fish in that group, those tackle values are theirs,
-- and they are removed from every other fish's candidates. This repeats until nothing changes.
local groupValues = { [0] = 0 } -- groupValues[group] = all values for a part that any species in a group has left.
for group = 1, GROUP_COUNT do groupValues[group] = 0 end
-- valuesByPart[part][species] = the part's values still possible for that species as a mask
local valuesByPart = { bait = {}, hook = {}, distance = {} }
local function applyOneUseRule(sets)
    local changed = true
    while changed do
        changed = false
        for species, set in ipairs(sets) do
            valuesByPart.bait[species], valuesByPart.hook[species], valuesByPart.distance[species] = valuesLeft(set)
        end
        for _, part in ipairs(PARTS) do
            local values = valuesByPart[part]
            for group = 1, GROUP_COUNT do
                local held = groupValues[GROUP_REST[group]] | values[GROUP_FIRST[group]]
                groupValues[group] = held
                local valueCount, fishCount = VALUE_COUNT[held], GROUP_SIZE[group]
                if valueCount < fishCount then return false end
                if valueCount == fishCount then
                    for other = 1, SPECIES_COUNT do
                        if group & (1 << (other - 1)) == 0 and values[other] & held ~= 0 then
                            removeValues(sets[other], part, held)
                            values[other] = values[other] & ~held
                            changed = true
                        end
                    end
                end
            end
        end
    end
    return true
end

-- Every fish's set with the other players' hints believed, and whether the fish can still all take different tackles.
local function candidatesWith(believed)
    local sets = {}
    for species = 1, SPECIES_COUNT do sets[species] = { table.unpack(possible[species]) } end
    for hint in pairs(believed) do keepHint(sets[hint.species], hint.word) end
    return sets, applyOneUseRule(sets)
end

local function fits(believed)
    local _, settled = candidatesWith(believed)
    return settled
end

-- The believed hints that contradict each other.
local function contradictingHints(believed)
    local contradicting = {}
    for hint in pairs(believed) do contradicting[hint] = true end
    for index = #hints, 1, -1 do
        local hint = hints[index]
        if contradicting[hint] then
            contradicting[hint] = nil
            if fits(contradicting) then contradicting[hint] = true end
        end
    end
    return contradicting
end

-- Rejects the believed hints that contradict a rejected one, as they can't both be right.
-- Returns whether any hint was rejected.
local function rejectAgainstRejected(believed)
    local queue = {}
    for _, hint in ipairs(hints) do
        if hint.rejected then
            hint.fitsAlone = fits({ [hint] = true })
            if hint.fitsAlone then queue[#queue + 1] = hint end
        end
    end
    local head, anyRejected = 1, false
    while queue[head] ~= nil do
        local rejected = queue[head]
        head = head + 1
        believed[rejected] = true
        while not fits(believed) do
            for hint in pairs(contradictingHints(believed)) do
                if hint ~= rejected then
                    hint.rejected, hint.fitsAlone, believed[hint], anyRejected = true, true, nil, true
                    queue[#queue + 1] = hint
                end
            end
        end
        believed[rejected] = nil
    end
    return anyRejected
end

-- Other players' hints are believed until they contradict what is known.
-- Hints are checked again for contradiction when one is rejected. Returns the candidates.
local function judgeAfresh()
    local believed = {}
    for _, hint in ipairs(hints) do
        hint.rejected = false
        if hint.fromOtherPlayer then believed[hint] = true end
    end
    local sets, consistent = candidatesWith(believed)
    while not consistent do
        local contradicting = contradictingHints(believed)
        if next(contradicting) == nil then break end
        for hint in pairs(contradicting) do hint.rejected, believed[hint] = true, nil end
        sets, consistent = candidatesWith(believed)
    end
    if rejectAgainstRejected(believed) then sets = candidatesWith(believed) end
    return sets
end

-- Refresh's quick path: keeps the verdicts the last full judgement left on other players' hints and
-- returns the candidates with them, or nil when new knowledge has made them stale and refresh must judgeAfresh.
local function keptJudgement()
    local believed = {}
    for _, hint in ipairs(hints) do
        if hint.fromOtherPlayer and not hint.rejected then believed[hint] = true end
    end
    local sets, consistent = candidatesWith(believed)
    if not consistent then return nil end
    for _, hint in ipairs(hints) do
        if hint.fromOtherPlayer and hint.rejected and hint.fitsAlone then
            believed[hint] = true
            local fitsWithBelieved = fits(believed)
            believed[hint] = nil
            if not fitsWithBelieved then return nil end
        end
    end
    return sets
end

local function refresh()
    candidates = keptJudgement() or judgeAfresh()
end

function Solver.reset()
    pairMasks = {}
    habitatOf, catches, hints, solvedTackle, bestWeight, weightClass = {}, {}, {}, {}, {}, {}
    for species = 1, SPECIES_COUNT do possible[species] = fullSet() end
    refresh()
end

local function setHabitat(species, habitat)
    if habitatOf[species] == habitat then return false end
    habitatOf[species] = habitat
    rebuildPossible(species)
    return true
end

-- Returns whether the catch teaches anything new. weight is nil for a tackle read from the Ratings interface.
local function takeCatch(species, habitat, tackle, rating, weight)
    if rating == Solver.PERFECT then
        solvedTackle[species] = tackle
        if weight ~= nil then bestWeight[species] = math.max(bestWeight[species] or 0, weight) end
    end
    -- Repeating the same catch teaches nothing new.
    local catchKey = table.concat({ species, habitat, tackle, rating }, ",")
    if catches[catchKey] ~= nil then return false end
    local catch = { species = species, habitat = habitat, tackle = tackle, rating = rating }
    catches[catchKey] = catch
    setHabitat(species, habitat)
    for other = 1, SPECIES_COUNT do learnFrom(possible[other], other, catch) end
    return true
end

function Solver.addCatch(species, habitat, tackle, rating, weight)
    if takeCatch(species, habitat, tackle, rating, weight) then refresh() end
end

-- Takes what the Ratings interface shows: each row's species and habitat,
-- and once the tackle is found, its tackle and weight class.
-- The candidates are worked out once, after all the rows. Returns whether anything was new.
function Solver.addRatings(rows)
    local learned, changed = false, false
    for _, row in ipairs(rows) do
        learned = setHabitat(row.species, row.habitat) or learned
        if row.tackle ~= nil and solvedTackle[row.species] ~= row.tackle then
            learned = takeCatch(row.species, row.habitat, row.tackle, Solver.PERFECT) or learned
        end
        if row.weightClass ~= nil then changed = Solver.setWeightClass(row.species, row.weightClass) or changed end
    end
    if learned then refresh() end
    return learned or changed
end

-- Returns false when the hint was already known.
-- A hint from another player that the player then gets themselves becomes their own.
function Solver.addHint(species, word, fromOtherPlayer)
    for _, hint in ipairs(hints) do
        if hint.species == species and hint.word == word then
            if fromOtherPlayer or not hint.fromOtherPlayer then return false end
            hint.fromOtherPlayer = false
            rebuildPossible(species)
            refresh()
            return true
        end
    end
    hints[#hints + 1] = { species = species, word = word, fromOtherPlayer = fromOtherPlayer }
    if not fromOtherPlayer then keepHint(possible[species], word) end
    refresh()
    return true
end

function Solver.hints() return hints end
function Solver.habitat(species) return habitatOf[species] end
function Solver.solvedTackle(species) return solvedTackle[species] end
function Solver.bestWeight(species) return bestWeight[species] end
function Solver.weightClass(species) return weightClass[species] end

function Solver.setWeightClass(species, class)
    if weightClass[species] == class then return false end
    weightClass[species] = class
    return true
end

-- How many tackles the fish could still take.
function Solver.count(species)
    local count = 0
    for bait = 1, BAIT_COUNT do count = count + popcount(candidates[species][bait]) end
    return count
end

local function valueList(bits, count)
    local list = {}
    for value = 1, count do
        if bits & (1 << (value - 1)) ~= 0 then list[#list + 1] = value end
    end
    return list
end

-- The baits, the hooks and the distances the fish's remaining tackles use, each in order.
function Solver.partValues(species)
    local baits, hooks, distances = valuesLeft(candidates[species])
    return valueList(baits, BAIT_COUNT), valueList(hooks, HOOK_COUNT), valueList(distances, DISTANCE_COUNT)
end

-- Every step-th tackle of the set, in order, starting with the first.
local function evenlySpaced(set, step)
    local tackles, position = {}, 0
    for bait = 1, BAIT_COUNT do
        local pairBits = set[bait]
        for pair = 0, PAIR_COUNT - 1 do
            if pairBits & (1 << pair) ~= 0 then
                if position % step == 0 then
                    tackles[#tackles + 1] = Solver.tackle(bait, pair // DISTANCE_COUNT + 1, pair % DISTANCE_COUNT + 1)
                end
                position = position + 1
            end
        end
    end
    return tackles
end

-- How many of the set's tackles would give each rating against the tried tackle.
local function ratingCounts(set, tried)
    local triedBait, triedHook, triedDistance = Solver.parts(tried)
    local exact = pairMasksOf(triedHook, triedDistance).exact
    local counts = {}
    for rating = 0, Solver.PERFECT do counts[rating] = 0 end
    for bait = 1, BAIT_COUNT do
        if set[bait] ~= 0 then
            local baitScore = baitScores[triedBait][bait]
            for pairTotal = 0, MOST_PAIR_SCORE do
                local rating = baitScore + pairTotal
                counts[rating] = counts[rating] + popcount(set[bait] & exact[pairTotal])
            end
        end
    end
    return counts
end

-- Of the tackles the fish could take, the one that leaves the fewest on average after being tested:
-- the sum of the squared numbers left after each rating, a perfect catch leaving none.
-- The tries are evenly spaced, and only possible answers are tried.
function Solver.nextTackle(species)
    if solvedTackle[species] ~= nil then return solvedTackle[species] end
    local set = candidates[species]
    local step = math.max(1, math.ceil(Solver.count(species) / TRIED_SAMPLE))
    local bestTackle, bestLeft = nil, math.huge
    for _, tried in ipairs(evenlySpaced(set, step)) do
        local counts = ratingCounts(set, tried)
        local left = 0
        for rating = 0, Solver.PERFECT - 1 do left = left + counts[rating] * counts[rating] end
        if left < bestLeft then bestTackle, bestLeft = tried, left end
    end
    return bestTackle
end

Solver.reset()

return Solver
