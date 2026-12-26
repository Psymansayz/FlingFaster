-- The settings and the table's position and size, saved in PersistentDB, and the plugin's settings page that changes the
-- settings.

local ErrorReport = require("src/error_report")

local Settings = {}

local OPTIONS = {
    { key = "quickCast", default = true, text = "Quick-cast indicator",
        tooltip = "Displays a shrinking green box on the Cast button the tick a player can click it to animation "
            .. "cancel." },
    { key = "bigFishGuard", default = true, text = "Big fish guard",
        tooltip = "Cover the Cast button while a big fish is hooked, so it isn't lost by accidentally casting again." },
    { key = "bigFishTiles", default = true, text = "Big fish tiles",
        tooltip = "Fill the tiles of other players' big fish near you in green until you have 6 assists. Hidden "
            .. "while you have a big fish of your own hooked." },
    { key = "hideTable", default = false, text = "Hide the table",
        tooltip = "Hides the table of each fish's habitat, weight and tackle; the highlights still guide you." },
    { key = "intelligentRouting", default = true, text = "Intelligent routing",
        tooltip = "Fish a habitat until it depletes a level before finding the others' tackles, while there is "
            .. "time. Later, go to the nearest of the least depleted habitats. When off, find all the tackles, then "
            .. "stop: the highlights show the best tackle for the habitat you are at." },
    { key = "navigation", default = true, text = "Navigation",
        tooltip = "Draw the way to the habitat to fish next. When off, the habitat is only named, and the tackle is "
            .. "for the habitat you are at." },
}

local PANEL_X_KEY, PANEL_Y_KEY = "panelX", "panelY"
local PANEL_WIDTH_KEY, PANEL_HEIGHT_KEY = "panelWidth", "panelHeight"
local CHECKBOX_LABEL_X = 22
local CHECKBOX_FONT = config.Font.MUSEO_SANS_15PT_REGULAR
local TOOLTIP_GAP = 8 -- between the end of the longest label and the tooltips
local DEFAULT_PANEL_X, DEFAULT_PANEL_Y = 40, 120

local values = {}
local settingsView = nil
Settings.onChange = nil -- called with the key after the player changes a setting

for _, option in ipairs(OPTIONS) do
    local saved = PersistentDB:GetInt(option.key)
    if saved == nil then values[option.key] = option.default else values[option.key] = saved == 1 end
end
local panelX = PersistentDB:GetInt(PANEL_X_KEY) or DEFAULT_PANEL_X
local panelY = PersistentDB:GetInt(PANEL_Y_KEY) or DEFAULT_PANEL_Y
-- nil until the player resizes the table
local panelWidth, panelHeight = PersistentDB:GetInt(PANEL_WIDTH_KEY), PersistentDB:GetInt(PANEL_HEIGHT_KEY)
local panelResized = false -- since its size was last saved

function Settings.get(key)
    return values[key]
end

local function set(key, selected)
    values[key] = selected
    PersistentDB:SetInt(key, selected and 1 or 0)
end

-- Where the table's top-left corner is on the screen.
function Settings.panelPosition()
    return panelX, panelY
end

function Settings.setPanelPosition(x, y)
    panelX, panelY = math.floor(x), math.floor(y)
    PersistentDB:SetInt(PANEL_X_KEY, panelX)
    PersistentDB:SetInt(PANEL_Y_KEY, panelY)
end

function Settings.panelSize()
    return panelWidth, panelHeight
end

-- Resizing the table can move it too. This is called at each step of a drag, so the table is saved once it closes.
function Settings.setPanelSize(x, y, width, height)
    panelX, panelY, panelWidth, panelHeight = math.floor(x), math.floor(y), math.floor(width), math.floor(height)
    panelResized = true
end

function Settings.savePanelSize()
    if not panelResized then return end
    panelResized = false
    Settings.setPanelPosition(panelX, panelY)
    PersistentDB:SetInt(PANEL_WIDTH_KEY, panelWidth)
    PersistentDB:SetInt(PANEL_HEIGHT_KEY, panelHeight)
end

local function closePage()
    if settingsView ~= nil then
        settingsView:Destroy()
        settingsView = nil
    end
end

local function buildPage(parent)
    closePage()
    settingsView = prettyui.SimpleView.new(parent, {
        categoryID = "auto", width = parent.width, height = parent.height,
    })
    settingsView:AddTitle("Fling Faster")
    local widest = 0
    for _, option in ipairs(OPTIONS) do
        widest = math.max(widest, CHECKBOX_FONT:GetStringWidth(option.text, false))
    end
    for _, option in ipairs(OPTIONS) do
        local checkbox = settingsView:AddCheckboxButton({
            { text = option.text, value = option.key, selected = values[option.key] },
        }, {
            onChange = function(_, _, key, selected)
                set(key, selected)
                Settings.onChange(key)
            end,
        })
        checkbox:SetOptionTooltip(option.key, {
            text = option.tooltip, placement = "right", placementFallback = false,
            x = checkbox.root.x + CHECKBOX_LABEL_X + widest + TOOLTIP_GAP,
        })
    end
end

Event.SettingsLayerReady.Subscribe("fishflingers_settings", function(event)
    ErrorReport.run("building the settings page", buildPage, event.component)
end)

function Settings.shutdown()
    Event.SettingsLayerReady.Unsubscribe("fishflingers_settings")
    closePage()
end

return Settings
