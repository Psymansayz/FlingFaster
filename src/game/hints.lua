-- Reads hints from the fisherman's lines and from other players' chat.

local Tackle = require("src/data/tackle")

local Hints = {}

-- Words that may stand between a fish and its hints, besides habitats ("salmon is bw").
local SKIPPED_WORDS = { is = true, hook = true, bait = true, weight = true, range = true, distance = true, dist = true,
    at = true, the = true, with = true, w = true, ["and"] = true }
-- Forms read as one word: a pair of distances ("1-2", "1 / 2", "1+2", "1&2", "1,2", "1 or 2" and "1 and 2" are "12"),
-- "b/w" and "bone/wood", and "far, but not too far" (middle). The "big" of a big fish isn't the large hook.
local REWRITES = {
    { "%f[%w](%d)%s*[%-/+&,]%s*(%d)%f[%W]", "%1%2" }, { "%f[%w](%d)%s+or%s+(%d)%f[%W]", "%1%2" },
    { "%f[%w](%d)%s+and%s+(%d)%f[%W]", "%1%2" },
    { "%f[%a]b/w%f[%A]", "bw" }, { "%f[%a]w/b%f[%A]", "bw" },
    { "big%s+fish", "fish" }, { "wooden", "wood" },
    { "bone%s*/%s*wood", "bw" }, { "bone%s+or%s+wood", "bw" }, { "wood%s*/%s*bone", "bw" }, { "wood%s+or%s+bone", "bw" },
    { "far,?%s+but%s+not%s+too%s+far", "middle" }, { "not%s+too%s+far", "middle" },
}
-- A bait's kind and colour by any word for them. Beside a colour, "moth" and "m" are the kind.
local KIND_BY_WORD = { moth = "fluttering", moths = "fluttering", m = "fluttering" }
for kind in pairs(Tackle.BAIT_BY_KIND) do KIND_BY_WORD[kind], KIND_BY_WORD[Tackle.SHORT_WORDS[kind]] = kind, kind end
local COLOUR_BY_WORD = { red = "red", brown = "brown", green = "green", gr = "green", g = "green",
    grey = "grey", gray = "grey" }
-- The fisherman's dialogue, stripped of non-letter characters.
local PHRASE_LETTERS = {}
for index, phrase in ipairs(Tackle.HINT_PHRASES) do PHRASE_LETTERS[index] = string.gsub(phrase[1], "%A", "") end

local function speciesIn(text)
    for word in string.gmatch(text, "%a+") do
        local species = Tackle.SPECIES_BY_NAME[word]
        if species ~= nil then return species end
    end
    return nil
end

-- The habitat a word names, by its name or first letter. A number tells its fish apart ("docks", "d", "d1").
local HABITAT_BY_WORD = { dock = Tackle.HABITAT.DOCKS }
for name, habitat in pairs(Tackle.HABITAT_BY_NAME) do
    HABITAT_BY_WORD[name], HABITAT_BY_WORD[string.sub(name, 1, 1)] = habitat, habitat
end
local function habitatOf(word)
    return HABITAT_BY_WORD[string.match(word, "^(%a+)%d?$")]
end

-- Returns the bait given in the fisherman's hint.
local function baitIn(letters)
    for kind, baits in pairs(Tackle.BAIT_BY_KIND) do
        for colour, bait in pairs(baits) do
            if string.find(letters, kind, 1, true) and string.find(letters, colour .. "ones", 1, true) then
                return bait
            end
        end
    end
    return nil
end

-- Returns the species, hint word and habitat from a fisherman's hint.
function Hints.fromFishermanLine(line)
    local text = string.lower(string.gsub(string.gsub(line, "<br>", " "), "<[^>]*>", ""))
    local species = speciesIn(text)
    if species == nil then return nil end
    local habitat = Tackle.HABITAT_BY_NAME[string.match(text, "at the (%a+)")]
    local letters = string.gsub(text, "%A", "")
    for index, phrase in ipairs(Tackle.HINT_PHRASES) do
        if string.find(letters, PHRASE_LETTERS[index], 1, true) then return species, phrase[2], habitat end
    end
    local bait = baitIn(letters)
    if bait ~= nil then return species, Tackle.BAIT_WORDS[bait], habitat end
    return nil
