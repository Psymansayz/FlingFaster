-- The helper's panel: a table of each fish's known information. Clicking a row chooses its fish, and clicking it again
-- lets it go.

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
local UNCERTAIN_COLOUR = "<col=a2967b>" -- CELL_RGBA, dimmer
local CONFIRMED_COLOUR = "<col=00ff00>"
local COLOUR_END = "</col>"
local CHOSEN_RGBA = 0xFFD200FF
local CHOSEN_THICKNESS = 2

Panel.chosenFish = nil -- the fish whose row is outlined, until the table closes
Panel.onFishChosen = nil -- set by main.lua: a row was clicked

local panel = nil
local chosenOutline = nil
local shownTexts = {} -- by row and column, the text each cell shows
local cellTexts = {} -- by row and column, the cell's text component

local DISTANCE_NAMES = {}
for distance = 1, Tackle.DISTANCE_COUNT do DISTANCE_NAMES[distance] = tostring(distance) end
-- Shorter names for a cell listing two choices, joined by PAIR_JOIN, so a column isn't widened to fit two full names.
local BAIT_PAIR_NAMES = { "Worm", "Mag", "Crick", "Loc", "Cray", "Shrimp", "G moth", "Moth" }
local HOOK_PAIR_NAMES = { "Std", "Slim", "Large", "Bone", "Wood", "Dbl" }
local PAIR_JOIN = "/"

-- Every text a tackle part's cell could need to show. Used to determine minimum needed column width.
local function choiceTexts(names, pairNames)
    local texts = { "?", "none" }
    for count = MOST_CHOICES_LISTED + 1, #names - 1 do texts[#texts + 1] = count .. " left" end
    for first = 1, #names do
        texts[#texts + 1] = names[first]
        for second = first + 1, #names do texts[#texts + 1] = pairNames[first] .. PAIR_JOIN .. pairNames[second] end
    end
    return texts
end

local function onRowClicked(species)
    Panel.chosenFish = Panel.chosenFish ~= species and species or nil
    chosenOutline:SetPos(0, ROW_HEIGHT * species) -- below the header
    chosenOutline.hidden = Panel.chosenFish == nil
    if Panel.chosenFish ~= nil then chosenOutline:MoveToFront() end
    Panel.onFishChosen()
end

local function cellRenderer(key)
    return function(cell, _, width, height, rowIndex)
        cell.clickthrough = false
        cell:Subscribe(ui.Hook.ONCLICK, function()
            ErrorReport.run("a click on the table", onRowClicked, rowIndex)
            return false
        end)
        local text = prettyui.NewComponent(ui.Text, cell)
        text:SetPos(CELL_PADDING, 0)
        text:SetSize(width - CELL_PADDING * 2, height)
        text.font = CELL_FONT_ID
        text.rgba = CELL_RGBA
        text.maxLines = 1
        text.alignVertical = ui.AlignMode.CENTRE
        text.clickthrough = true
        cellTexts[rowIndex][key] = text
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

local tableWidth = nil -- set with the columns' widths when the table is first built
local function setColumnWidths()
    tableWidth = 0
    for _, column in ipairs(COLUMNS) do
        local widest = HEADER_FONT:GetStringWidth(column.label, false)
        for _, text in ipairs(column.texts) do widest = math.max(widest, CELL_FONT:GetStringWidth(text, false)) end
        column.width = widest + CELL_PADDING * 2
        tableWidth = tableWidth + column.width
    end
end

local function build()
    local parent = ui.Interfaces:GetComponent(GameIds.uiLayer)
    if tableWidth == nil then setColumnWidths() end
    local x, y = Settings.panelPosition()
    panel = prettyui.Panel.new(parent, {
        categoryID = "auto", x = x, y = y, scrollable = false,
        width = tableWidth + BORDER * 2, height = TABLE_HEIGHT + BORDER * 2,
        onPositionChange = function(_, movedX, movedY) Settings.setPanelPosition(movedX, movedY) end,
    })
    for species = 1, #Tackle.SPECIES do shownTexts[species], cellTexts[species] = {}, {} end
    -- panel:AddTable would build a second, hidden table for the pop-out, which isn't used.
    prettyui.Table.new(panel.content, {
        width = tableWidth, height = TABLE_HEIGHT, rowHeight = ROW_HEIGHT, headerHeight = ROW_HEIGHT,
        padding = CELL_PADDING, columns = COLUMNS, rows = shownTexts,
    })
    chosenOutline = ui.Rectangle.new(panel.content) -- not by PrettyUI, whose components may be drawn under the table
    chosenOutline:SetSize(tableWidth, ROW_HEIGHT)
    chosenOutline.fill = false
    chosenOutline.rgba = CHOSEN_RGBA
    chosenOutline.outlineThickness = CHOSEN_THICKNESS
    chosenOutline.clickthrough = true
    chosenOutline.hidden = true
end

function Panel.close()
    if panel == nil then return end
    panel:Destroy()
    panel, chosenOutline, shownTexts, cellTexts, Panel.chosenFish = nil, nil, {}, {}, nil
end

function Panel.open()
    if panel ~= nil then return end
    if not ErrorReport.run("opening the table", build) then Panel.close() end
end

-- The choices left for one part of a fish's tackle, given as bits: the names when there are 1 or 2, or how many.
local function describeChoices(choices, names, pairNames)
    local left = {}
    for choice = 1, #names do
        if choices & (1 << (choice - 1)) ~= 0 then left[#left + 1] = choice end
    end
    if #left == 0 then return "none" end
    if #left == #names then return "?" end
    if #left > MOST_CHOICES_LISTED then return #left .. " left" end
    if #left == 1 then return names[left[1]] end
    return pairNames[left[1]] .. PAIR_JOIN .. pairNames[left[2]]
end

-- Dimmer while the choices are fewer than what is certain leaves, as other players' hints are believed too. Green once
-- it is certain that only one is left.
local function partText(species, part, names, pairNames)
    local choices, certain = Solver.choices(species, part)
    local text = describeChoices(choices, names, pairNames)
    if choices ~= certain then return UNCERTAIN_COLOUR .. text .. COLOUR_END end
    if certain ~= 0 and certain & (certain - 1) == 0 then return CONFIRMED_COLOUR .. text .. COLOUR_END end
    return text
end

local function setCell(species, key, text)
    if shownTexts[species][key] ~= text then
        shownTexts[species][key] = text
        cellTexts[species][key].content = text
    end
end

function Panel.refresh()
    if panel == nil then return end
    for species, name in ipairs(Tackle.SPECIES) do
        local found = GameIds.fishFound[species].value == 1
        setCell(species, "fish", found and CONFIRMED_COLOUR .. name .. COLOUR_END or name)
        setCell(species, "habitat", Tackle.HABITATS[Solver.habitat(species)] or "?")
        setCell(species, "weight", Tackle.WEIGHT_CLASSES[Solver.weightClass(species)] or "?")
        setCell(species, "bait", partText(species, "bait", Tackle.BAITS, BAIT_PAIR_NAMES))
        setCell(species, "hook", partText(species, "hook", Tackle.HOOKS, HOOK_PAIR_NAMES))
        setCell(species, "distance", partText(species, "distance", DISTANCE_NAMES, DISTANCE_NAMES))
    end
end

return Panel
