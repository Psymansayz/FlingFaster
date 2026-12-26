-- The game's names for the variables and components the plugin reads, looked up once at load.

local Tackle = require("src/data/tackle")

local GameIds = {}

-- The last catch. The game sends all of them on a catch, the rating last.
GameIds.resultFish = var.VarClient.FISHCOMP_RESULT_FISH
GameIds.resultHabitat = var.VarClient.FISHCOMP_RESULT_HABITAT
GameIds.resultBait = var.VarClient.FISHCOMP_RESULT_BAIT
GameIds.resultHook = var.VarClient.FISHCOMP_RESULT_HOOK
GameIds.resultDistance = var.VarClient.FISHCOMP_RESULT_DISTANCE
GameIds.resultWeight = var.VarClient.FISHCOMP_RESULT_WEIGHT
GameIds.resultBigFish = var.VarClient.FISHCOMP_RESULT_BIG_FISH -- 1: the player's own big fish, 2: an assist, else 0
GameIds.resultRating = var.VarClient.FISHCOMP_RESULT_RATING

-- The control panel's current selection.
GameIds.chosenBait = var.VarClient.FISHCOMP_CLIENT_BAIT
GameIds.chosenHook = var.VarClient.FISHCOMP_CLIENT_HOOK
GameIds.chosenWeights = { var.VarClient.FISHCOMP_CLIENT_WEIGHT_1, var.VarClient.FISHCOMP_CLIENT_WEIGHT_2,
    var.VarClient.FISHCOMP_CLIENT_WEIGHT_3 }

-- The tackle on the line, which the server changes only when a fish is caught or the line is recast.
-- These are varbits of the varp FISHCOMP_TEMP1.
GameIds.castBait = var.VarPlayer.FISHCOMP_BAIT
GameIds.castHook = var.VarPlayer.FISHCOMP_HOOK
GameIds.castDistance = var.VarPlayer.FISHCOMP_DISTANCE

-- This game's number of catches of the heaviest species.
-- A rise at a catch marks that fish as the heaviest species.
-- It is a varbit of FISHCOMP_PERM1 and is updated before the catch's results arrive.
GameIds.heavyFishCaught = var.VarPlayer.FISHCOMP_HEAVY_FISH_CAUGHT

-- The mechanics of the big fish chance are not known, but this varbit rises with some perfect catches, up to 9.
-- A value of 10 indicates that a big fish is on the line.
-- It is a varbit of varp FISHCOMP_PERM6.
GameIds.bigFishChance = var.VarPlayer.FISHCOMP_BIGFISH_CHANCE

-- The object a hooked big fish is, on its tile in the water.
GameIds.bigFishObject = id.Loc.FISHCOMP_BIG_FISH

-- Each fish's found flag, by species: 1 once it is caught at 100% this game, and 0 after the game. It is set just
-- before the catch's results arrive, and is right when the plugin loads during a game.
GameIds.fishFound = {}
for species = 1, #Tackle.SPECIES do
    GameIds.fishFound[species] = var.VarPlayer["FISHCOMP_TOP_RATING_FISH_" .. species]
end

-- This game's score, 0 after the game. No variable holds the assists (FISHCOMP_TOTAL_ASSISTS stays 0), so they are read
-- from the game's text.
GameIds.totalFish = var.VarPlayer.FISHCOMP_TOTAL_FISH
GameIds.totalWeight = var.VarPlayer.FISHCOMP_TOTAL_WEIGHT -- in kg
GameIds.totalBigFish = var.VarPlayer.FISHCOMP_TOTAL_BIG_FISH
GameIds.totalAssistsText = id.Component.FISHCOMP_OVERLAY__TOTAL_ASSISTS_TXT

-- The layer of the status overlay's score panel that holds only the game's rows, and one row's label and value.
GameIds.scoreRows = id.Component.FISHCOMP_OVERLAY__FISHCOMP_LEFT_PANEL_CONTENT
GameIds.totalFishLabel = id.Component.FISHCOMP_OVERLAY__COM_9
GameIds.totalFishText = id.Component.FISHCOMP_OVERLAY__TOTAL_FISH_TXT

-- The depletion level of the habitat the player is fishing at, as text, on the status overlay. No variable holds it.
GameIds.depletionLevelText = id.Component.FISHCOMP_OVERLAY__DEPLETION_LEVEL_TEXT

