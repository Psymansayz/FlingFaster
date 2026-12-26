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
-- 3. As no two fish share a choice, one that must be a certain fish's is taken from the others.
-- Those methods give the possible set: the certain knowledge.

-- Other players' hints can also be read from chat, but due to hints coming from players they cannot be blindly trusted.
-- Instead, we start from the possible set and apply the hints from chat, the latest first, leaving out the ones that
-- contradict what is certain or a later hint. The resulting set is the candidates set.
-- A tackle shared without its fish's name is taken to be of a fish at the habitat it was shared for that it fits.

-- Choosing the next tackle to try. From a fish's candidates, the solver tries up to 16 evenly spaced options and picks
-- the one expected to leave the fewest candidates after trying it. It only tries tackles that could be the answer.

-- Each tackle is a packed number: bait << 8 | hook << 4 | distance, so in hex 0x734 is bait 7, hook 3, distance 4.
-- A set of tackles is one integer per bait, with bit (hook - 1) * 6 + (distance - 1) set for each hook and distance
-- pair still possible for that bait. Choices of one part are given as bits too: bit 0 is the first bait, hook or
-- distance.

local Tackle = require("src/data/tackle")

local Solver = {}

local SPECIES_COUNT = #Tackle.SPECIES
local BAIT_COUNT = #Tackle.BAITS
local HOOK_COUNT = #Tackle.HOOKS
local DISTANCE_COUNT = Tackle.DISTANCE_COUNT
local ALL_PAIRS = (1 << HOOK_COUNT * DISTANCE_COUNT) - 1
local MOST_PAIR_SCORE = 4 -- a hook and a distance score 2 each at most
Solver.PERFECT = 6

-- Rather than checking every possible tackle to find the best one to pick,
-- sample at most 16 evenly spaced tackles for performance.
local TRIED_SAMPLE = 16
-- A tackle has to leave less than this share of the best one's to replace it, so about equally good ones count as equal.
local CLEARLY_FEWER = 0.9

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

-- The baits, the hooks or the distances the set's tackles use, as bits. They are kept in the set by part, and worked
-- out again when they are first asked for after a change, which takes set.bait out.
local function choicesIn(set, part)
    if set.bait == nil then
        local baits, union, hooks, distances = 0, 0, 0, 0
        for bait = 1, BAIT_COUNT do
            if set[bait] ~= 0 then baits, union = baits | (1 << (bait - 1)), union | set[bait] end
        end
        for hook = 1, HOOK_COUNT do
            if union & HOOK_BITS[hook] ~= 0 then hooks = hooks | (1 << (hook - 1)) end
        end
        for distance = 1, DISTANCE_COUNT do
            if union & DISTANCE_BITS[distance] ~= 0 then distances = distances | (1 << (distance - 1)) end
        end
        set.bait, set.hook, set.distance = baits, hooks, distances
    end
    return set[part]
end

-- Keeps the tackles rating the same as the catch's rating, or with atMost the same or lower.
local function keepRated(set, tried, rating, atMost)
    local triedBait, triedHook, triedDistance = Solver.parts(tried)
    local masks = pairMasksOf(triedHook, triedDistance)
    set.bait = nil
    for bait = 1, BAIT_COUNT do
        local pairTotal = rating - baitScores[triedBait][bait]
        local mask = atMost and masks.atMost[math.min(pairTotal, MOST_PAIR_SCORE)] or masks.exact[pairTotal]
        set[bait] = set[bait] & (mask or 0) -- none for a total no pair scores
    end
end

-- Keeps the tackles with one of the choices, given as bits, for the part.
local function keepChoices(set, part, choices)
    set.bait = nil
    if part == "bait" then
        for bait = 1, BAIT_COUNT do
            if choices & (1 << (bait - 1)) == 0 then set[bait] = 0 end
        end
        return
    end
    local partBits, pairBits = part == "hook" and HOOK_BITS or DISTANCE_BITS, 0
    for choice = 1, #partBits do
        if choices & (1 << (choice - 1)) ~= 0 then pairBits = pairBits | partBits[choice] end
    end
    for bait = 1, BAIT_COUNT do set[bait] = set[bait] & pairBits end
