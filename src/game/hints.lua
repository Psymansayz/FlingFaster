-- Reads hints from the fisherman's lines and from other players' chat.

local Tackle = require("src/data/tackle")

local Hints = {}

-- Words that may stand between a fish and its hint: habitats ("bass docks 12") and fillers ("salmon is bw").
local SKIPPED_WORDS = { dock = true, is = true, hook = true, bait = true, weight = true,
    range = true, at = true, the = true }
for name in pairs(Tackle.HABITAT_BY_NAME) do SKIPPED_WORDS[name] = true end
local MOST_SKIPPED_WORDS = 3
-- Forms read as one word: a pair of distances ("1-2", "1 / 2", "1+2", "1&2", "1,2", "1 or 2" and "1 and 2" are "12"),
-- "b/w" (single letters only: the words of "salmon/dock/shrimp", a call players use, stay apart),
-- "far, but not too far" (middle) and the two-word baits ("green m", "g moth" and "gr moth" for the
-- green one, and "grey moth" for the grey).
local REWRITES = {
    { "(%d)%s*[%-/+&,]%s*(%d)", "%1%2" }, { "(%d)%s+or%s+(%d)", "%1%2" }, { "(%d)%s+and%s+(%d)", "%1%2" },
    { "%f[%a](%a)/(%a)%f[%A]", "%1%2" },
    { "far,?%s+but%s+not%s+too%s+far", "middle" }, { "not%s+too%s+far", "middle" },
    { "green[%s%-]*moth", "greenmoth" }, { "gr[ae]y[%s%-]*moth", "greymoth" },
    { "green[%s%-]+m%f[%A]", "greenmoth" }, { "gr[ae]y[%s%-]+m%f[%A]", "greymoth" },
    { "%f[%a]gr?[%s%-]+moth", "greenmoth" },
}
-- A bait's kind and colour by any word for them.
local KIND_BY_WORD, COLOUR_BY_WORD = {}, { gray = "grey" } -- either US or UK spelling may be used for grey.
for kind, word in pairs(Tackle.KIND_WORDS) do KIND_BY_WORD[kind], KIND_BY_WORD[word] = kind, kind end
KIND_BY_WORD.moth = "fluttering" -- disambiguates moth kind from the grey moth bait
for colour in pairs(Tackle.BAIT_COLOURS) do COLOUR_BY_WORD[colour] = colour end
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

-- Returns the bait given a kind and colour.
local function baitOf(kind, colour)
    local colourBaits = Tackle.BAIT_COLOURS[colour]
    for _, bait in ipairs(Tackle.BAIT_KINDS[kind]) do
        if bait == colourBaits[1] or bait == colourBaits[2] then return bait end
    end
    return nil
end

-- Returns the bait given in the fisherman's hint.
local function baitIn(letters)
    for kind in pairs(Tackle.BAIT_KINDS) do
        if string.find(letters, kind, 1, true) then
            for colour in pairs(Tackle.BAIT_COLOURS) do
                local bait = string.find(letters, colour .. "ones", 1, true) and baitOf(kind, colour)
                if bait then return bait end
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
    local habitat = Tackle.HABITAT_BY_NAME[string.match(text, "at the (%a+)") or ""]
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
    return Tackle.HINT_WORDS[word] or Tackle.HINT_WORDS[string.match(word, "^(.+)s$") or ""]
end

-- A hint from a player may mention the colour and kind of bait in any order.
-- Ignore the colour if the player specifies a bait that is only one colour.
local function hintWordAt(words, index)
    local first, second = words[index], words[index + 1] or ""
    if first == nil then return nil end
    local kind, colour = KIND_BY_WORD[first] or KIND_BY_WORD[second], COLOUR_BY_WORD[first] or COLOUR_BY_WORD[second]
    local bait = kind and colour and baitOf(kind, colour)
    if bait then return Tackle.BAIT_WORDS[bait] end
    local following = COLOUR_BY_WORD[first] and hintWordOf(second)
    if following and Tackle.HINTS[following].part == "bait" then return following end
    return hintWordOf(first) -- the hint word itself, for any part.
end

-- The species and hint word of a chat message.
-- We only look for hint words after a species name.
-- Multiple hints in a single chat message are not supported as each player should only get one hint per game.
function Hints.fromChat(message)
    local text = string.lower(message)
    for _, rewrite in ipairs(REWRITES) do text = string.gsub(text, rewrite[1], rewrite[2]) end
    local words = {}
    for word in string.gmatch(text, "%w+") do words[#words + 1] = word end
    for index, word in ipairs(words) do
        local species = Tackle.SPECIES_BY_NAME[word]
        if species ~= nil then
            local hintIndex = index + 1
            while SKIPPED_WORDS[words[hintIndex]] and hintIndex <= index + MOST_SKIPPED_WORDS do
                hintIndex = hintIndex + 1
            end
            local hintWord = hintWordAt(words, hintIndex)
            if hintWord ~= nil then return species, hintWord end
        end
    end
    return nil
end

-- The shorthand text to type in chat to share a hint.
function Hints.shareText(species, word)
    return string.lower(Tackle.SPECIES[species]) .. " " .. Tackle.SHORT_WORDS[word]
end

return Hints