-- The status overlay's countdown: to the next game in the waiting area, and to a game's end during it.
-- "00" while more than 5 minutes from the next game. No variable holds it.
-- While it shows in the waiting area, a game is coming, so the plugin opens its table and asks for Ratings (main.lua).
GameIds.countdownMinutes = id.Component.FISHCOMP_OVERLAY__COUNTDOWN_MM_TEXT
GameIds.countdownSeconds = id.Component.FISHCOMP_OVERLAY__COUNTDOWN_SS_TEXT

-- Sent just before a dialogue box is filled.
GameIds.dialogueUpdate = var.VarPlayer.CHAT_V3_UPDATE_INTERFACE

-- The NPC's line in a dialogue box.
GameIds.npcLineText = id.Component.CHAT_V2_LEFT__CHAT_TEXT

-- The NPC's line in the full-screen dialogue box.
GameIds.fullScreenNpcLineText = id.Component.CHAT_V3__CHAT_TEXT

-- The Ratings interface, a row for each of the six fish: its name ("Tumult bass"), habitat ("Docks"), and once its
-- tackle is found, its weight class ("Heavy"), bait ("Cray"), hook ("Wooden") and distance ("6"); "?" until then.
GameIds.ratingsInterface = id.Interface.FISHCOMP_STATBLOCK
GameIds.ratingsRows = {}
for row = 1, #Tackle.SPECIES do
    local prefix = "FISHCOMP_STATBLOCK__FISH_" .. row
    GameIds.ratingsRows[row] = {
        name = id.Component["FISHCOMP_STATBLOCK__FISH_NAME_" .. row .. "_TXT"],
        habitat = id.Component[prefix .. "_HABITAT_TXT"],
        weight = id.Component[prefix .. "_WEIGHT_TXT"],
        bait = id.Component[prefix .. "_BAIT_TXT"],
        hook = id.Component[prefix .. "_HOOK_TXT"],
        distance = id.Component[prefix .. "_DISTANCE_TXT"],
    }
end

-- The layer the plugin's table and boxes are drawn in.
-- This layer sits above normal game UI but below the map and the full-screen dialogue.
GameIds.uiLayer = id.Component.TOPLEVEL_V2__WARNING_OVERLAYS

GameIds.controlPanel = id.Component.FISHCOMP_SIDE__MAIN_LAYER
-- The control panel's buttons, in the order of the game's values (see src/data/tackle.lua).
local function buttons(names)
    local list = {}
    for index, name in ipairs(names) do list[index] = id.Component["FISHCOMP_SIDE__" .. name] end
    return list
end
GameIds.baitButtons = buttons({ "BAIT_WORM_LAYER", "BAIT_MAGGOT_LAYER", "BAIT_CRICKET_LAYER", "BAIT_LOCUST_LAYER",
    "BAIT_CRAY_LAYER", "BAIT_SHRIMP_LAYER", "BAIT_GREEN_MOTH_LAYER", "BAIT_MOTH_LAYER" })
GameIds.hookButtons = buttons({ "HOOK_STANDARD_LAYER", "HOOK_SLIM_LAYER", "HOOK_LARGE_LAYER", "HOOK_BONE_LAYER",
    "HOOK_WOOD_LAYER", "HOOK_DOUBLE_LAYER" })
GameIds.weightButtons = buttons({ "WEIGHT_SMALL_LAYER", "WEIGHT_MED_LAYER", "WEIGHT_LARGE_LAYER" })
GameIds.castButton = id.Component.FISHCOMP_SIDE__CAST_BUTTON_LAYER
-- The minigames button under the control panel, which the plugin hides when displaying text.
GameIds.minigamesButton = id.Component.MINIGAMES_DEFAULT__OPEN_PARENT_BUTTON
-- The minigame window that holds the control panel in a game.
GameIds.minigameWindow = id.Component.TOPLEVEL_V2__MINIGAME_WINDOW_CONTENT
-- In the waiting area the first dynamic child (category 0, id 0) of this layer is the line, "No minigame is currently
-- active", which the plugin hides while the player's hint shows over it.
GameIds.minigameBuildLayer = id.Component.MINIGAMES_DEFAULT__BUILD_LAYER
-- The status overlay's button that opens the Ratings interface.
GameIds.ratingsButton = id.Component.FISHCOMP_OVERLAY__STATBLOCK_BUTTON_LAYER

return GameIds
