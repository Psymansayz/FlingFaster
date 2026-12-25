-- Shows four rows in the status overlay's score panel during a game, in place of the game's own: total fish, total
-- weight, and big fish and assists out of the most a game allows. The game's rows have the heaviest fish instead of
-- the big fish, whose count it only shows in brackets after the total fish.

local GameIds = require("src/data/game_ids")

local Scoreboard = {}

local LABELS = { "Total fish:", "Total weight:", "Big fish:", "Assists:" }
-- The rows stand where the game's own do.
local PANEL_BORDER = 4
local FIRST_ROW_Y, ROW_STEP, ROW_HEIGHT = 5, 15, 14
local LABEL_X, LABEL_WIDTH = 5, 100
local VALUE_X, VALUE_WIDTH = 109, 41

local layer = nil -- holds the rows while they show
local values = {} -- by row, the value's text component
local shownValues = {} -- by row, the text it shows

-- A text that looks like the game's one with the id.
local function newText(gameTextID, x, row, width)
    local text, gameText = ui.Text.new(layer), ui.Interfaces:GetComponent(gameTextID)
    text:SetPos(x, FIRST_ROW_Y + ROW_STEP * (row - 1))
    text:SetSize(width, ROW_HEIGHT)
    text.font, text.rgba, text.isShadowed = gameText.font, gameText.rgba, gameText.isShadowed
    text.alignHorizontal, text.alignVertical = gameText.alignHorizontal, gameText.alignVertical
    text.maxLines = 1
    text.clickthrough = true
    return text
end

local function open(gameRows)
    layer, values, shownValues = ui.Layer.new(gameRows.parent), {}, {}
    layer:SetPos(PANEL_BORDER, PANEL_BORDER)
    layer:SetSize(-2 * PANEL_BORDER, -2 * PANEL_BORDER, 1.0, 1.0)
    layer.clickthrough = true
    layer:MoveToFront()
    for index, label in ipairs(LABELS) do
        newText(GameIds.totalFishLabel, LABEL_X, index, LABEL_WIDTH).content = label
        values[index] = newText(GameIds.totalFishText, VALUE_X, index, VALUE_WIDTH)
    end
    gameRows.hidden = true
end

-- Gives the panel back to the game.
function Scoreboard.close()
    local gameRows = layer ~= nil and ui.Interfaces:GetComponent(GameIds.scoreRows)
    if gameRows then
        gameRows.hidden = false
        pcall(function()
            local _ = _ENV -- the client refuses Destroy from a function without it, which this one wouldn't have
            layer:Destroy()
        end)
    end
    layer = nil
end

-- Called when the display opens, at each catch and at each tick of a game. The overlay may load after the
-- display opens, or again during the game, which takes the rows away and shows the game's own.
function Scoreboard.update()
    local gameRows = ui.Interfaces:GetComponent(GameIds.scoreRows)
    if gameRows == nil then return end
    if layer == nil or not gameRows.hidden then
        Scoreboard.close()
        open(gameRows)
    end
    local assists = ui.Interfaces:GetComponent(GameIds.totalAssistsText).content
    local scores = { tostring(GameIds.totalFish.value), tostring(GameIds.totalWeight.value),
        GameIds.totalBigFish.value .. "/3", assists .. "/6" }
    for index, value in ipairs(scores) do
        if shownValues[index] ~= value then
            values[index].content, shownValues[index] = value, value
        end
    end
end

return Scoreboard
