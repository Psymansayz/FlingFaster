-- The helper's panel: a table of each fish's known information. Clicking a row chooses its fish, and clicking it again
-- lets it go. Dragging its edges resizes it, and its texts take the largest font that fits, so it needs no scroll bar.

local Tackle = require("src/data/tackle")
local GameIds = require("src/data/game_ids")
local Solver = require("src/game/solver")
local Settings = require("src/settings")
local ErrorReport = require("src/error_report")

local Panel = {}

local ROW_COUNT = #Tackle.SPECIES + 1 -- the header and a row a fish
local BORDER = 4
-- The fonts for the cells and the header, smallest first, the lowest row that both fit in, and the room beside a text.
local SIZES = {
    { cellFont = "MUSEO_SANS_11PT_REGULAR", headerFont = "MUSEO_SANS_11PT_REGULAR", rowHeight = 16, padding = 4 },
    { cellFont = "MUSEO_SANS_13PT_REGULAR", headerFont = "MUSEO_SANS_15PT_BOLD", rowHeight = 23, padding = 8 },
    { cellFont = "MUSEO_SANS_15PT_REGULAR", headerFont = "MUSEO_SANS_17PT_BOLD", rowHeight = 26, padding = 8 },
    { cellFont = "MUSEO_SANS_17PT_REGULAR", headerFont = "MUSEO_SANS_19PT_BOLD", rowHeight = 29, padding = 8 },
    { cellFont = "MUSEO_SANS_19PT_REGULAR", headerFont = "MUSEO_SANS_21PT_BOLD", rowHeight = 32, padding = 8 },
    { cellFont = "MUSEO_SANS_21PT_REGULAR", headerFont = "MUSEO_SANS_24PT_BOLD", rowHeight = 36, padding = 8 },
    { cellFont = "MUSEO_SANS_24PT_REGULAR", headerFont = "MUSEO_SANS_27PT_BOLD", rowHeight = 41, padding = 8 },
}
local SMALLEST, DEFAULT = SIZES[1], SIZES[2]
local DEFAULT_ROW_HEIGHT = 26
local CELL_RGBA = 0xE7D7B0FF
local HEADER_RGBA = 0xF2C66DFF
local HEADER_FILL, HEADER_TOP_LINE, HEADER_BOTTOM_LINE = 0x2A231BFF, 0x3A3024FF, 0x6B5530FF
local ODD_ROW_FILL, EVEN_ROW_FILL = 0x13110EFF, 0x181510FF
local MOST_CHOICES_LISTED = 2
local UNCERTAIN_COLOUR = "<col=a2967b>" -- CELL_RGBA, dimmer
local CONFIRMED_COLOUR = "<col=00ff00>"
local COLOUR_END = "</col>"
local CHOSEN_RGBA = 0xFFD200FF
local CHOSEN_THICKNESS = 2

Panel.chosenFish = nil -- the fish whose row is outlined, until the table closes
Panel.onFishChosen = nil -- set by main.lua: a row was clicked

local panel = nil
local grid = nil -- the layer that holds the rows and fills the panel
-- By species, with the header at 0: its layer, its text components and the texts they show by column key, and the
-- outline that marks it as chosen.
local rows = {}

local DISTANCE_NAMES = {}
for distance = 1, Tackle.DISTANCE_COUNT do DISTANCE_NAMES[distance] = tostring(distance) end
-- Shorter names for a cell listing two choices, joined by PAIR_JOIN, so a column isn't widened to fit two full names.
local BAIT_PAIR_NAMES = { "Worm", "Mag", "Crick", "Loc", "Cray", "Shrimp", "G moth", "Moth" }
local HOOK_PAIR_NAMES = { "Std", "Slim", "Large", "Bone", "Wood", "Dbl" }
local PAIR_JOIN = "/"