end

-- The hint word a typed shorthand/variant means.
local function hintWordOf(word)
    return Tackle.HINT_WORDS[word] or Tackle.HINT_WORDS[string.match(word, "^(.+)s$")]
end

-- Returns the hint word at the index and how many words it takes.
-- A hint from a player may mention the colour and kind of bait in any order.
-- Ignore the colour if the player specifies a bait that is only one colour.
local function hintWordAt(words, index)
    local first, second = words[index] or "", words[index + 1]
    local kind, colour = KIND_BY_WORD[first] or KIND_BY_WORD[second], COLOUR_BY_WORD[first] or COLOUR_BY_WORD[second]
    local bait = kind and Tackle.BAIT_BY_KIND[kind][colour]
    if bait then return Tackle.BAIT_WORDS[bait], 2 end
    if COLOUR_BY_WORD[first] and second then return hintWordOf(second), 2 end
    return hintWordOf(first), 1
end

-- The hint words from the index on, up to the first word that is something else, and whether they give all three parts
-- of a tackle. Of two for the same part the later counts. An exact distance is only read in a whole tackle, and bone
-- and wood are told apart only beside one, as the fisherman's hints give neither.
local function hintWordsFrom(words, index)
    local byPart, exactHook, exactDistance = {}, nil, nil
    while words[index] ~= nil do
        if SKIPPED_WORDS[words[index]] or habitatOf(words[index]) then
            index = index + 1
        else
            local hintWord, length = hintWordAt(words, index)
            if hintWord == nil then break end
            local part = Tackle.HINTS[hintWord].part
            if tonumber(hintWord) then exactDistance = hintWord else byPart[part] = hintWord end
            if part == "hook" then exactHook = Tackle.EXACT_HOOKS[words[index]] end
            index = index + length
        end
    end
    local whole = byPart.bait ~= nil and byPart.hook ~= nil and (exactDistance or byPart.distance) ~= nil
    if whole and exactDistance ~= nil then
        byPart.hook, byPart.distance = exactHook or byPart.hook, exactDistance
    end
    local hintWords = {}
    for _, part in ipairs({ "bait", "hook", "distance" }) do hintWords[#hintWords + 1] = byPart[part] end
    return hintWords, whole
end

-- Reads a chat message about one fish, such as "herring docks worm bw 1-2" before a game or "herring worm wood 3" once
-- the tackle is found. Returns the hint words, whether they give a whole tackle, the species, and the habitat instead
-- if no species is named before them ("docks/greenm wood,3"), or nil.
-- Hints are read after the species. Without any there, only a whole tackle after a habitat counts.
function Hints.fromChat(message)
    local text = string.lower(message)
    for _, rewrite in ipairs(REWRITES) do text = string.gsub(text, rewrite[1], rewrite[2]) end
    local words = {}
    for word in string.gmatch(text, "%w+") do words[#words + 1] = word end
    for index, word in ipairs(words) do
        local species = Tackle.SPECIES_BY_NAME[word]
        if species ~= nil then
            local hintWords, whole = hintWordsFrom(words, index + 1)
            if #hintWords > 0 then return hintWords, whole, species end
        end
    end
    for index, word in ipairs(words) do
        local habitat = habitatOf(word)
        if habitat ~= nil then
            local hintWords, whole = hintWordsFrom(words, index + 1)
            if whole then return hintWords, true, nil, habitat end
        end
    end
    return nil
end

-- The shorthand text to type in chat to share a hint.
function Hints.shareText(species, word)
    return string.lower(Tackle.SPECIES[species]) .. " " .. Tackle.SHORT_WORDS[word]
end

return Hints
