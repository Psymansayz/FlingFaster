-- The settings and the table's position, saved in PersistentDB, and the plugin's settings page that changes the
-- settings.

local ErrorReport = require("src/error_report")

local Settings = {}

local OPTIONS = {
    { key = "quickCast", default = true, text = "Quick-cast indicator",
        tooltip = "Displays a shrinking green box on the Cast button the tick a player can click it to animation "
            .. "cancel." },
    { key = "bigFishGuard", default = true, text = "Big fish guard",
        tooltip = "Cover the Cast button while a big fish is hooked, so it isn't lost by accidentally casting again." },
    { key = "hideTable", default = false, text = "Hide the table",
        tooltip = "Hides the table of each fish's habitat, weight and tackle; the highlights still guide you." },
    { key = "navigation", default = true, text = "Navigation",
        tooltip = "Draw the way to the habitat to fish next. When off, the habitat is only named, and the tackle is "
            .. "for the habitat you are at." },
    -- A sub-option is indented under the option it needs, and is off and greyed out while that one is off.
    { key = "fishHeaviestToDepletion", default = false, text = "Fish heaviest to depletion", needs = "navigation",
        tooltip = "Stay at the heaviest fish's habitat until it depletes a level before moving to other habitats." },
    { key = "stopNavigationWhenFound", default = false, text = "Stop when all tackles are found",
        needs = "navigation",
        tooltip = "Stops navigation once all tackles are found. Highlights still indicate the best tackle for your "
            .. "current habitat." },
}

local PANEL_X_KEY, PANEL_Y_KEY = "panelX", "panelY"
local CHECKBOX_LABEL_X = 22
local CHECKBOX_FONT = config.Font.MUSEO_SANS_15PT_REGULAR
local TOOLTIP_GAP = 8 -- between the end of the longest label and the tooltips
local SUB_OPTION_INDENT = 16
local DEFAULT_PANEL_X, DEFAULT_PANEL_Y = 40, 120

local values = {}
local settingsView = nil
local checkboxes = {} -- by key, while the page is built
Settings.onChange = nil -- called with the key after the player changes a setting

for _, option in ipairs(OPTIONS) do
    local saved = PersistentDB:GetInt(option.key)
    if saved == nil then values[option.key] = option.default else values[option.key] = saved == 1 end
    if option.needs ~= nil and not values[option.needs] then values[option.key] = false end
end
local panelX = PersistentDB:GetInt(PANEL_X_KEY) or DEFAULT_PANEL_X
local panelY = PersistentDB:GetInt(PANEL_Y_KEY) or DEFAULT_PANEL_Y

function Settings.get(key)
    return values[key]
end

-- Where the table's top-left corner is on the screen.
function Settings.panelPosition()
    return panelX, panelY
end

function Settings.setPanelPosition(x, y)
    panelX, panelY = math.floor(x), math.floor(y)
end

local function closePage()
    if settingsView ~= nil then
        pcall(function() settingsView:Destroy() end)
        settingsView, checkboxes = nil, {}
    end
end

-- Turning an option off turns its sub-options off too, without calling Settings.onChange, and greys them out.
local function followNeeds(key, selected)
    for _, option in ipairs(OPTIONS) do
        if option.needs == key then
            if not selected then
                values[option.key] = false
                checkboxes[option.key]:SetSelected(option.key, false, false)
            end
            checkboxes[option.key]:SetDisabled(not selected)
        end
    end
end

local function buildPage(parent)
    settingsView = prettyui.SimpleView.new(parent, {
        categoryID = "auto", width = parent.width, height = parent.height,
    })
    settingsView:AddTitle("Fling Faster")
    local widest = 0
    for _, option in ipairs(OPTIONS) do
        local indent = option.needs ~= nil and SUB_OPTION_INDENT or 0
        widest = math.max(widest, indent + CHECKBOX_FONT:GetStringWidth(option.text, false))
    end
    for _, option in ipairs(OPTIONS) do
        local needed = checkboxes[option.needs]
        local checkbox = settingsView:AddCheckboxButton({
            { text = option.text, value = option.key, selected = values[option.key] },
        }, {
            x = needed ~= nil and needed.root.x + SUB_OPTION_INDENT or nil,
            disabled = option.needs ~= nil and not values[option.needs],
            onChange = function(_, _, key, selected)
                values[key] = selected
                followNeeds(key, selected)
                Settings.onChange(key)
            end,
        })
        checkboxes[option.key] = checkbox
        local rowX = (needed or checkbox).root.x
        checkbox:SetOptionTooltip(option.key, {
            text = option.tooltip, placement = "right", placementFallback = false,
            x = rowX + CHECKBOX_LABEL_X + widest + TOOLTIP_GAP,
        })
    end
end

Event.SettingsLayerReady.Subscribe("fishflingers_settings", function(event)
    closePage()
    ErrorReport.run("building the settings page", buildPage, event.component)
end)

function Settings.shutdown()
    Event.SettingsLayerReady.Unsubscribe("fishflingers_settings")
    closePage()
    for _, option in ipairs(OPTIONS) do PersistentDB:SetInt(option.key, values[option.key] and 1 or 0) end
    PersistentDB:SetInt(PANEL_X_KEY, panelX)
    PersistentDB:SetInt(PANEL_Y_KEY, panelY)
end

return Settings
