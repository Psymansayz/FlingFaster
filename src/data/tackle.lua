-- The competition's fish, habitats, tackle and hints.
-- The fish, habitat, bait and hook lists are in the order of the values the game sends in its
-- FISHCOMP variables, so an index in them matches the game's value.

local Tackle = {}

-- Lower-case names to their index, for names typed in chat or shown by the game.
local function indexByName(names)
    local index = {}
    for position, name in ipairs(names) do index[string.lower(name)] = position end
    return index
end

Tackle.SPECIES = { "Herring", "Cod", "Bass", "Trout", "Pike", "Salmon" }
Tackle.SPECIES_BY_NAME = indexByName(Tackle.SPECIES)
Tackle.HABITATS = { "Lake", "River", "Beach", "Docks" }
Tackle.HABITAT_BY_NAME = indexByName(Tackle.HABITATS)
Tackle.HABITAT = { LAKE = 1, RIVER = 2, BEACH = 3, DOCKS = 4 }
Tackle.BAITS = { "Worm", "Maggot", "Cricket", "Locust", "Crayfish", "Shrimp", "Green moth", "Grey moth" }
Tackle.HOOKS = { "Standard", "Slim", "Large", "Bone", "Wooden", "Double" }
Tackle.HOOK_BY_NAME = indexByName(Tackle.HOOKS)
Tackle.DISTANCE_COUNT = 6
-- The three weight buttons add up to the distance.
Tackle.WEIGHTS = { 1, 2, 3 }

-- How the Ratings interface names a found tackle's bait, in the same order.
Tackle.RATINGS_BAIT_BY_NAME = indexByName({ "Worm", "Maggot", "Cricket", "Locust", "Cray", "Shrimp", "Green moth",
    "Grey moth" })
-- The Ratings interface's weight class of a found fish, lightest first.
Tackle.WEIGHT_CLASSES = { "Lightest", "Light", "Average", "Heavy", "Heaviest" }
Tackle.WEIGHT_CLASS_BY_NAME = indexByName(Tackle.WEIGHT_CLASSES)
Tackle.HEAVIEST_CLASS = #Tackle.WEIGHT_CLASSES
-- The class a found fish counts as while Ratings hasn't shown its own.
Tackle.AVERAGE_CLASS = Tackle.WEIGHT_CLASS_BY_NAME.average

-- An almost correct choice scores half of a correct one. These are the pairs that count as almost correct.
Tackle.BAIT_NEIGHBOURS = { { 1, 2 }, { 2, 3 }, { 3, 4 }, { 4, 7 }, { 7, 8 }, { 8, 5 }, { 5, 6 }, { 6, 1 } }
Tackle.HOOK_NEIGHBOURS = { { 1, 2 }, { 3, 6 }, { 4, 5 } }

-- The words a hint can give, each naming the choices it allows.
Tackle.BAIT_WORDS = { "worm", "maggot", "cricket", "locust", "crayfish", "shrimp", "greenmoth", "greymoth" }
Tackle.HINTS = {
    standard = { part = "hook", values = { 1 } },
    slim = { part = "hook", values = { 2 } },
    large = { part = "hook", values = { 3 } },
    double = { part = "hook", values = { 6 } },
    metal = { part = "hook", values = { 4, 5 } },
    close = { part = "distance", values = { 1, 2 } },
    middle = { part = "distance", values = { 3, 4 } },
    far = { part = "distance", values = { 5, 6 } },
}
for bait, word in ipairs(Tackle.BAIT_WORDS) do Tackle.HINTS[word] = { part = "bait", values = { bait } } end

-- The fisherman's bait hint names a kind of creature and a colour, which together pick one bait.
Tackle.BAIT_KINDS = { wriggling = { 1, 2 }, leaping = { 3, 4 }, fluttering = { 7, 8 }, shellfish = { 5, 6 } }
Tackle.BAIT_COLOURS = { red = { 1, 6 }, brown = { 2, 3 }, green = { 4, 7 }, grey = { 5, 8 } }

-- Shorthand forms of hints that players may use to share hints.
Tackle.SHORT_WORDS = {
    standard = "std", slim = "slim", large = "lg", double = "dbl", metal = "bw",
    close = "12", middle = "34", far = "56",
    worm = "worm", maggot = "mag", cricket = "crick", locust = "loc", crayfish = "cray", shrimp = "shrimp",
    -- A moth with unspecified colour is the grey one.
    greenmoth = "gmoth", greymoth = "moth",
}
Tackle.KIND_WORDS = { wriggling = "wrig", leaping = "leap", fluttering = "flutter", shellfish = "shell" }
for kind, word in pairs(Tackle.KIND_WORDS) do
    Tackle.HINTS[word] = { part = "bait", values = Tackle.BAIT_KINDS[kind] }
end

Tackle.HINT_WORDS = {}
for word in pairs(Tackle.HINTS) do Tackle.HINT_WORDS[word] = word end
for word, short in pairs(Tackle.SHORT_WORDS) do Tackle.HINT_WORDS[short] = word end

-- Other words players may use to share hints.
local ALIASES = {
    standard = { "normal", "stnd", "reg" }, slim = { "small" }, large = { "wide", "big", "lrg" },
    double = { "nibble", "dub", "2x" }, metal = { "wb", "bone", "wood", "wooden" },
    close = { "near", "short" }, middle = { "mid", "med", "fair" }, far = { "long" },
    maggot = { "magg" }, cricket = { "cri", "crk" }, shrimp = { "shr" }, greenmoth = { "grmoth" },
}
for word, aliases in pairs(ALIASES) do
    for _, alias in ipairs(aliases) do Tackle.HINT_WORDS[alias] = word end
end
for kind, word in pairs(Tackle.KIND_WORDS) do Tackle.HINT_WORDS[kind] = word end

-- What the fisherman says for the hook and distance hints. Used to parse the hint from the dialogue box.
Tackle.HINT_PHRASES = {
    { "fairly normal", "standard" },
    { "small mouth", "slim" },
    { "wide mouth", "large" },
    { "nibble", "double" },
    { "spot metal", "metal" },
    { "close to the shore", "close" },
    { "fair distance from the shore", "middle" },
    { "far from the shore", "far" },
}

return Tackle