-- Every text a tackle part's cell could need to show. Used to determine minimum needed column width.
local function choiceTexts(names, pairNames)
    local texts = { "?" }
    for count = MOST_CHOICES_LISTED + 1, #names - 1 do texts[#texts + 1] = count .. " left" end
    for first = 1, #names do
        texts[#texts + 1] = names[first]
        for second = first + 1, #names do texts[#texts + 1] = pairNames[first] .. PAIR_JOIN .. pairNames[second] end
    end
    return texts
end

local function onRowClicked(species)
    if Panel.chosenFish ~= nil then rows[Panel.chosenFish].outline.hidden = true end
    Panel.chosenFish = Panel.chosenFish ~= species and species or nil
    if Panel.chosenFish ~= nil then rows[species].outline.hidden = false end
    Panel.onFishChosen()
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

-- Sets the columns' widths and their sum for a size of the texts, the first time it is needed.
local function measure(size)
    if size.width ~= nil then return end
    local cellFont, headerFont = config.Font[size.cellFont], config.Font[size.headerFont]
    size.columnWidths, size.width = {}, 0
    for index, column in ipairs(COLUMNS) do
        local widest = headerFont:GetStringWidth(column.label, false)
        for _, text in ipairs(column.texts) do widest = math.max(widest, cellFont:GetStringWidth(text, false)) end
        size.columnWidths[index] = widest + size.padding * 2
        size.width = size.width + size.columnWidths[index]
    end
end

-- The rectangle is as wide as its row, and as high unless a height is given.
local function newFill(layer, rgba, height)
    local fill = ui.Rectangle.new(layer)
    fill:SetSize(0, height or 0, 1.0, height and 0 or 1.0)
    fill.fill = true
    fill.rgba = rgba
    fill.clickthrough = true
    return fill
end

-- What is made later is drawn over what was made before.
local function newRow(species)
    local isHeader = species == 0
    local row = { layer = ui.Layer.new(grid), texts = {}, shown = {} }
    newFill(row.layer, isHeader and HEADER_FILL or species % 2 == 1 and ODD_ROW_FILL or EVEN_ROW_FILL)
    for _, column in ipairs(COLUMNS) do
        local text = ui.Text.new(row.layer)
        text.content = isHeader and column.label or ""
        text.rgba = isHeader and HEADER_RGBA or CELL_RGBA
        text.maxLines = 1
        text.alignVertical = ui.AlignMode.CENTRE
        text.clickthrough = true
        row.texts[column.key] = text
    end
    if isHeader then
        newFill(row.layer, HEADER_TOP_LINE, 1)
        newFill(row.layer, HEADER_BOTTOM_LINE, 2):SetPos(0, -2, 0, 1.0)
        return row
    end
    row.outline = ui.Rectangle.new(row.layer)
    row.outline:SetSize(0, 0, 1.0, 1.0)
    row.outline.fill = false
    row.outline.rgba = CHOSEN_RGBA
    row.outline.outlineThickness = CHOSEN_THICKNESS
    row.outline.clickthrough = true
    row.outline.hidden = true
    row.layer.clickthrough = false
    row.layer:Subscribe(ui.Hook.ONCLICK, function()
        ErrorReport.run("a click on the table", onRowClicked, species)
        return false
    end)
    return row
end

-- The largest size of the texts that fits, or the smallest.
local function sizeFor(width, height)
    local fitting = SMALLEST
    for _, size in ipairs(SIZES) do
        if size.rowHeight * ROW_COUNT > height then break end
        measure(size)
        if size.width > width then break end
        fitting = size
    end
    return fitting
end

-- Spreads the rows and columns over the panel, whatever its size.
local function layOut()
    local width, height = math.floor(grid.width), math.floor(grid.height)
    local size = sizeFor(width, height)
    for index = 0, #rows do
        local row, top, bottom = rows[index], height * index // ROW_COUNT, height * (index + 1) // ROW_COUNT
        row.layer:SetPos(0, top)
        row.layer:SetSize(width, bottom - top)
        local font, left, widths = id.Font[index == 0 and size.headerFont or size.cellFont], 0, 0
        for number, column in ipairs(COLUMNS) do
            widths = widths + size.columnWidths[number]
            local text, right = row.texts[column.key], width * widths // size.width
            text:SetPos(left + size.padding, 0)
            text:SetSize(right - left - size.padding * 2, bottom - top)
            text.font = font
            left = right
        end
    end
end

local function onResize()
    layOut()
    Settings.setPanelSize(panel.root.x, panel.root.y, panel.root.width, panel.root.height)
end

local function build()
    local parent = ui.Interfaces:GetComponent(GameIds.uiLayer)
    measure(SMALLEST)
    measure(DEFAULT)
    local x, y = Settings.panelPosition()
    local width, height = Settings.panelSize()
    panel = prettyui.Panel.new(parent, {
        categoryID = "auto", x = x, y = y, scrollable = false, resizable = true,
        width = math.min(width or DEFAULT.width + BORDER * 2, parent.width), -- the window may be smaller than before
        height = math.min(height or DEFAULT_ROW_HEIGHT * ROW_COUNT + BORDER * 2, parent.height),
        minWidth = SMALLEST.width + BORDER * 2, minHeight = SMALLEST.rowHeight * ROW_COUNT + BORDER * 2,
        onPositionChange = function(_, movedX, movedY) Settings.setPanelPosition(movedX, movedY) end,
    })
    grid = ui.Layer.new(panel.content)
    grid:SetSize(0, 0, 1.0, 1.0)
    for species = 0, #Tackle.SPECIES do rows[species] = newRow(species) end
    layOut()
    -- The client sends this only to components whose size follows another's, so not to the panel itself.
    grid:Subscribe(ui.Hook.ONRESIZE, function() ErrorReport.run("resizing the table", onResize) end)
end

function Panel.close()
    if panel == nil then return end
    Settings.savePanelSize()
    panel:Destroy()
    panel, grid, rows, Panel.chosenFish = nil, nil, {}, nil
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
    if certain & (certain - 1) == 0 then return CONFIRMED_COLOUR .. text .. COLOUR_END end
    return text
end

local function setCell(species, key, text)
    local row = rows[species]
    if row.shown[key] ~= text then
        row.shown[key] = text
        row.texts[key].content = text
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
