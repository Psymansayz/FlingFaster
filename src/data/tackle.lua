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
-- The weight classes, lightest first. In each game there is one fish of each.
-- An average fish read from ratings mid-game with no catch data is treated as the heavier of the two averages.
Tackle.WEIGHT_CLASSES = { "Lightest", "Light", "Average", "Average", "Heavy", "Heaviest" }
Tackle.WEIGHT_CLASS_BY_NAME = indexByName(Tackle.WEIGHT_CLASSES)
Tackle.AVERAGE_CLASS, Tackle.HEAVIEST_CLASS = 4, 6
-- A fish's perfect catches all weigh the same last digit, which tells its class. 9 is the heaviest's too, but the game
-- counts those catches in FISHCOMP_HEAVY_FISH_CAUGHT.
Tackle.WEIGHT_CLASS_BY_LAST_DIGIT = { [9] = 1, [3] = 2, [2] = 3, [7] = 3, [1] = 4, [0] = 5, [5] = 5 }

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
    bone = { part = "hook", values = { 4 } },
    wooden = { part = "hook", values = { 5 } },
    close = { part = "distance", values = { 1, 2 } },
    middle = { part = "distance", values = { 3, 4 } },
    far = { part = "distance", values = { 5, 6 } },
    wriggling = { part = "bait", values = { 1, 2 } },
    leaping = { part = "bait", values = { 3, 4 } },
    shellfish = { part = "bait", values = { 5, 6 } },
    fluttering = { part = "bait", values = { 7, 8 } },
}
for bait, word in ipairs(Tackle.BAIT_WORDS) do Tackle.HINTS[word] = { part = "bait", values = { bait } } end
for distance = 1, Tackle.DISTANCE_COUNT do
    Tackle.HINTS[tostring(distance)] = { part = "distance", values = { distance } }
end
-- What bone and wood mean in a found tackle. In a hint both mean metal, as the fisherman doesn't tell them apart.
Tackle.EXACT_HOOKS = { bone = "bone", wood = "wooden" }

-- The fisherman's bait hint names a kind of creature and a colour, which together pick one bait.
Tackle.BAIT_BY_KIND = {
    wriggling = { red = 1, brown = 2 }, leaping = { brown = 3, green = 4 },
    shellfish = { grey = 5, red = 6 }, fluttering = { green = 7, grey = 8 },
}

-- The words players type for each hint besides its name. The first is the one the plugin suggests for sharing it.
local TYPED_WORDS = {
    standard = { "std", "normal", "stnd", "reg" }, slim = { "slim", "small" }, large = { "lg", "wide", "big", "lrg" },
    double = { "dbl", "nibble", "dub", "2x" }, metal = { "bw", "wb", "bone", "wood", "wooden" },
    close = { "12", "near", "short" }, middle = { "34", "mid", "med", "fair" }, far = { "56", "long" },
    worm = { "worm" }, maggot = { "mag", "magg" }, cricket = { "crick", "cri", "crk" }, locust = { "loc" },
    crayfish = { "cray" }, shrimp = { "shrimp", "shr" },
    -- A moth with unspecified colour is the grey one.
    greenmoth = { "gmoth", "grmoth", "greenm" }, greymoth = { "moth", "graymoth", "greym", "graym" },
    wriggling = { "wrig" }, leaping = { "leap" }, shellfish = { "shell" }, fluttering = { "flutter" },
}
Tackle.HINT_WORDS, Tackle.SHORT_WORDS = {}, {}
for word in pairs(Tackle.HINTS) do Tackle.HINT_WORDS[word] = word end
for word, typed in pairs(TYPED_WORDS) do
    Tackle.SHORT_WORDS[word] = typed[1]
    for _, other in ipairs(typed) do Tackle.HINT_WORDS[other] = word end
end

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