end

local habitatOf = {}
local catches = {} -- each unique { species, habitat, tackle, rating }
-- Each { species, habitat, text, limits, fromOtherPlayer }, the latest last, with its hint words as the text and
-- { part, choices } for each as the limits. The habitat is only given for a whole tackle shared without its fish's name.
local hints = {}
local solvedTackle = {}
local weightClass = {} -- each fish's position in Tackle.WEIGHT_CLASSES
local classLeft = nil -- the class of the fish that aren't in weightClass, once only one is left for them
-- Possible and candidates are separate because we cannot blindly trust player hints in chat.
local possible = {} -- the tackles the catches, the player's own hints and the one-use rule allow
local candidates = {} -- what is left after other players' hints
local nextTackles = {} -- each fish's next tackle to try, kept until the candidates change
local firstTry = 0 -- where the search for it starts, random for each game

-- The game catches the fish its tackle is closest to, so another fish at the same habitat rates no higher.
local function learnFrom(set, species, catch)
    if catch.species == species or (catch.habitat == habitatOf[species] and catch.rating < Solver.PERFECT) then
        keepRated(set, catch.tackle, catch.rating, catch.species ~= species)
    end
end

local function applyHint(set, hint)
    for _, limit in ipairs(hint.limits) do keepChoices(set, limit.part, limit.choices) end
end

-- Works out a fish's possible tackles again when its habitat is learned.
local function rebuildPossible(species)
    local set = fullSet()
    for _, catch in pairs(catches) do learnFrom(set, species, catch) end
    for _, hint in ipairs(hints) do
        if hint.species == species and not hint.fromOtherPlayer then applyHint(set, hint) end
    end
    possible[species] = set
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
local CHOICE_COUNT = {}
for choices = 0, (1 << BAIT_COUNT) - 1 do CHOICE_COUNT[choices] = popcount(choices) end

-- Each bait, hook and distance is used by one fish at most. So when a group of fish has only as many choices of a part
-- left between them as there are species of fish in that group, those choices are theirs,
-- and they are removed from every other fish's sets. This repeats until nothing changes.
-- Returns false when a group has fewer, so the fish can't all take different tackles.
local groupChoices = { [0] = 0 } -- groupChoices[group] = all choices for a part that any species in a group has left.
local settled = {} -- the fish's choices for a part, packed in one integer, that were seen to change nothing
local function applyOneUseRule(sets)
    local changed = true
    while changed do
        changed = false
        for _, part in ipairs(PARTS) do
            local choices, packed = {}, 0
            for species = 1, SPECIES_COUNT do
                choices[species] = choicesIn(sets[species], part)
                packed = packed << BAIT_COUNT | choices[species]
            end
            local settles = not settled[packed]
            for group = 1, settles and GROUP_COUNT or 0 do
                local held = groupChoices[GROUP_REST[group]] | choices[GROUP_FIRST[group]]
                groupChoices[group] = held
                local choiceCount, fishCount = CHOICE_COUNT[held], GROUP_SIZE[group]
                if choiceCount < fishCount then return false end
                if choiceCount == fishCount then
                    for other = 1, SPECIES_COUNT do
                        if group & (1 << (other - 1)) == 0 and choices[other] & held ~= 0 then
                            keepChoices(sets[other], part, ~held)
                            choices[other] = choices[other] & ~held
                            changed, settles = true, false
                        end
                    end
                end
            end
            if settles then settled[packed] = true end
        end
    end
    return true
end

-- The fish's sets narrowed by some hints and the one-use rule, or nil when the fish can't all take different tackles
-- then. The hints are taken to be of the species if one is given.
local function narrowed(sets, narrowing, species)
    local copies = {}
    for each, set in ipairs(sets) do
        copies[each] = { bait = set.bait, hook = set.hook, distance = set.distance, table.unpack(set) }
    end
    for _, hint in ipairs(narrowing) do applyHint(copies[species or hint.species], hint) end
    return applyOneUseRule(copies) and copies or nil
end

