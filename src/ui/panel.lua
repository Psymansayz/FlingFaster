-- The helper's panel: a table of each fish's known information.

local Tackle = require("src/data/tackle")
local GameIds = require("src/data/game_ids")
local Solver = require("src/game/solver")
local Settings = require("src/settings")
local ErrorReport = require("src/error_report")

local Panel = {}

local ROW_HEIGHT = 26
local TABLE_HEIGHT = ROW_HEIGHT * (#Tackle.SPECIES + 1) -- the header and a row a fish, so no scroll bar shows
local BORDER = 4
local CELL_PADDING = 8
local CELL_FONT = config.Font.MUSEO_SANS_13PT_REGULAR
local HEADER_FONT = config.Font.MUSEO_SANS_15PT_BOLD
local CELL_FONT_ID = id.Font.MUSEO_SANS_13PT_REGULAR
local CELL_RGBA = 0xE7D7B0FF
local MOST_CHOICES_LISTED = 2
local UNCERTAIN_COLOUR = "<col=ffd200>"
local CONFIRMED_COLOUR = "<col=00ff00>"
local COLOUR_END = "</col>"

local panel = nil
local shownTexts = {} -- by row and column, the text each cell shows
local cellTexts = {} -- by row and column, the cell's text components

local DISTANCE_NAMES = {}
for distance = 1, Tackle.DISTANCE_COUNT do DISTANCE_NAMES[distance] = tostring(distance) end
-- Shorter names for a cell listing two choices, joined by PAIR_JOIN, so a column isn't widened to fit two full names.
local BAIT_PAIR_NAMES = { "Worm", "Mag", "Crick", "Loc", "Cray", "Shrimp", "G moth", "Moth" }
local HOOK_PAIR_NAMES = { "Std", "Slim", "Large", "Bone", "Wood", "Dbl" }
local PAIR_JOIN = "/"

-- Every combination of parts that a text could need to show. Used to determine minimum needed column width.
local function choiceTexts(names, pairNames)
    local texts = { "?", "none" }
    for count = MOST_CHOICES_LISTED + 1, #names - 1 do texts[#texts + 1] = count .. " left" end
    for first = 1, #names do
        texts[#texts + 1] = names[first]
        for second = first + 1, #names do texts[#texts + 1] = pairNames[first] .. PAIR_JOIN .. pairNames[second] end
    end
    return texts
end

local function cellRenderer(key)
    return function(cell, _, width, height, rowIndex)
        local text = prettyui.NewComponent(ui.Text, cell)
        text:SetPos(CELL_PADDING, 0)
        text:SetSize(width - CELL_PADDING * 2, height)
        text.font = CELL_FONT_ID
        text.rgba = CELL_RGBA
        text.maxLines = 1
        text.alignVertical = ui.AlignMode.CENTRE
        text.clickthrough = true
        text.content = shownTexts[rowIndex][key] or ""
        local texts = cellTexts[rowIndex][key] or {}
        texts[#texts + 1] = text
        cellTexts[rowIndex][key] = texts
    end
end

-- Each column with every text it could show, so it can be exactly as wide as the widest.
local COLUMNS = {
    { key = "fish", label = "Fish", texts = Tackle.SPECIES },
    { key = "habitat", label = "Habitat", texts = { "?", table.unpack(Tackle.HABITATS) } },
    { key = "weight", label = "Weight", texts = { "?", table.unpack(Tackle.WEIGHT_CLASSES) } },
    { key = "bait", label = "Bait", texts = choiceTexts(Tackle.BAITS, BAIT_PAIR_NAMES) },
    { key = "hook", label = "Hook", texts = choiceTexts(Tackle.HOOKS, HOOK_PAIR_NAMES) },
    { key = "distance", label = "Distance", texts = choiceTexts(DISTANCE_NAMES, DISTANCE_NAMES) },
}
for _, column in ipairs(COLUMNS) do column.render = cellRenderer(column.key) end

local function setColumnWidths()
    local total = 0
    for _, column in ipairs(COLUMNS) do
        local widest = HEADER_FONT:GetStringWidth(column.label, false)
        for _, text in ipairs(column.texts) do widest = math.max(widest, CELL_FONT:GetStringWidth(text, false)) end
        column.width = widest + CELL_PADDING * 2
        total = total + column.width
    end
    return total
end

local function build()
    local parent = ui.Interfaces:GetComponent(GameIds.uiLayer)
    local tableWidth = setColumnWidths()
    local x, y = Settings.panelPosition()
    panel = prettyui.Panel.new(parent, {
        categoryID = "auto", x = x, y = y, scrollable = false, layout = { padding = 0, startY = 0 },
        width = tableWidth + BORDER * 2, height = TABLE_HEIGHT + BORDER * 2,
        onPositionChange = function(_, movedX, movedY) Settings.setPanelPosition(movedX, movedY) end,
    })
    for species = 1, #Tackle.SPECIES do shownTexts[species], cellTexts[species] = {}, {} end
    panel:AddTable({
        width = tableWidth, height = TABLE_HEIGHT, rowHeight = ROW_HEIGHT, headerHeight = ROW_HEIGHT,
        padding = CELL_PADDING, colours = { text = CELL_RGBA }, columns = COLUMNS, rows = shownTexts,
    })
end

function Panel.close()
    if panel == nil then return end
    panel:Destroy()
    panel, shownTexts, cellTexts = nil, {}, {}
end

function Panel.open()
    if panel ~= nil then return end
    if not ErrorReport.run("opening the table", build) then Panel.close() end
end

-- The choices left for one part of a fish's tackle: the names when there are 1 or 2, or how
-- many there are, and whether only one is left.
local function describeChoices(values, names, pairNames)
    if #values == 0 then return "none", false end
    if #values == #names then return "?", false end
    if #values > MOST_CHOICES_LISTED then return #values .. " left", false end
    if #values == 1 then return names[values[1]], true end
    return pairNames[values[1]] .. PAIR_JOIN .. pairNames[values[2]], false
end

-- The parts (bait, hook, distance) of each fish that another player's believed hint narrows.
local function uncertainParts()
    local parts = {}
    for _, hint in ipairs(Solver.hints()) do
        if hint.fromOtherPlayer and not hint.rejected then
            parts[hint.species] = parts[hint.species] or {}
            parts[hint.species][Tackle.HINTS[hint.word].part] = true
        end
    end
    return parts
end

local function fishRows()
    local uncertain = uncertainParts()
    local rows = {}
    for species, name in ipairs(Tackle.SPECIES) do
        local baits, hooks, distances = Solver.partValues(species)
        local habitat = Solver.habitat(species)
        local weightClass = Solver.weightClass(species)
        local found = Solver.solvedTackle(species) ~= nil
        local function part(key, values, names, pairNames)
            local text, onlyOneLeft = describeChoices(values, names, pairNames)
            if not found and uncertain[species] and uncertain[species][key] then
                return UNCERTAIN_COLOUR .. text .. COLOUR_END
            end
            if onlyOneLeft then return CONFIRMED_COLOUR .. text .. COLOUR_END end
            return text
        end
        rows[species] = {
            fish = GameIds.fishFound[species].value == 1 and (CONFIRMED_COLOUR .. name .. COLOUR_END) or name,
            habitat = habitat ~= nil and Tackle.HABITATS[habitat] or "?",
            weight = weightClass ~= nil and Tackle.WEIGHT_CLASSES[weightClass] or "?",
            bait = part("bait", baits, Tackle.BAITS, BAIT_PAIR_NAMES),
            hook = part("hook", hooks, Tackle.HOOKS, HOOK_PAIR_NAMES),
            distance = part("distance", distances, DISTANCE_NAMES, DISTANCE_NAMES),
        }
    end
    return rows
end

function Panel.refresh()
    if panel == nil then return end
    for species, row in ipairs(fishRows()) do
        for key, text in pairs(row) do
            if shownTexts[species][key] ~= text then
                shownTexts[species][key] = text
                for _, component in ipairs(cellTexts[species][key]) do component.content = text end
            end
        end
    end
end

return Panel