-- The same for one hint. A tackle shared for a habitat is taken to be of the first fish there that it fits. It doesn't
-- matter which if it fits several, as casting it there catches the right one, and then the hints are judged again.
local function narrowedByOne(sets, hint)
    if hint.species ~= nil then return narrowed(sets, { hint }) end
    for species = 1, SPECIES_COUNT do
        local kept = habitatOf[species] == hint.habitat and narrowed(sets, { hint }, species)
        if kept then return kept end
    end
    return nil
end

-- Works out what is certain and the candidates. Other players' hints are normally all true, so they are applied
-- together. If they contradict each other or what is certain, they are taken one by one from the latest to the
-- earliest, as a later one may be a correction, and each is believed if it fits with what is certain and the later
-- hints. All are judged again each time, so a hint comes back once a catch disproves the one it contradicts. A found
-- fish's hints are left out, as its tackle is certain and a wrong one would contradict it for the rest of the game.
local function refresh()
    nextTackles = {}
    applyOneUseRule(possible)
    candidates = possible
    local others, named = {}, {} -- the latest first
    for index = #hints, 1, -1 do
        local hint = hints[index]
        if hint.fromOtherPlayer and solvedTackle[hint.species] == nil then
            others[#others + 1] = hint
            if hint.species ~= nil then named[#named + 1] = hint end
        end
    end
    if #others == 0 then return end
    local sets = narrowed(possible, named)
    for _, hint in ipairs(others) do
        if sets and hint.species == nil then sets = narrowedByOne(sets, hint) end
    end
    if sets then
        candidates = sets
        return
    end
    for _, hint in ipairs(others) do candidates = narrowedByOne(candidates, hint) or candidates end
end

function Solver.reset()
    pairMasks = {}
    habitatOf, catches, hints, solvedTackle, weightClass, classLeft = {}, {}, {}, {}, {}, nil
    settled = {}
    firstTry = math.random(TRIED_SAMPLE)
    for species = 1, SPECIES_COUNT do possible[species] = fullSet() end
    refresh()
end

local function setHabitat(species, habitat)
    if habitatOf[species] == habitat then return false end
    habitatOf[species] = habitat
    rebuildPossible(species)
    return true
end

-- Returns whether the catch teaches anything new about the tackles.
local function takeCatch(species, habitat, tackle, rating)
    if rating == Solver.PERFECT then solvedTackle[species] = tackle end
    -- Repeating the same catch teaches nothing new.
    local catchKey = table.concat({ species, habitat, tackle, rating }, ",")
    if catches[catchKey] ~= nil then return false end
    local catch = { species = species, habitat = habitat, tackle = tackle, rating = rating }
    catches[catchKey] = catch
    setHabitat(species, habitat)
    for other = 1, SPECIES_COUNT do learnFrom(possible[other], other, catch) end
    return true
end

-- There is one fish of each class, so the last ones follow from the others.
function Solver.setWeightClass(species, class)
    if weightClass[species] == class then return end
    weightClass[species] = class
    local taken, left = {}, {}
    for _, known in pairs(weightClass) do taken[known] = true end
    for other = 1, #Tackle.WEIGHT_CLASSES do
        if not taken[other] then left[#left + 1] = other end
    end
    local sameName = Tackle.WEIGHT_CLASSES[left[1]] == Tackle.WEIGHT_CLASSES[left[#left]]
    classLeft = sameName and left[1] or nil
end

-- weight is nil for a big fish.
function Solver.addCatch(species, habitat, tackle, rating, weight)
    local class = rating == Solver.PERFECT and weight ~= nil and Tackle.WEIGHT_CLASS_BY_LAST_DIGIT[weight % 10]
    if class and weightClass[species] ~= Tackle.HEAVIEST_CLASS then Solver.setWeightClass(species, class) end
    if takeCatch(species, habitat, tackle, rating) then refresh() end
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
        local name = Tackle.WEIGHT_CLASSES[row.weightClass]
        if name ~= nil and name ~= Tackle.WEIGHT_CLASSES[weightClass[row.species]] then
            Solver.setWeightClass(row.species, row.weightClass)
            changed = true
        end
    end
    if learned then refresh() end
    return learned or changed
end

-- Returns false when the player already had the hint themselves. Another player's hint heard again counts as the
-- latest, and one the player then gets themselves becomes their own.
local function takeHint(species, habitat, words, fromOtherPlayer)
    local text = table.concat(words, " ")
    for index, hint in ipairs(hints) do
        if hint.species == species and hint.habitat == habitat and hint.text == text then
            if not hint.fromOtherPlayer then return false end
            table.remove(hints, index) -- added again below
            break
        end
    end
    local limits = {}
    for index, word in ipairs(words) do
        local choices = 0
        for _, choice in ipairs(Tackle.HINTS[word].values) do choices = choices | (1 << (choice - 1)) end
        limits[index] = { part = Tackle.HINTS[word].part, choices = choices }
    end
    local hint = { species = species, habitat = habitat, text = text, limits = limits,
        fromOtherPlayer = fromOtherPlayer }
    hints[#hints + 1] = hint
    if not fromOtherPlayer then applyHint(possible[species], hint) end
    return true
end

-- Takes the hint word of the player's own hint, and returns whether it was new.
function Solver.addHint(species, word)
    local learned = takeHint(species, nil, { word }, false)
    if learned then refresh() end
    return learned
end

-- Takes the hint words of another player's message about a fish, and returns whether they may tell anything new. Each
-- is a hint of its own, so one that is wrong doesn't take the others with it. Without a species they are a whole tackle
-- of a fish at the habitat.
function Solver.addOthersHints(species, habitat, words)
    if solvedTackle[species] ~= nil then return false end
    local learned = false
    if species == nil then
        learned = takeHint(nil, habitat, words, true)
    else
        for _, word in ipairs(words) do learned = takeHint(species, nil, { word }, true) or learned end
    end
    if learned then refresh() end
    return learned
end

function Solver.hints() return hints end
function Solver.habitat(species) return habitatOf[species] end
function Solver.solvedTackle(species) return solvedTackle[species] end
function Solver.weightClass(species) return weightClass[species] or classLeft end

-- How many tackles the fish could still take.
function Solver.count(species)
    local count = 0
    for bait = 1, BAIT_COUNT do count = count + popcount(candidates[species][bait]) end
    return count
end

-- The baits, the hooks or the distances the fish could still take, as bits, and those it could without believing other
-- players' hints.
function Solver.choices(species, part)
    return choicesIn(candidates[species], part), choicesIn(possible[species], part)
end

-- Every step-th tackle of the set, in order, starting with the first.
local function evenlySpaced(set, step)
    local tackles, position = {}, 0
    for bait = 1, BAIT_COUNT do
        local pairBits = set[bait]
        while pairBits ~= 0 do
            if position % step == 0 then
                local pair = popcount((pairBits & -pairBits) - 1) -- the place of the lowest bit
                tackles[#tackles + 1] = Solver.tackle(bait, pair // DISTANCE_COUNT + 1, pair % DISTANCE_COUNT + 1)
            end
            pairBits, position = pairBits & (pairBits - 1), position + 1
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
-- The tries are evenly spaced, and only possible answers are tried. Of about equally good ones the first counts, and as
-- each player starts at a random one, players who know the same try different tackles and find more together.
function Solver.nextTackle(species)
    local known = solvedTackle[species] or nextTackles[species]
    if known ~= nil then return known end
    local set = candidates[species]
    local step = math.ceil(Solver.count(species) / TRIED_SAMPLE)
    local bestTackle, bestLeft = nil, math.huge
    local tries = evenlySpaced(set, step)
    for index = 1, #tries do
        local tried = tries[(index + firstTry) % #tries + 1]
        local counts = ratingCounts(set, tried)
        local left = 0
        for rating = 0, Solver.PERFECT - 1 do left = left + counts[rating] * counts[rating] end
        if left < bestLeft * CLEARLY_FEWER then bestTackle, bestLeft = tried, left end
    end
    nextTackles[species] = bestTackle
    return bestTackle
end

Solver.reset()

return Solver
