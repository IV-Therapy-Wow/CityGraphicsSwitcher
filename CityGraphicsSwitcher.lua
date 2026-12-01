  --[[
============================================================
                 City Graphics Switcher
============================================================

Author: IV Therapy
Guild: Waffle House
Server: WoW Forever PVP
Version: 1.1.2

Automatically switches between independent saved In-City and
Outside-City graphics settings for each user profile.
The minimap button follows ROUND, SQUARE and mixed minimap shapes
reported through the GetMinimapShape compatibility API.
The configuration panel includes a hidden-by-default, scrollable
black-background/white-text console log.

WoW Forever client: Interface 16001 (1.60.1)

Notes about CVar ranges:
The WoW CVar API exposes the current value and default value,
but does not expose generic per-CVar slider minimum/maximum
metadata. The ranges below are a client-specific catalogue.
Every value written by this addon is read back from the client;
clamped or rejected writes are reported rather than assumed
successful.
============================================================
]]

local ADDON_NAME = "CityGraphicsSwitcher"
local VERSION = "1.1.2"
local CHECK_INTERVAL = 1

local addon = CreateFrame("Frame")

local currentMode = nil
local raidPaused = false
local monitorStarted = false
local ticker = nil

local settings = {}
local settingsByCVar = {}
local drafts = { city = {}, outside = {} }
local activeTab = "city"
local draft = drafts.city

local panel = nil
local dropdown = nil
local selectedProfile = nil

-- In-app console log. Messages are buffered before the panel is created,
-- and all addon status output is displayed here instead of chat.
local consoleLogMessages = {}
local MAX_CONSOLE_LOG_MESSAGES = 250
local consoleLogFrame = nil
local consoleLogScroll = nil
local consoleLogContent = nil
local consoleLogText = nil
local consoleLogToggleButton = nil
local settingsScrollFrame = nil
local consoleLogVisible = false
local UpdateConsoleLog = nil

local minimapButton = nil
local minimapSizeHooked = false
local MINIMAP_BUTTON_ICON = "Interface\\AddOns\\CityGraphicsSwitcher\\Textures\\CityGraphicsSwitcher_CityIcon"
local PANEL_BACKGROUND_TEXTURE = "Interface\\AddOns\\CityGraphicsSwitcher\\Textures\\CityGraphicsSwitcher_Background"
local MINIMAP_DBICON_NAME = "CityGraphicsSwitcher"
local LibStub = _G and _G.LibStub
local LibDataBroker = LibStub and LibStub("LibDataBroker-1.1", true)
local LibDBIcon = LibStub and LibStub("LibDBIcon-1.0", true)

--============================================================
-- MAJOR CITY LIST
--============================================================

local majorCities = {
    ["Stormwind City"] = true,
    ["Orgrimmar"] = true,
    ["Ironforge"] = true,
    ["Darnassus"] = true,
    ["Undercity"] = true,
    ["Thunder Bluff"] = true,
    ["Silvermoon City"] = true,
    ["The Exodar"] = true,
    ["Shattrath City"] = true,
    ["Dalaran"] = true,
    ["Valdrakken"] = true,
    ["Dornogal"] = true,
}

--============================================================
-- GRAPHICS SETTING CATALOG
--============================================================

-- These ranges are based on the WoW Forever 1.60.1 graphics
-- settings. RenderScale is capability-sensitive: 33%-200% is
-- the broad client range, but the renderer/graphics API can
-- impose a lower maximum on a particular machine.
--
-- Particle Density normally has levels 0-4. Some client/GPU
-- configurations expose an additional level 5; DiscoverSettings
-- expands the slider if the live client value is already 5.

local settingCatalog = {
    {
        name = "View Distance",
        cvar = "graphicsViewDistance",
        type = "integer",
        min = 0, max = 9, step = 1,
        tooltip = "Controls how far terrain and objects are visible.",
    },
    {
        name = "Environment Detail",
        cvar = "graphicsEnvironmentDetail",
        type = "integer",
        min = 0, max = 9, step = 1,
        tooltip = "Controls the distance at which environmental objects are visible.",
    },
    {
        name = "Ground Clutter",
        cvar = "graphicsGroundClutter",
        type = "integer",
        min = 0, max = 9, step = 1,
        tooltip = "Controls the density and distance of grass and ground decoration.",
    },
    {
        name = "Shadow Quality",
        cvar = "graphicsShadowQuality",
        type = "integer",
        min = 0, max = 5, step = 1,
        tooltip = "Controls the method and quality of shadow rendering.",
    },
    {
        name = "Water Detail",
        cvar = "graphicsLiquidDetail",
        type = "integer",
        min = 0, max = 3, step = 1,
        tooltip = "Controls water rendering detail.",
    },
    {
        name = "Ambient Occlusion (SSAO)",
        cvar = "graphicsSSAO",
        type = "integer",
        min = 0, max = 4, step = 1,
        tooltip = "Controls screen-space ambient occlusion and related contact shading.",
    },
    {
        name = "Particle Density",
        cvar = "graphicsParticleDensity",
        type = "integer",
        min = 0, max = 4, step = 1,
        tooltip = "Controls the density of particles from spells, fire and other effects.",
    },
    {
        name = "Projected Textures",
        cvar = "graphicsProjectedTextures",
        type = "integer",
        min = 0, max = 1, step = 1,
        tooltip = "Controls projected textures, including many ground spell effects.",
    },
    {
        name = "Spell Density",
        cvar = "graphicsSpellDensity",
        type = "integer",
        min = 0, max = 2, step = 1,
        tooltip = "Controls how many other players' spell effects are displayed. Your own spells remain visible.",
    },
    {
        name = "Texture Resolution",
        cvar = "graphicsTextureResolution",
        type = "integer",
        min = 0, max = 2, step = 1,
        tooltip = "Controls world texture resolution and graphics memory use.",
    },
    {
        name = "Depth Effects",
        cvar = "graphicsDepthEffects",
        type = "integer",
        min = 0, max = 3, step = 1,
        tooltip = "Controls depth-based particle effects.",
    },
    {
        name = "Compute Effects",
        cvar = "graphicsComputeEffects",
        type = "integer",
        min = 0, max = 4, step = 1,
        tooltip = "Controls compute-based effects, including volumetric fog and some particles.",
    },
    {
        name = "Sun Shafts",
        cvar = "sunShafts",
        type = "integer",
        min = 0, max = 2, step = 1,
        tooltip = "Sunshafts",
        note = "A full game client restart is required for changes to take effect.",
    },
    {
        name = "Fullscreen Glow",
        cvar = "ffxGlow",
        type = "integer",
        min = 0, max = 1, step = 1,
        tooltip = "Fullscreen Glow",
    },
    {
        name = "Footprint Particles",
        cvar = "showfootprintparticles",
        type = "integer",
        min = 0, max = 1, step = 1,
        tooltip = "toggles rendering of footprint particles",
    },
    {
        name = "Volume Fog",
        cvar = "volumeFog",
        type = "integer",
        min = 0, max = 1, step = 1,
        tooltip = "Volume Fog",
    },
    {
        name = "Volume Fog Level",
        cvar = "volumeFogLevel",
        type = "integer",
        min = 0, max = 3, step = 1,
        tooltip = "Volume Fog Level (0-3)",
    },
    {
        name = "Sky Cloud Detail",
        cvar = "SkyCloudLOD",
        type = "integer",
        min = 0, max = 3, step = 1,
        tooltip = "Texture resolution for clouds",
    },
    {
        name = "Weather Intensity",
        cvar = "weatherDensity",
        type = "integer",
        min = 0, max = 3, step = 1,
        -- Blizzard's CVar metadata does not provide a tooltip for this CVar.
        -- Leave it blank rather than inventing Blizzard wording.
    },
    {
        name = "Render Scale",
        cvar = "RenderScale",
        type = "decimal",
        min = 0.33, max = 2.00, step = 0.01,
        decimals = 2,
        percent = true,
        tooltip = "Controls internal render resolution. Values above 100% use supersampling and can be very demanding. The client may limit the maximum based on graphics hardware/API.",
    },
}

--============================================================
-- GENERAL UTILITIES
--============================================================

local function WrapConsoleMessage(message)
    local output = {}
    local maxCharacters = 76
    local source = tostring(message or "")

    -- FontString:GetStringHeight() measures explicit line breaks, not automatic
    -- wrapping. Break long diagnostic lines ourselves so the scroll child height
    -- is accurate and long CVar messages cannot be clipped.
    for sourceLine in (source .. "\n"):gmatch("(.-)\n") do
        local line = sourceLine
        while #line > maxCharacters do
            local splitAt = line:sub(1, maxCharacters):match(".*()%s+")
            if not splitAt or splitAt < 2 then
                splitAt = maxCharacters
            end
            table.insert(output, line:sub(1, splitAt - 1))
            line = line:sub(splitAt + 1)
        end
        table.insert(output, line)
    end

    return table.concat(output, "\n")
end

local function Print(message)
    local line = WrapConsoleMessage(message)
    table.insert(consoleLogMessages, line)

    -- Keep the UI responsive and the SavedVariables database unaffected.
    local removedOldest = false
    while #consoleLogMessages > MAX_CONSOLE_LOG_MESSAGES do
        table.remove(consoleLogMessages, 1)
        removedOldest = true
    end

    if UpdateConsoleLog then
        UpdateConsoleLog(removedOldest and nil or line)
    end
end

local function Round(value, decimals)
    local multiplier = 10 ^ (decimals or 0)
    return math.floor((value * multiplier) + 0.5) / multiplier
end

local function IsFiniteNumber(value)
    return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function GetCVarValue(cvar)
    if not cvar then
        return nil
    end

    local getter = nil
    if C_CVar and type(C_CVar.GetCVar) == "function" then
        getter = C_CVar.GetCVar
    elseif type(GetCVar) == "function" then
        getter = GetCVar
    end

    if not getter then
        return nil
    end

    local success, value = pcall(getter, cvar)
    if not success or value == nil then
        return nil
    end

    local numeric = tonumber(value)
    if not IsFiniteNumber(numeric) then
        return nil
    end

    return numeric
end

-- GetCVarInfo supplies the live value and the configured default,
-- plus lock/security metadata. It does NOT supply slider min/max.
local function GetCVarDetails(cvar)
    local details = {
        current = GetCVarValue(cvar),
        default = nil,
        storedAccount = nil,
        storedCharacter = nil,
        locked = nil,
        secure = nil,
        readOnly = nil,
    }

    if C_CVar and type(C_CVar.GetCVarInfo) == "function" then
        local success, value, defaultValue, storedAccount,
            storedCharacter, locked, secure, readOnly = pcall(
                C_CVar.GetCVarInfo,
                cvar
            )

        if success then
            local current = tonumber(value)
            local default = tonumber(defaultValue)

            if IsFiniteNumber(current) then
                details.current = current
            end
            if IsFiniteNumber(default) then
                details.default = default
            end

            details.storedAccount = storedAccount
            details.storedCharacter = storedCharacter
            details.locked = locked
            details.secure = secure
            details.readOnly = readOnly
        end
    end

    return details
end

local function ValuesEqual(a, b, tolerance)
    if a == nil or b == nil then
        return false
    end

    tolerance = tolerance or 0.0005
    return math.abs(a - b) <= tolerance
end

local function RoundToSettingStep(setting, value)
    local range = setting.range
    if not range then
        return value
    end

    local step = range.step or 1
    local minimum = setting.minimum or range.min

    if not IsFiniteNumber(step) or step <= 0 then
        return value
    end

    local snapped = minimum + math.floor(((value - minimum) / step) + 0.5) * step
    snapped = Round(snapped, setting.decimals or 0)

    if setting.minimum and snapped < setting.minimum then
        snapped = setting.minimum
    end
    if setting.maximum and snapped > setting.maximum then
        snapped = setting.maximum
    end

    return snapped
end

local function FormatSettingValue(setting, value)
    if value == nil then
        return "N/A"
    end

    if setting.percent then
        return tostring(Round(value * 100, 0)) .. "%"
    end

    return tostring(Round(value, setting.decimals or 0))
end

local function SetCVarValue(cvar, value, setting)
    if not cvar or value == nil then
        return false, nil, "Missing CVar or value"
    end

    local before = GetCVarValue(cvar)
    if before == nil then
        return false, nil, "CVar is not available in this client"
    end

    if ValuesEqual(before, value, setting and setting.type == "decimal" and 0.0005 or 0.0001) then
        return true, before, nil
    end

    local setter = nil
    if C_CVar and type(C_CVar.SetCVar) == "function" then
        setter = C_CVar.SetCVar
    elseif type(SetCVar) == "function" then
        setter = SetCVar
    end

    if not setter then
        return false, before, "No supported SetCVar API is available"
    end

    local success, result = pcall(setter, cvar, tostring(value))
    if not success then
        return false, before, tostring(result)
    end
    if result == false then
        return false, before, "The client rejected the requested value"
    end

    local actual = GetCVarValue(cvar)
    if actual == nil then
        return false, nil, "The CVar could not be read back after setting it"
    end

    local tolerance = (setting and setting.type == "decimal") and 0.005 or 0.001
    if not ValuesEqual(actual, value, tolerance) then
        return false, actual, "The client clamped or changed the requested value"
    end

    return true, actual, nil
end

local function GetActiveProfile()
    local db = CityGraphicsSwitcherDB
    if type(db) ~= "table" or type(db.profiles) ~= "table" or not db.activeProfile then
        return nil
    end
    return db.profiles[db.activeProfile]
end

local function IsPlayerInRaid()
    if type(IsInRaid) == "function" then
        local ok, result = pcall(IsInRaid)
        return ok and result == true
    end
    return false
end

local function IsPlayerInCombat()
    if type(UnitAffectingCombat) == "function" then
        local ok, result = pcall(UnitAffectingCombat, "player")
        if ok and result then
            return true
        end
    end

    if type(InCombatLockdown) == "function" then
        local ok, result = pcall(InCombatLockdown)
        return ok and result == true
    end

    return false
end

--============================================================
-- SETTING DISCOVERY AND RANGE SETUP
--============================================================

local function GetSettingRange(cvar)
    local definition = nil
    for _, item in ipairs(settingCatalog) do
        if item.cvar == cvar then
            definition = item
            break
        end
    end

    if not definition then
        return nil
    end

    return {
        min = definition.min,
        max = definition.max,
        step = definition.step,
    }
end

local function ExpandRangeToInclude(setting, value)
    if not setting or not setting.range or not IsFiniteNumber(value) then
        return
    end

    local changed = false

    if value < setting.minimum then
        setting.minimum = value
        changed = true
    end
    if value > setting.maximum then
        setting.maximum = value
        changed = true
    end

    if changed then
        Print(setting.name .. " value " .. FormatSettingValue(setting, value) ..
            " is outside the documented slider range; the slider was expanded to preserve the value. Verify with /cgs ranges.")

        if setting.slider then
            setting.slider:SetMinMaxValues(setting.minimum, setting.maximum)
        end
    end
end

local function DiscoverSettings()
    settings = {}
    settingsByCVar = {}

    -- Most configurations expose Particle Density values 0-4.
    -- Some Forever hardware variants expose level 5 when the
    -- Secondary Lighting mode is unavailable. Preserve a live 5
    -- even if the capability indicator is absent or has changed.
    local particleCurrent = GetCVarValue("graphicsParticleDensity")
    local secondaryLightingMode = GetCVarValue("graphicsLightMode")
    local particleMaximum = (secondaryLightingMode == nil) and 5 or 4
    if particleCurrent and particleCurrent > particleMaximum then
        particleMaximum = particleCurrent
    end

    for _, definition in ipairs(settingCatalog) do
        local details = GetCVarDetails(definition.cvar)

        if details.current ~= nil then
            local range = GetSettingRange(definition.cvar)
            if range then
                range.max = definition.cvar == "graphicsParticleDensity" and particleMaximum or range.max
            end

            local setting = {
                name = definition.name,
                cvar = definition.cvar,
                type = definition.type,
                tooltip = definition.tooltip,
                note = definition.note,
                currentValue = details.current,
                defaultValue = details.default,
                cvarInfo = details,
                range = range,
                minimum = range and range.min or nil,
                maximum = range and range.max or nil,
                decimals = definition.decimals or (definition.type == "decimal" and 2 or 0),
                percent = definition.percent == true,
                slider = nil,
                valueText = nil,
                loading = false,
            }

            ExpandRangeToInclude(setting, details.current)

            table.insert(settings, setting)
            settingsByCVar[setting.cvar] = setting
        else
            -- Unsupported CVars are skipped rather than creating
            -- controls that would appear to work but cannot be read.
            Print("Skipping unsupported setting: " .. definition.name .. " (" .. definition.cvar .. ")")
        end
    end

    Print("Detected " .. #settings .. " supported graphics CVars.")
end

local function RefreshLiveSettingValues()
    for _, setting in ipairs(settings) do
        local details = GetCVarDetails(setting.cvar)
        setting.currentValue = details.current
        setting.defaultValue = details.default
        setting.cvarInfo = details
        if details.current ~= nil then
            ExpandRangeToInclude(setting, details.current)
        end
    end
end

local function RefreshLiveValues()
    RefreshLiveSettingValues()
    Print("Refreshed live client CVar values. Unsaved editor drafts were left unchanged.")
end

--============================================================
-- DATABASE INITIALIZATION
--============================================================

local function InitializeDatabase()
    if type(CityGraphicsSwitcherDB) ~= "table" then
        CityGraphicsSwitcherDB = {}
    end

    local db = CityGraphicsSwitcherDB
    db.version = VERSION
    db.schemaVersion = 2

    if type(db.profiles) ~= "table" then
        db.profiles = {}
    end
    if type(db.originalSettings) ~= "table" then
        db.originalSettings = {}
    end

    -- Minimap button options are stored alongside the addon profiles.
    if type(db.minimapButton) ~= "table" then
        db.minimapButton = {}
    end
    db.minimapButton.angle = tonumber(db.minimapButton.angle) or 225
    if not IsFiniteNumber(db.minimapButton.angle) then
        db.minimapButton.angle = 225
    end
    db.minimapButton.minimapPos = tonumber(db.minimapButton.minimapPos) or db.minimapButton.angle
    if not IsFiniteNumber(db.minimapButton.minimapPos) then
        db.minimapButton.minimapPos = 225
    end
    db.minimapButton.minimapPos = db.minimapButton.minimapPos % 360
    db.minimapButton.angle = db.minimapButton.minimapPos
    if db.minimapButton.hidden == nil then
        db.minimapButton.hidden = false
    else
        db.minimapButton.hidden = db.minimapButton.hidden == true
    end
    -- LibDBIcon and Leatrix Plus use these standard database keys.
    db.minimapButton.hide = db.minimapButton.hidden

    if not next(db.profiles) then
        db.profiles.Default = {}
    end

    -- Keep the existing shared baseline as the seed for new/migrated Outside-City tabs.
    -- It is NOT continuously synchronized with Blizzard's Graphics panel.
    for _, setting in ipairs(settings) do
        local cvar = setting.cvar
        local liveValue = GetCVarValue(cvar)
        if liveValue ~= nil and db.originalSettings[cvar] == nil then
            db.originalSettings[cvar] = liveValue
        end
    end

    -- Migrate the old flat profile format:
    --   profile[cvar] -> profile.city[cvar]
    --   db.originalSettings[cvar] -> profile.outside[cvar]
    -- Once migrated, each profile permanently owns two independent settings tables.
    for profileName, profile in pairs(db.profiles) do
        if type(profile) ~= "table" then
            db.profiles[profileName] = {}
            profile = db.profiles[profileName]
        end

        if type(profile.city) ~= "table" then
            profile.city = {}
        end
        if type(profile.outside) ~= "table" then
            profile.outside = {}
        end

        for _, setting in ipairs(settings) do
            local cvar = setting.cvar
            local legacyCityValue = profile[cvar]

            if profile.city[cvar] == nil then
                local cityValue = legacyCityValue
                if cityValue == nil then
                    cityValue = db.originalSettings[cvar] or setting.currentValue
                end
                profile.city[cvar] = tonumber(cityValue) or cityValue
            else
                profile.city[cvar] = tonumber(profile.city[cvar]) or profile.city[cvar]
            end

            if profile.outside[cvar] == nil then
                local outsideValue = db.originalSettings[cvar] or setting.currentValue
                profile.outside[cvar] = tonumber(outsideValue) or outsideValue
            else
                profile.outside[cvar] = tonumber(profile.outside[cvar]) or profile.outside[cvar]
            end

            -- Remove migrated flat keys so there is only one canonical location.
            profile[cvar] = nil
        end

        profile.schemaVersion = 2
    end

    if not db.activeProfile or type(db.profiles[db.activeProfile]) ~= "table" then
        local names = {}
        for name in pairs(db.profiles) do
            table.insert(names, name)
        end
        table.sort(names)
        db.activeProfile = names[1] or "Default"
        if not db.profiles[db.activeProfile] then
            db.profiles[db.activeProfile] = { city = {}, outside = {}, schemaVersion = 2 }
        end
    end

    Print("Database initialized (" .. tostring(db.activeProfile) .. "); profile schema 2 (City + Outside).")
end

--============================================================
-- PROFILE APPLICATION AND RESTORATION
--============================================================

local function ApplyProfile(profile, profileDescription)
    if type(profile) ~= "table" then
        return false, 0, 0
    end

    local successCount = 0
    local failureCount = 0
    local failureMessages = {}

    for _, setting in ipairs(settings) do
        local desired = tonumber(profile[setting.cvar])

        if desired ~= nil and IsFiniteNumber(desired) then
            local details = GetCVarDetails(setting.cvar)

            if details.current == nil then
                failureCount = failureCount + 1
                table.insert(failureMessages, setting.name .. ": CVar unavailable")
            elseif details.readOnly == true then
                failureCount = failureCount + 1
                table.insert(failureMessages, setting.name .. ": read-only")
            elseif details.locked == true then
                failureCount = failureCount + 1
                table.insert(failureMessages, setting.name .. ": locked by client")
            elseif details.secure == true and IsPlayerInCombat() then
                failureCount = failureCount + 1
                table.insert(failureMessages, setting.name .. ": secure CVar blocked during combat")
            else
                local current = details.current
                local tolerance = setting.type == "decimal" and 0.0005 or 0.0001

                if ValuesEqual(current, desired, tolerance) then
                    successCount = successCount + 1
                else
                    local ok, actual, err = SetCVarValue(setting.cvar, desired, setting)

                    if ok then
                        successCount = successCount + 1
                        profile[setting.cvar] = actual
                    else
                        failureCount = failureCount + 1

                        if actual ~= nil and not ValuesEqual(actual, desired, tolerance) then
                            -- Keep saved profiles aligned with the value the
                            -- client actually accepted/clamped to, avoiding
                            -- repeated attempts to set an impossible value.
                            profile[setting.cvar] = actual

                            -- RenderScale's upper limit can depend on the
                            -- active renderer and GPU. When the client accepts
                            -- the request but reads back a lower value, use
                            -- that observed ceiling for the rest of this session.
                            if setting.cvar == "RenderScale"
                                and actual < desired
                                and actual >= setting.minimum then
                                setting.maximum = actual
                                if setting.slider then
                                    setting.loading = true
                                    setting.slider:SetMinMaxValues(setting.minimum, setting.maximum)
                                    local activeProfile = GetActiveProfile()
                                    local isVisibleDraft = activeProfile
                                        and activeProfile[activeTab] == profile
                                        and drafts[activeTab] == draft
                                    if isVisibleDraft and draft[setting.cvar] and draft[setting.cvar] > setting.maximum then
                                        draft[setting.cvar] = actual
                                        setting.slider:SetValue(actual)
                                        if setting.valueText then
                                            setting.valueText:SetText(FormatSettingValue(setting, actual))
                                        end
                                    end
                                    setting.loading = false
                                end
                                Print("Render Scale maximum detected from client read-back: " .. FormatSettingValue(setting, actual))
                            end

                            table.insert(failureMessages,
                                setting.name .. ": client kept " .. FormatSettingValue(setting, actual) ..
                                " instead (requested " .. FormatSettingValue(setting, desired) .. ")")
                        else
                            table.insert(failureMessages, setting.name .. ": " .. tostring(err or "change failed"))
                        end
                    end
                end
            end
        end
    end

    if failureCount > 0 then
        Print("" .. tostring(failureCount) .. " setting(s) could not be applied for " .. tostring(profileDescription or "profile") .. ":")
        for _, message in ipairs(failureMessages) do
            Print("  " .. message)
        end
    end

    return failureCount == 0, successCount, failureCount
end

local function ApplyCityGraphics()
    if currentMode == "CITY" then
        return
    end

    local profile = GetActiveProfile()
    local citySettings = profile and profile.city
    if type(citySettings) ~= "table" then
        Print("No in-city settings found for the active profile.")
        return
    end

    local _, _, failures = ApplyProfile(citySettings, tostring(CityGraphicsSwitcherDB.activeProfile) .. " (In-City)")
    currentMode = "CITY"

    if failures == 0 then
        Print("In-city graphics applied: " .. tostring(CityGraphicsSwitcherDB.activeProfile))
    else
        Print("In-city graphics applied with " .. tostring(failures) .. " warning(s).")
    end
end

local function RestoreNormalGraphics()
    if currentMode == "NORMAL" then
        return
    end

    local profile = GetActiveProfile()
    local outsideSettings = profile and profile.outside
    if type(outsideSettings) ~= "table" then
        outsideSettings = CityGraphicsSwitcherDB and CityGraphicsSwitcherDB.originalSettings
    end
    if type(outsideSettings) ~= "table" then
        Print("Outside-city graphics settings are unavailable.")
        return
    end

    local _, _, failures = ApplyProfile(outsideSettings, tostring(CityGraphicsSwitcherDB.activeProfile) .. " (Outside-City)")
    currentMode = "NORMAL"

    if failures == 0 then
        Print("Outside-city graphics applied: " .. tostring(CityGraphicsSwitcherDB.activeProfile))
    else
        Print("Outside-city graphics applied with " .. tostring(failures) .. " warning(s).")
    end
end

--============================================================
-- CITY AND RAID DETECTION
--============================================================

local function IsInMajorCity()
    local zone = nil

    if type(GetRealZoneText) == "function" then
        local ok, value = pcall(GetRealZoneText)
        if ok then
            zone = value
        end
    end

    if not zone or zone == "" then
        if type(GetZoneText) == "function" then
            local ok, value = pcall(GetZoneText)
            if ok then
                zone = value
            end
        end
    end

    if not zone or zone == "" then
        return false
    end

    return majorCities[zone] == true
end

local function CheckLocation()
    if not CityGraphicsSwitcherDB then
        return
    end

    -- Preserve the existing behavior: do not switch settings in raids.
    if IsPlayerInRaid() then
        if not raidPaused then
            raidPaused = true
            Print("Raid detected. Automatic switching suspended.")
        end
        return
    end

    if raidPaused then
        raidPaused = false
        currentMode = nil
        Print("Raid ended. Checking current location.")
    end

    if IsInMajorCity() then
        if currentMode ~= "CITY" then
            ApplyCityGraphics()
        end
    else
        if currentMode ~= "NORMAL" then
            RestoreNormalGraphics()
        end
    end
end

--============================================================
-- AUTOMATIC LOCATION MONITOR
--============================================================

local function StartLocationMonitor()
    if monitorStarted then
        return
    end

    if not C_Timer or type(C_Timer.NewTicker) ~= "function" then
        Print("ERROR: Automatic timer API unavailable.")
        return
    end

    monitorStarted = true
    ticker = C_Timer.NewTicker(CHECK_INTERVAL, function()
        CheckLocation()
    end)

    Print("Automatic location monitoring started.")
end

local function InitialGraphicsCheck()
    currentMode = nil
    CheckLocation()
end

--============================================================
-- EDITOR HELPERS
--============================================================

local function ShowSettingTooltip(owner, setting)
    if not GameTooltip then
        return
    end

    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(setting.name, 1, 1, 1)
    if setting.tooltip and setting.tooltip ~= "" then
        GameTooltip:AddLine(setting.tooltip, 0.85, 0.85, 0.85, true)
    end
    if setting.note and setting.note ~= "" then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Note: " .. setting.note, 1, 0.82, 0.35, true)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("CVar", setting.cvar, 0.7, 0.7, 0.7, 1, 1, 1)

    if setting.minimum ~= nil and setting.maximum ~= nil then
        GameTooltip:AddDoubleLine(
            "Slider range",
            tostring(setting.minimum) .. " - " .. tostring(setting.maximum),
            0.7, 0.7, 0.7, 1, 1, 1
        )
    end

    local liveValue = GetCVarValue(setting.cvar)
    if liveValue ~= nil then
        GameTooltip:AddDoubleLine("Live client value", FormatSettingValue(setting, liveValue), 0.7, 0.7, 0.7, 1, 1, 1)
    end

    local profile = GetActiveProfile()
    local tabValues = profile and profile[activeTab]
    local savedValue = tabValues and tonumber(tabValues[setting.cvar])
    if savedValue ~= nil then
        GameTooltip:AddDoubleLine("Saved " .. (activeTab == "city" and "In-City" or "Outside-City"),
            FormatSettingValue(setting, savedValue), 0.7, 0.7, 0.7, 1, 1, 1)
    end

    if setting.defaultValue ~= nil then
        GameTooltip:AddDoubleLine("Client default", FormatSettingValue(setting, setting.defaultValue), 0.7, 0.7, 0.7, 1, 1, 1)
    end

    GameTooltip:Show()
end

local function HideSettingTooltip()
    if GameTooltip then
        GameTooltip:Hide()
    end
end

local function UpdateStepButtonStates(setting, value)
    if not setting then
        return
    end

    value = tonumber(value)
    local minimum = tonumber(setting.minimum)
    local maximum = tonumber(setting.maximum)
    local epsilon = (setting.decimals and setting.decimals > 0) and 0.000001 or 0.0001

    if setting.minusButton then
        if value ~= nil and minimum ~= nil and value <= minimum + epsilon then
            setting.minusButton:Disable()
        else
            setting.minusButton:Enable()
        end
    end

    if setting.plusButton then
        if value ~= nil and maximum ~= nil and value >= maximum - epsilon then
            setting.plusButton:Disable()
        else
            setting.plusButton:Enable()
        end
    end
end

local function SetEditorDraftSettingValue(setting, value)
    if not setting or not IsFiniteNumber(value) then
        return
    end

    value = RoundToSettingStep(setting, value)
    if not IsFiniteNumber(value) then
        return
    end

    ExpandRangeToInclude(setting, value)
    draft[setting.cvar] = value

    setting.loading = true
    if setting.slider then
        setting.slider:SetMinMaxValues(setting.minimum, setting.maximum)
        setting.slider:SetValue(value)
    end
    setting.loading = false

    if setting.valueText then
        setting.valueText:SetText(FormatSettingValue(setting, value))
    end
    UpdateStepButtonStates(setting, value)
end

local function AdjustEditorSettingByStep(setting, direction)
    if not setting or (direction ~= -1 and direction ~= 1) then
        return
    end

    local current = tonumber(draft[setting.cvar])
    if current == nil and setting.slider and type(setting.slider.GetValue) == "function" then
        current = tonumber(setting.slider:GetValue())
    end
    if current == nil then
        current = tonumber(setting.currentValue)
    end
    if current == nil then
        return
    end

    local step = setting.range and tonumber(setting.range.step) or 1
    if not IsFiniteNumber(step) or step <= 0 then
        return
    end

    SetEditorDraftSettingValue(setting, current + (direction * step))
end

local function SetEditorSliderValue(setting, value)
    if not setting or not setting.slider or value == nil then
        return
    end

    ExpandRangeToInclude(setting, value)

    setting.loading = true
    setting.slider:SetMinMaxValues(setting.minimum, setting.maximum)
    setting.slider:SetValue(value)
    setting.loading = false

    if setting.valueText then
        setting.valueText:SetText(FormatSettingValue(setting, value))
    end
    UpdateStepButtonStates(setting, value)
end

local function RefreshEditorSliderValues()
    draft = drafts[activeTab] or {}
    drafts[activeTab] = draft

    for _, setting in ipairs(settings) do
        local value = tonumber(draft[setting.cvar])
        if value ~= nil then
            SetEditorSliderValue(setting, value)
        elseif setting.valueText then
            setting.valueText:SetText("N/A")
        end
    end
end

local function LoadEditorValues()
    local profile = GetActiveProfile()
    if not profile then
        return
    end

    for _, tabName in ipairs({ "city", "outside" }) do
        local values = profile[tabName]
        if type(values) ~= "table" then
            values = {}
            profile[tabName] = values
        end

        drafts[tabName] = {}
        for _, setting in ipairs(settings) do
            local value = tonumber(values[setting.cvar])
            if value == nil then
                local fallback
                if tabName == "outside" then
                    fallback = CityGraphicsSwitcherDB.originalSettings[setting.cvar]
                else
                    fallback = profile.city[setting.cvar]
                end
                value = tonumber(fallback) or setting.currentValue
            end

            if value ~= nil then
                drafts[tabName][setting.cvar] = value
            end
        end
    end

    draft = drafts[activeTab] or drafts.city
    RefreshEditorSliderValues()
end

local function UpdateTabButtonLabels(cityButton, outsideButton, applyButton, saveButton, useOutsideButton)
    local label = activeTab == "city" and "In-City" or "Outside-City"

    if cityButton then
        cityButton:SetText(activeTab == "city" and "|cff00ccff[ In-City Graphics ]|r" or "In-City Graphics")
    end
    if outsideButton then
        outsideButton:SetText(activeTab == "outside" and "|cff00ccff[ Outside-City Graphics ]|r" or "Outside-City Graphics")
    end
    if applyButton then
        applyButton:SetText("Apply " .. label)
    end
    if saveButton then
        saveButton:SetText("Save to Profile")
    end
    if useOutsideButton then
        -- This action copies the Outside-City values into the In-City draft.
        -- It is intentionally unavailable while viewing the Outside-City tab.
        if activeTab == "city" then
            useOutsideButton:Show()
        else
            useOutsideButton:Hide()
        end
    end
end

local function SwitchEditorTab(tabName, cityButton, outsideButton, applyButton, saveButton, useOutsideButton)
    if tabName ~= "city" and tabName ~= "outside" then
        return
    end
    if activeTab == tabName then
        return
    end

    activeTab = tabName
    draft = drafts[activeTab] or {}
    drafts[activeTab] = draft
    UpdateTabButtonLabels(cityButton, outsideButton, applyButton, saveButton, useOutsideButton)
    RefreshEditorSliderValues()
end

local function ApplyActiveTab()
    local profile = GetActiveProfile()
    if not profile then
        Print("No active profile.")
        return
    end

    -- Apply a temporary copy so Apply never writes to SavedVariables.
    local requestedValues = {}
    for _, setting in ipairs(settings) do
        local value = tonumber(draft[setting.cvar])
        if value ~= nil then
            requestedValues[setting.cvar] = value
        end
    end

    local label = activeTab == "city" and "In-City" or "Outside-City"
    local _, successCount, failureCount = ApplyProfile(
        requestedValues,
        tostring(CityGraphicsSwitcherDB.activeProfile) .. " (" .. label .. " preview)"
    )

    -- This is an explicit live override, but not a profile save. Keep the
    -- monitor aligned with the player's physical location until a zone change.
    if not IsPlayerInRaid() then
        currentMode = IsInMajorCity() and "CITY" or "NORMAL"
    end

    if failureCount == 0 then
        Print(label .. " graphics applied to the client. Changes have NOT been saved to the profile.")
    else
        Print(label .. " graphics applied with " .. tostring(failureCount) .. " warning(s). Changes have NOT been saved to the profile.")
    end
end

local function SaveActiveTabToProfile()
    local profile = GetActiveProfile()
    if not profile then
        Print("No active profile.")
        return
    end

    profile[activeTab] = profile[activeTab] or {}
    local savedCount = 0

    for _, setting in ipairs(settings) do
        local value = tonumber(draft[setting.cvar])
        if value ~= nil then
            profile[activeTab][setting.cvar] = value
            savedCount = savedCount + 1
        end
    end

    -- Saving is not an apply operation. Keep the monitor aligned with the
    -- player's current location in case the mode was previously unevaluated.
    if not IsPlayerInRaid() then
        currentMode = IsInMajorCity() and "CITY" or "NORMAL"
    end

    Print((activeTab == "city" and "In-City" or "Outside-City") ..
        " settings saved to profile '" .. tostring(CityGraphicsSwitcherDB.activeProfile) ..
        "' (" .. tostring(savedCount) .. " settings). The live graphics were NOT changed.")
end

local function UseOutsideCitySettings()
    if activeTab ~= "city" then
        Print("Use Outside-City Settings is available from the In-City tab.")
        return
    end

    local profile = GetActiveProfile()
    if not profile or type(profile.outside) ~= "table" then
        Print("No Outside-City settings are available in the active profile.")
        return
    end

    drafts.city = drafts.city or {}
    local copiedCount = 0
    for _, setting in ipairs(settings) do
        local value = tonumber(drafts.outside and drafts.outside[setting.cvar])
            or tonumber(profile.outside[setting.cvar])
        if value ~= nil then
            drafts.city[setting.cvar] = value
            copiedCount = copiedCount + 1
        end
    end

    draft = drafts.city
    RefreshEditorSliderValues()
    Print("Copied " .. tostring(copiedCount) .. " Outside-City values into the In-City sliders. Nothing has been applied or saved yet.")
end

--============================================================
-- REFRESH DEFAULTS CONFIRMATION
--============================================================

StaticPopupDialogs["CGS_REFRESH_DEFAULTS"] = {
    text = "CAPTURE CURRENT SETTINGS AS OUTSIDE-CITY GRAPHICS?\n\n" ..
        "This explicitly copies your CURRENT graphics settings into the Outside-City tab of the ACTIVE profile.\n\n" ..
        "Other profiles and the In-City tab will NOT be changed. Ordinary changes in Blizzard's Graphics menu do NOT automatically update saved Outside-City settings.\n\n" ..
        "Make sure your normal outside-city graphics are currently active.\n\nAre you sure?",
    button1 = "Capture Outside Settings",
    button2 = "Cancel",
    OnAccept = function()
        local db = CityGraphicsSwitcherDB
        local profile = GetActiveProfile()
        if not db or not profile then
            return
        end

        if IsPlayerInRaid() then
            Print("Capture cancelled. You cannot capture outside settings during a raid.")
            return
        end

        if IsInMajorCity() then
            Print("Capture cancelled. Leave the city first so the outside graphics are active.")
            return
        end

        profile.outside = profile.outside or {}
        for _, setting in ipairs(settings) do
            local value = GetCVarValue(setting.cvar)
            if value ~= nil then
                profile.outside[setting.cvar] = value
                -- This remains a seed for profiles created in the future;
                -- existing profiles' outside tables are not auto-updated.
                db.originalSettings[setting.cvar] = value
            end
        end

        for _, setting in ipairs(settings) do
            drafts.outside[setting.cvar] = profile.outside[setting.cvar]
        end
        if activeTab == "outside" then
            draft = drafts.outside
            RefreshEditorSliderValues()
        end

        currentMode = "NORMAL"
        Print("Current graphics captured into the active profile's Outside-City settings.")
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

--============================================================
-- PROFILE MANAGEMENT
--============================================================

local function RefreshProfileDropdown()
    if not dropdown or not CityGraphicsSwitcherDB or not CityGraphicsSwitcherDB.profiles then
        return
    end

    if type(UIDropDownMenu_Initialize) ~= "function" then
        return
    end

    UIDropDownMenu_Initialize(dropdown, function(self, level)
        local names = {}

        for name in pairs(CityGraphicsSwitcherDB.profiles) do
            table.insert(names, name)
        end
        table.sort(names)

        for _, name in ipairs(names) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = name
            info.value = name
            info.checked = selectedProfile == name
            info.func = function()
                selectedProfile = name
                UIDropDownMenu_SetText(dropdown, name)
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)

    UIDropDownMenu_SetText(dropdown, selectedProfile or "Select Profile")
end

local function ActivateSelectedProfile(name)
    local db = CityGraphicsSwitcherDB
    if not db or type(db.profiles) ~= "table" then
        return false
    end

    local profile = db.profiles[name]
    if type(profile) ~= "table" then
        Print("Profile not found: " .. tostring(name))
        return false
    end

    db.activeProfile = name
    selectedProfile = name

    -- Loading a profile is an editor operation only. Record the current
    -- physical mode so the one-second monitor does not immediately apply it.
    -- A later zone transition will still automatically select the right tab.
    if not IsPlayerInRaid() then
        currentMode = IsInMajorCity() and "CITY" or "NORMAL"
    end

    Print("Profile loaded: " .. tostring(name) .. ". Settings are displayed but NOT applied; use the Apply button on either tab.")
    return true
end

local function BuildProfileSnapshot()
    local db = CityGraphicsSwitcherDB
    local sourceProfile = GetActiveProfile()
    local snapshot = { city = {}, outside = {}, schemaVersion = 2 }

    for _, setting in ipairs(settings) do
        local cvar = setting.cvar
        for _, tabName in ipairs({ "city", "outside" }) do
            local value = drafts[tabName] and tonumber(drafts[tabName][cvar])
            if value == nil and sourceProfile and sourceProfile[tabName] then
                value = tonumber(sourceProfile[tabName][cvar])
            end
            if value == nil then
                value = tonumber(db.originalSettings and db.originalSettings[cvar])
            end
            if value == nil then
                value = tonumber(setting.currentValue)
            end
            if value ~= nil then
                snapshot[tabName][cvar] = value
            end
        end
    end

    return snapshot
end

local function ClearProfileNameInput()
    local nameBox = _G and _G["CGSProfileNameBox"]
    if nameBox then
        nameBox:SetText("")
        nameBox:ClearFocus()
    end
end

local function CommitNamedProfile(name, snapshot, overwritten)
    local db = CityGraphicsSwitcherDB
    if not db or type(db.profiles) ~= "table" or type(snapshot) ~= "table" then
        return false
    end

    db.profiles[name] = {
        city = snapshot.city or {},
        outside = snapshot.outside or {},
        schemaVersion = 2,
    }
    db.activeProfile = name
    selectedProfile = name

    -- Saving or overwriting a profile must not change the live graphics.
    if not IsPlayerInRaid() then
        currentMode = IsInMajorCity() and "CITY" or "NORMAL"
    end

    RefreshProfileDropdown()
    LoadEditorValues()
    ClearProfileNameInput()

    Print((overwritten and "Overwrote existing profile: " or "Created profile: ") .. name ..
        ". Neither tab was applied to the live client.")
    return true
end

local function SaveProfileByName(name)
    local db = CityGraphicsSwitcherDB
    if not db or type(db.profiles) ~= "table" then
        Print("Profile database is unavailable.")
        return false
    end

    name = tostring(name or "")
    if type(strtrim) == "function" then
        name = strtrim(name)
    else
        name = name:match("^%s*(.-)%s*$")
    end

    if name == "" then
        Print("Enter a profile name.")
        return false
    end
    if #name > 30 then
        Print("Profile name cannot exceed 30 characters.")
        return false
    end

    local snapshot = BuildProfileSnapshot()
    if db.profiles[name] then
        local popup = StaticPopup_Show("CGS_OVERWRITE_PROFILE", name, nil, {
            name = name,
            snapshot = snapshot,
        })
        if not popup then
            Print("Could not open the overwrite confirmation. No profile was changed.")
        end
        return false
    end

    return CommitNamedProfile(name, snapshot, false)
end

StaticPopupDialogs["CGS_OVERWRITE_PROFILE"] = {
    text = "ARE YOU SURE YOU WANT TO OVERWRITE '%s'?\n\n" ..
        "This will replace BOTH the In-City and Outside-City settings in that profile " ..
        "with the values currently shown in the editor.\n\n" ..
        "This cannot be undone. Your live graphics settings will NOT be changed.",
    button1 = "Yes, Overwrite",
    button2 = "No, Cancel",
    OnAccept = function(self, data)
        if type(data) ~= "table" or type(data.name) ~= "string" or type(data.snapshot) ~= "table" then
            return
        end
        CommitNamedProfile(data.name, data.snapshot, true)
    end,
    OnCancel = function(self, data)
        local profileName = type(data) == "table" and data.name or ""
        Print("Overwrite cancelled for profile '" .. tostring(profileName) .. "'. The existing profile was not changed.")
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

local function LoadSelectedProfile()
    if not selectedProfile then
        Print("Select a profile first.")
        return
    end

    if ActivateSelectedProfile(selectedProfile) then
        LoadEditorValues()
        RefreshProfileDropdown()
    end
end

local function DeleteSelectedProfile()
    local name = selectedProfile
    local db = CityGraphicsSwitcherDB

    if not name then
        Print("Select a profile first.")
        return
    end
    if name == db.activeProfile then
        Print("You cannot delete the active profile.")
        return
    end
    if not db.profiles[name] then
        Print("Profile not found.")
        return
    end

    StaticPopup_Show("CGS_DELETE_PROFILE", name, nil, name)
end

StaticPopupDialogs["CGS_DELETE_PROFILE"] = {
    text = "Delete profile '%s'?\n\nThis action cannot be undone.",
    button1 = "Delete",
    button2 = "Cancel",
    OnAccept = function(self, data)
        local name = data
        local db = CityGraphicsSwitcherDB

        if not name or not db or not db.profiles or not db.profiles[name] then
            return
        end
        if name == db.activeProfile then
            Print("You cannot delete the active profile.")
            return
        end

        db.profiles[name] = nil
        selectedProfile = db.activeProfile
        RefreshProfileDropdown()
        Print("Profile deleted: " .. tostring(name))
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

--============================================================
-- IN-APP CONSOLE LOG
--============================================================

UpdateConsoleLog = function()
    if not consoleLogText or not consoleLogContent or not consoleLogScroll then
        return
    end

    local viewportWidth = consoleLogScroll:GetWidth() or 0
    local viewportHeight = consoleLogScroll:GetHeight() or 0
    if viewportWidth <= 0 then
        viewportWidth = 580
    end

    local previousHeight = consoleLogContent:GetHeight() or viewportHeight
    local previousOffset = type(consoleLogScroll.GetVerticalScroll) == "function"
        and consoleLogScroll:GetVerticalScroll() or 0
    local previousRange = math.max(0, previousHeight - viewportHeight)
    local wasAtBottom = previousOffset >= (previousRange - 2)

    local textWidth = math.max(100, viewportWidth - 8)
    consoleLogContent:SetWidth(textWidth)
    -- Give the FontString enough initial height before measuring it. Otherwise
    -- a short initial height can truncate the text before GetStringHeight runs.
    consoleLogContent:SetHeight(10000)
    consoleLogText:SetWidth(textWidth)
    consoleLogText:SetHeight(10000)
    consoleLogText:SetText(table.concat(consoleLogMessages, "\n"))

    local measuredHeight = 0
    if type(consoleLogText.GetStringHeight) == "function" then
        measuredHeight = consoleLogText:GetStringHeight() or 0
    end

    -- Every long message is manually wrapped above, so explicit line breaks
    -- provide an accurate height even on clients where string height ignores wrap.
    if measuredHeight <= 0 then
        local lineCount = 0
        local allLines = table.concat(consoleLogMessages, "\n")
        for _ in (allLines .. "\n"):gmatch("(.-)\n") do
            lineCount = lineCount + 1
        end
        measuredHeight = math.max(14, lineCount * 14)
    end

    local contentHeight = math.max(viewportHeight, measuredHeight + 4)
    consoleLogContent:SetHeight(contentHeight)
    consoleLogText:SetHeight(contentHeight)

    -- Flush the scroll child dimensions before selecting the newest-message offset.
    if type(consoleLogScroll.UpdateScrollChildRect) == "function" then
        consoleLogScroll:UpdateScrollChildRect()
    end
    if type(consoleLogScroll.SetVerticalScroll) == "function" then
        local newRange = math.max(0, contentHeight - viewportHeight)
        local newOffset
        if not consoleLogVisible or wasAtBottom then
            newOffset = newRange
        else
            -- Do not yank the reader back to the bottom if they are reviewing
            -- older log entries while a new message arrives.
            newOffset = math.min(previousOffset, newRange)
        end
        consoleLogScroll:SetVerticalScroll(newOffset)
    end
end

local function SetConsoleLogVisible(visible)
    consoleLogVisible = visible == true

    if consoleLogFrame then
        if consoleLogVisible then
            consoleLogFrame:Show()
        else
            consoleLogFrame:Hide()
        end
    end

    if consoleLogToggleButton then
        consoleLogToggleButton:SetText(consoleLogVisible and "hide logs" or "Show Logs")
    end

    if settingsScrollFrame and panel then
        settingsScrollFrame:ClearAllPoints()
        settingsScrollFrame:SetPoint("TOPLEFT", panel, "TOPLEFT", 22, -183)
        settingsScrollFrame:SetPoint(
            "BOTTOMRIGHT",
            panel,
            "BOTTOMRIGHT",
            -42,
            consoleLogVisible and 184 or 75
        )
    end

    if consoleLogVisible and UpdateConsoleLog then
        UpdateConsoleLog()
    end
end

local function ToggleConsoleLog()
    SetConsoleLogVisible(not consoleLogVisible)
end

local function CreateConsoleLog()
    consoleLogFrame = CreateFrame("Frame", "CGSConsoleLogFrame", panel)
    consoleLogFrame:SetHeight(110)
    consoleLogFrame:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 22, 60)
    consoleLogFrame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -22, 60)

    -- Use a plain black texture so the console has a consistent background
    -- regardless of the active UI skin or theme.
    local background = consoleLogFrame:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(consoleLogFrame)
    if type(background.SetColorTexture) == "function" then
        background:SetColorTexture(0, 0, 0, 0.96)
    else
        background:SetTexture("Interface\\Buttons\\WHITE8X8")
        if type(background.SetVertexColor) == "function" then
            background:SetVertexColor(0, 0, 0, 0.96)
        end
    end

    consoleLogScroll = CreateFrame(
        "ScrollFrame",
        "CGSConsoleLogScroll",
        consoleLogFrame,
        "UIPanelScrollFrameTemplate"
    )
    consoleLogScroll:SetPoint("TOPLEFT", consoleLogFrame, "TOPLEFT", 8, -7)
    consoleLogScroll:SetPoint("BOTTOMRIGHT", consoleLogFrame, "BOTTOMRIGHT", -28, 7)

    consoleLogContent = CreateFrame("Frame", "CGSConsoleLogContent", consoleLogScroll)
    consoleLogContent:SetSize(1, 1)
    consoleLogScroll:SetScrollChild(consoleLogContent)

    consoleLogText = consoleLogContent:CreateFontString("CGSConsoleLogText", "OVERLAY", "GameFontHighlightSmall")
    consoleLogText:SetPoint("TOPLEFT", consoleLogContent, "TOPLEFT", 0, 0)
    consoleLogText:SetJustifyH("LEFT")
    if type(consoleLogText.SetJustifyV) == "function" then
        consoleLogText:SetJustifyV("TOP")
    end
    if type(consoleLogText.SetWordWrap) == "function" then
        consoleLogText:SetWordWrap(false)
    end
    if type(consoleLogText.SetTextColor) == "function" then
        consoleLogText:SetTextColor(1, 1, 1, 1)
    end

    if type(consoleLogScroll.EnableMouseWheel) == "function" then
        consoleLogScroll:EnableMouseWheel(true)
        consoleLogScroll:SetScript("OnMouseWheel", function(self, delta)
            local current = type(self.GetVerticalScroll) == "function" and self:GetVerticalScroll() or 0
            local viewport = self:GetHeight() or 0
            local content = consoleLogContent:GetHeight() or 0
            local maximum = math.max(0, content - viewport)
            local nextValue = math.max(0, math.min(maximum, current - (delta * 30)))
            self:SetVerticalScroll(nextValue)
        end)
    end

    consoleLogFrame:Hide()
    consoleLogVisible = false
    if consoleLogToggleButton then
        consoleLogToggleButton:SetText("Show Logs")
    end
    UpdateConsoleLog()
end

--============================================================
-- CONFIGURATION WINDOW
--============================================================

local function CreatePanel()
    if panel then
        return
    end

    panel = CreateFrame(
        "Frame",
        "CityGraphicsSwitcherPanel",
        UIParent,
        "BasicFrameTemplateWithInset"
    )

    panel:SetSize(680, 690)
    panel:SetPoint("CENTER")
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    panel:SetClampedToScreen(true)
    panel:Hide()

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", panel, "TOP", 0, -8)
    title:SetText("City Graphics Switcher")

    local subtitle = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    subtitle:SetPoint("TOP", panel, "TOP", 0, -32)
    subtitle:SetText("IV Therapy | Waffle House | WoW Forever PVP")

    local profileLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    profileLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 22, -53)
    profileLabel:SetText("Active graphics profile:")

    dropdown = CreateFrame("Frame", "CGSProfileDropdown", panel, "UIDropDownMenuTemplate")
    dropdown:SetPoint("TOPLEFT", panel, "TOPLEFT", 5, -63)
    UIDropDownMenu_SetWidth(dropdown, 180)

    local nameBox = CreateFrame("EditBox", "CGSProfileNameBox", panel, "InputBoxTemplate")
    nameBox:SetSize(130, 25)
    nameBox:SetPoint("LEFT", dropdown, "RIGHT", 5, 3)
    nameBox:SetAutoFocus(false)
    nameBox:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)

    local saveProfileButton = CreateFrame("Button", "CGSSaveProfileButton", panel, "UIPanelButtonTemplate")
    saveProfileButton:SetSize(115, 25)
    saveProfileButton:SetPoint("TOPLEFT", panel, "TOPLEFT", 22, -112)
    saveProfileButton:SetText("Save Profile")
    saveProfileButton:SetScript("OnClick", function()
        SaveProfileByName(nameBox:GetText())
    end)

    local loadButton = CreateFrame("Button", "CGSLoadProfileButton", panel, "UIPanelButtonTemplate")
    loadButton:SetSize(100, 25)
    loadButton:SetPoint("LEFT", saveProfileButton, "RIGHT", 10, 0)
    loadButton:SetText("Load Profile")
    loadButton:SetScript("OnClick", LoadSelectedProfile)

    local deleteButton = CreateFrame("Button", "CGSDeleteProfileButton", panel, "UIPanelButtonTemplate")
    deleteButton:SetSize(80, 25)
    deleteButton:SetPoint("LEFT", loadButton, "RIGHT", 10, 0)
    deleteButton:SetText("Delete")
    deleteButton:SetScript("OnClick", DeleteSelectedProfile)

    -- Horizontal view tabs.
    local cityTabButton = CreateFrame("Button", "CGSCityTabButton", panel, "UIPanelButtonTemplate")
    cityTabButton:SetSize(250, 28)
    cityTabButton:SetPoint("TOPLEFT", panel, "TOPLEFT", 22, -145)

    local outsideTabButton = CreateFrame("Button", "CGSOutsideTabButton", panel, "UIPanelButtonTemplate")
    outsideTabButton:SetSize(250, 28)
    outsideTabButton:SetPoint("LEFT", cityTabButton, "RIGHT", 8, 0)

    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    settingsScrollFrame = scroll
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 22, -183)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -42, 75)

    -- Atmospheric fantasy artwork behind the settings controls. The source
    -- artwork is letterboxed in a power-of-two TGA; these UVs select only the
    -- original landscape image and crop its sides to the viewport aspect ratio.
    -- A deep-indigo overlay keeps the text, sliders and tooltips easy to read.
    local panelBackground = scroll:CreateTexture(nil, "BACKGROUND", nil, -8)
    panelBackground:SetTexture(PANEL_BACKGROUND_TEXTURE)
    panelBackground:SetAllPoints(scroll)
    panelBackground:SetTexCoord(0.10, 0.90, 0.21875, 0.78125)
    panelBackground:SetAlpha(0.86)

    local panelBackgroundTint = scroll:CreateTexture(nil, "BACKGROUND", nil, -7)
    panelBackgroundTint:SetTexture("Interface\\Buttons\\WHITE8X8")
    panelBackgroundTint:SetVertexColor(0.035, 0.012, 0.095)
    panelBackgroundTint:SetAlpha(0.55)
    panelBackgroundTint:SetAllPoints(scroll)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(570, math.max(1, #settings * 48))
    scroll:SetScrollChild(content)

    if #settings == 0 then
        local emptyText = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        emptyText:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
        emptyText:SetText("No supported graphics CVars were detected.")
    end

    for index, setting in ipairs(settings) do
        local y = -((index - 1) * 48)

        local label = CreateFrame("Button", nil, content)
        label:SetSize(200, 30)
        label:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)

        local labelText = label:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        labelText:SetPoint("LEFT", label, "LEFT")
        labelText:SetText(setting.name)

        label:SetScript("OnEnter", function(self)
            ShowSettingTooltip(self, setting)
        end)
        label:SetScript("OnLeave", HideSettingTooltip)

        local minusButton = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
        minusButton:SetSize(24, 22)
        minusButton:SetPoint("LEFT", content, "TOPLEFT", 210, y - 13)
        minusButton:SetText("-")
        minusButton:SetScript("OnClick", function()
            AdjustEditorSettingByStep(setting, -1)
        end)
        minusButton:SetScript("OnEnter", function(self)
            ShowSettingTooltip(self, setting)
        end)
        minusButton:SetScript("OnLeave", HideSettingTooltip)

        local slider = CreateFrame("Slider", nil, content, "OptionsSliderTemplate")
        slider:SetSize(190, 18)
        slider:SetPoint("LEFT", minusButton, "RIGHT", 6, 0)
        slider:SetMinMaxValues(setting.minimum or 0, setting.maximum or 1)
        slider:SetValueStep(setting.range and setting.range.step or 1)
        if type(slider.SetObeyStepOnDrag) == "function" then
            slider:SetObeyStepOnDrag(true)
        end

        local plusButton = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
        plusButton:SetSize(24, 22)
        plusButton:SetPoint("LEFT", slider, "RIGHT", 6, 0)
        plusButton:SetText("+")
        plusButton:SetScript("OnClick", function()
            AdjustEditorSettingByStep(setting, 1)
        end)
        plusButton:SetScript("OnEnter", function(self)
            ShowSettingTooltip(self, setting)
        end)
        plusButton:SetScript("OnLeave", HideSettingTooltip)

        local valueText = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        valueText:SetPoint("LEFT", plusButton, "RIGHT", 8, 0)
        valueText:SetWidth(70)
        valueText:SetJustifyH("LEFT")

        setting.slider = slider
        setting.valueText = valueText
        setting.minusButton = minusButton
        setting.plusButton = plusButton

        slider:SetScript("OnValueChanged", function(self, value)
            if setting.loading then
                return
            end

            local snapped = RoundToSettingStep(setting, value)
            if not IsFiniteNumber(snapped) then
                return
            end

            draft[setting.cvar] = snapped
            valueText:SetText(FormatSettingValue(setting, snapped))
            UpdateStepButtonStates(setting, snapped)

            if math.abs(value - snapped) > 0.0001 then
                setting.loading = true
                self:SetValue(snapped)
                setting.loading = false
            end
        end)

        slider:SetScript("OnEnter", function(self)
            ShowSettingTooltip(self, setting)
        end)
        slider:SetScript("OnLeave", HideSettingTooltip)

        local initialValue = draft[setting.cvar]
        if initialValue == nil then
            initialValue = setting.currentValue
        end
        if initialValue ~= nil then
            SetEditorSliderValue(setting, initialValue)
        else
            valueText:SetText("N/A")
        end
    end

    -- The console occupies a collapsible area immediately above the footer.
    CreateConsoleLog()

    local useOutsideButton = CreateFrame("Button", "CGSUseOutsideCityButton", panel, "UIPanelButtonTemplate")
    useOutsideButton:SetSize(180, 30)
    useOutsideButton:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 22, 20)
    useOutsideButton:SetText("Use Outside-City Settings")
    useOutsideButton:SetScript("OnClick", UseOutsideCitySettings)

    local applyButton = CreateFrame("Button", "CGSApplyButton", panel, "UIPanelButtonTemplate")
    applyButton:SetSize(120, 30)
    applyButton:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 210, 20)
    applyButton:SetScript("OnClick", ApplyActiveTab)

    local saveButton = CreateFrame("Button", "CGSSaveToProfileButton", panel, "UIPanelButtonTemplate")
    saveButton:SetSize(135, 30)
    saveButton:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 338, 20)
    saveButton:SetScript("OnClick", SaveActiveTabToProfile)

    consoleLogToggleButton = CreateFrame("Button", "CGSConsoleLogToggleButton", panel, "UIPanelButtonTemplate")
    consoleLogToggleButton:SetSize(90, 30)
    consoleLogToggleButton:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 481, 20)
    consoleLogToggleButton:SetText("Show Logs")
    consoleLogToggleButton:SetScript("OnClick", ToggleConsoleLog)

    local closeButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    closeButton:SetSize(70, 30)
    closeButton:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 579, 20)
    closeButton:SetText("Close")
    closeButton:SetScript("OnClick", function()
        panel:Hide()
    end)

    cityTabButton:SetScript("OnClick", function()
        SwitchEditorTab("city", cityTabButton, outsideTabButton, applyButton, saveButton, useOutsideButton)
    end)
    outsideTabButton:SetScript("OnClick", function()
        SwitchEditorTab("outside", cityTabButton, outsideTabButton, applyButton, saveButton, useOutsideButton)
    end)
    UpdateTabButtonLabels(cityTabButton, outsideTabButton, applyButton, saveButton, useOutsideButton)
    SetConsoleLogVisible(false)
    UpdateConsoleLog()

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "CityGraphicsSwitcherPanel")
    end

    nameBox:SetScript("OnEnterPressed", function(self)
        SaveProfileByName(self:GetText())
    end)
end

--============================================================
-- PANEL TOGGLE AND DIAGNOSTICS
--============================================================

local function TogglePanel()
    if not panel then
        Print("Configuration window is unavailable.")
        return
    end

    if panel:IsShown() then
        panel:Hide()
    else
        selectedProfile = CityGraphicsSwitcherDB.activeProfile
        LoadEditorValues()
        RefreshProfileDropdown()
        panel:Show()
    end
end

--============================================================
-- MINIMAP BUTTON
--============================================================

-- LibDBIcon owns minimap shape detection, positioning, and drag handling.
-- This addon only refreshes its registered button when the minimap layout changes.
local function RefreshMinimapButtonPosition()
    if not minimapButton or not Minimap or not LibDBIcon
        or type(LibDBIcon.Refresh) ~= "function" then
        return
    end

    -- Leatrix Plus reparents bagged buttons into its bag frame.  Only update
    -- the position while the button is actually on the minimap.
    if minimapButton.GetParent and minimapButton:GetParent() ~= Minimap then
        return
    end

    local options = CityGraphicsSwitcherDB and CityGraphicsSwitcherDB.minimapButton
    if type(options) ~= "table" then return end
    local position = tonumber(options.minimapPos) or tonumber(options.angle) or 225
    options.minimapPos = position % 360
    LibDBIcon:Refresh(MINIMAP_DBICON_NAME, options)
end

local function InstallMinimapPositionHooks()
    if minimapSizeHooked or not Minimap or not Minimap.HookScript then
        return
    end

    Minimap:HookScript("OnSizeChanged", function()
        if C_Timer and type(C_Timer.After) == "function" then
            C_Timer.After(0, RefreshMinimapButtonPosition)
        else
            RefreshMinimapButtonPosition()
        end
    end)
    minimapSizeHooked = true
end

local function PrintMinimapShapeDiagnostics()
    local shape = "ROUND"
    local reportedByAddon = false
    local shapeGetter = _G and _G.GetMinimapShape
    if type(shapeGetter) == "function" then
        local ok, value = pcall(shapeGetter)
        if ok and type(value) == "string" and value ~= "" then
            shape = value:upper()
            reportedByAddon = true
        end
    end
    local width = Minimap and Minimap.GetWidth and Minimap:GetWidth() or 0
    local height = Minimap and Minimap.GetHeight and Minimap:GetHeight() or 0

    if reportedByAddon then
        Print("Minimap shape: " .. shape .. " (reported by GetMinimapShape).")
    else
        Print("Minimap shape: ROUND fallback (GetMinimapShape is unavailable).")
    end

    Print("Minimap size: " .. tostring(width) .. " x " .. tostring(height))
    Print("Saved button angle: " .. tostring(CityGraphicsSwitcherDB and CityGraphicsSwitcherDB.minimapButton and CityGraphicsSwitcherDB.minimapButton.minimapPos or 225))
    RefreshMinimapButtonPosition()
end

local function SetMinimapButtonShown(shown)
    if not CityGraphicsSwitcherDB then
        return
    end

    CityGraphicsSwitcherDB.minimapButton = CityGraphicsSwitcherDB.minimapButton or {}
    CityGraphicsSwitcherDB.minimapButton.hidden = not shown
    CityGraphicsSwitcherDB.minimapButton.hide = not shown

    if minimapButton then
        if shown then
            minimapButton:Show()
        else
            minimapButton:Hide()
        end
    end

    Print("Minimap button " .. (shown and "shown." or "hidden."))
end

local function ToggleMinimapButton()
    if not CityGraphicsSwitcherDB or type(CityGraphicsSwitcherDB.minimapButton) ~= "table" then
        Print("Minimap button is unavailable on this UI.")
        return
    end

    -- Use the saved visibility preference, not IsShown(), because Leatrix Plus
    -- deliberately hides bagged buttons while the bag is closed.
    SetMinimapButtonShown(CityGraphicsSwitcherDB.minimapButton.hidden == true)
end

local function CreateMinimapButton()
    if minimapButton then
        return
    end

    if not Minimap or type(CreateFrame) ~= "function" then
        Print("Minimap button unavailable: Minimap frame was not found.")
        return
    end
    if not LibDataBroker or not LibDBIcon then
        error("LibDataBroker-1.1 or LibDBIcon-1.0 could not be loaded.")
    end

    local options = CityGraphicsSwitcherDB.minimapButton
    options.minimapPos = tonumber(options.minimapPos) or tonumber(options.angle) or 225
    if not IsFiniteNumber(options.minimapPos) then
        options.minimapPos = 225
    end
    options.minimapPos = options.minimapPos % 360
    options.angle = options.minimapPos
    options.hide = options.hidden == true

    local dataObject = LibDataBroker:GetDataObjectByName(MINIMAP_DBICON_NAME)
    if not dataObject then
        dataObject = LibDataBroker:NewDataObject(MINIMAP_DBICON_NAME, {
            type = "launcher",
            text = "City Graphics Switcher",
            label = "City Graphics Switcher",
            icon = MINIMAP_BUTTON_ICON,
            OnClick = function(button, mouseButton)
                if mouseButton ~= "LeftButton" then
                    return
                end
                -- Match the original custom button: a drag must not trigger a click.
                local now = type(GetTime) == "function" and GetTime() or 0
                if button.lastDragStop and now - button.lastDragStop < 0.25 then
                    return
                end
                TogglePanel()
            end,
            OnEnter = function(self)
                if not GameTooltip then return end
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:SetText("City Graphics Switcher", 1, 1, 1)
                GameTooltip:AddLine("Left-click to open settings", 0.85, 0.85, 0.85)
                GameTooltip:AddLine("Drag to move this button", 0.85, 0.85, 0.85)
                GameTooltip:Show()
            end,
            OnLeave = function()
                if GameTooltip then GameTooltip:Hide() end
            end,
        })
    end

    if not LibDBIcon:IsRegistered(MINIMAP_DBICON_NAME) then
        LibDBIcon:Register(MINIMAP_DBICON_NAME, dataObject, options)
    end

    minimapButton = LibDBIcon:GetMinimapButton(MINIMAP_DBICON_NAME)
    if not minimapButton then
        error("LibDBIcon registered the City Graphics Switcher button but did not return its frame.")
    end

    -- Match the normal LibDBIcon appearance used by other addon buttons.
    -- Leatrix Plus uses this same reset sequence when restoring buttons that
    -- have had their standard border, background, or icon layout customized.
    if type(LibDBIcon.ResetButtonSize) == "function" then
        LibDBIcon:ResetButtonSize(MINIMAP_DBICON_NAME)
    else
        minimapButton:SetSize(31, 31)
    end
    if type(LibDBIcon.ResetButtonHighlightTexture) == "function" then
        LibDBIcon:ResetButtonHighlightTexture(MINIMAP_DBICON_NAME)
    end
    if type(LibDBIcon.ResetButtonBorder) == "function" then
        LibDBIcon:ResetButtonBorder(MINIMAP_DBICON_NAME)
    elseif minimapButton.border then
        minimapButton.border:Show()
    end
    if type(LibDBIcon.ResetButtonBackground) == "function" then
        LibDBIcon:ResetButtonBackground(MINIMAP_DBICON_NAME)
    elseif minimapButton.background then
        minimapButton.background:Show()
    end
    if type(LibDBIcon.ResetButtonIcon) == "function" then
        LibDBIcon:ResetButtonIcon(MINIMAP_DBICON_NAME)
    elseif minimapButton.icon then
        minimapButton.icon:SetTexture(MINIMAP_BUTTON_ICON)
        minimapButton.icon:ClearAllPoints()
        minimapButton.icon:SetSize(17, 17)
        minimapButton.icon:SetPoint("TOPLEFT", 7, -6)
        if type(minimapButton.icon.UpdateCoord) == "function" then
            minimapButton.icon:UpdateCoord()
        end
    end

    minimapButton:HookScript("OnDragStop", function(button)
        button.lastDragStop = type(GetTime) == "function" and GetTime() or 0
        options.angle = tonumber(options.minimapPos) or options.angle or 225
    end)

    InstallMinimapPositionHooks()
    if options.hidden then
        minimapButton:Hide()
    else
        minimapButton:Show()
    end
end

local function PrintCVarDiagnostics()
    RefreshLiveSettingValues()
    Print("Graphics CVar diagnostics (client values are read live):")
    Print("C_CVar.GetCVar: " .. tostring(C_CVar and type(C_CVar.GetCVar) or "unavailable"))
    Print("C_CVar.GetCVarInfo: " .. tostring(C_CVar and type(C_CVar.GetCVarInfo) or "unavailable"))
    Print("C_CVar.SetCVar: " .. tostring(C_CVar and type(C_CVar.SetCVar) or "unavailable"))

    for _, setting in ipairs(settings) do
        local details = GetCVarDetails(setting.cvar)
        local rangeText = "unknown"
        if setting.minimum ~= nil and setting.maximum ~= nil then
            rangeText = tostring(setting.minimum) .. "-" .. tostring(setting.maximum) ..
                " step " .. tostring(setting.range and setting.range.step or "?")
        end

        Print(setting.name .. " | " .. setting.cvar ..
            " | Current: " .. tostring(details.current) ..
            " | Default: " .. tostring(details.default) ..
            " | Slider: " .. rangeText ..
            " | Locked: " .. tostring(details.locked) ..
            " | Secure: " .. tostring(details.secure) ..
            " | ReadOnly: " .. tostring(details.readOnly))
    end

    Print("The client CVar API does not report generic slider min/max values; slider bounds use the client-specific catalogue.")
end

local function PrintMinimapLibraryStatus()
    if not LibDBIcon then
        Print("LibDBIcon: unavailable; the standard minimap library did not load.")
        return
    end

    local button
    if type(LibDBIcon.GetMinimapButton) == "function" then
        button = LibDBIcon:GetMinimapButton(MINIMAP_DBICON_NAME)
    end
    local registered = type(LibDBIcon.IsRegistered) == "function"
        and LibDBIcon:IsRegistered(MINIMAP_DBICON_NAME) or false
    local inList = false
    if type(LibDBIcon.GetButtonList) == "function" then
        for _, name in ipairs(LibDBIcon:GetButtonList()) do
            if name == MINIMAP_DBICON_NAME then
                inList = true
                break
            end
        end
    end

    local parentName = "none"
    if button and button.GetParent then
        local parent = button:GetParent()
        if parent then
            parentName = (parent.GetName and parent:GetName()) or "unnamed frame"
            if parent == Minimap then parentName = "Minimap" end
        end
    end
    local label = button and button.dataObject and button.dataObject.label or "none"
    local hidden = button and button.db and tostring(button.db.hide) or "no button database"
    local shown = button and button.IsShown and tostring(button:IsShown()) or "no button"
    local keepValue = _G.LeaPlusDB and _G.LeaPlusDB.MiniKeepButtons
        and _G.LeaPlusDB.MiniKeepButtons[string.lower(MINIMAP_DBICON_NAME)]
    local bagState = _G.LeaPlusLC and _G.LeaPlusLC["MinimapButtonBag"] or "unavailable"

    Print("LibDBIcon registration: " .. tostring(registered) .. "; button list: " .. tostring(inList) .. ".")
    Print("Button label: " .. tostring(label) .. "; db.hide: " .. tostring(hidden) .. "; visible: " .. shown .. "; parent: " .. parentName .. ".")
    Print("Leatrix Plus Button Bag: " .. tostring(bagState) .. "; Kept Buttons entry: " .. tostring(keepValue) .. ".")
    Print("For the bag, expect registration=true, db.hide=false, Button Bag=On, and Kept Buttons=nil/false.")
end

local function PrintStatus()
    Print("Current mode: " .. tostring(currentMode or "Not evaluated"))
    Print("Active profile: " .. tostring(CityGraphicsSwitcherDB and CityGraphicsSwitcherDB.activeProfile or "None"))
    Print("Current editor tab: " .. (activeTab == "city" and "In-City Graphics" or "Outside-City Graphics"))
    Print("Raid suspended: " .. tostring(raidPaused))
    Print("Detected settings: " .. tostring(#settings))
    PrintMinimapLibraryStatus()
end

local function PrintHelp()
    Print("Commands: /cgs, /cgs status, /cgs check, /cgs normal")
    Print("          /cgs ranges (or diagnose), /cgs refresh, /cgs capture")
    Print("Profiles store independent In-City and Outside-City graphics settings.")
    Print("Each tab has separate Apply and Save to Profile buttons; Apply never saves automatically.")
    Print("Loading or saving a named profile does not apply graphics; use the tab Apply button.")
    Print("Use Outside-City Settings copies outside values into the In-City sliders only.")
    Print("Blizzard Graphics menu changes do not automatically update saved Outside-City settings.")
    Print("Use /cgs capture to explicitly capture current live values into Outside-City settings.")
    Print("Every slider has -/+ buttons that change its draft by exactly one configured step.")
    Print("The catalogue also includes weather density, sun shafts, glow, footprints, fog and cloud detail.")
    Print("          /cgs minimap [show|hide|shape], /cgs help")
    Print("The /citygfx prefix is also supported. Left-click the minimap gear to open settings.")
end

--============================================================
-- SLASH COMMANDS
--============================================================

SLASH_CITYGRAPHICSWITCHER1 = "/cgs"
SLASH_CITYGRAPHICSWITCHER2 = "/citygfx"

SlashCmdList["CITYGRAPHICSWITCHER"] = function(message)
    message = tostring(message or "")
    if type(strtrim) == "function" then
        message = strtrim(message)
    else
        message = message:match("^%s*(.-)%s*$")
    end
    message = string.lower(message)

    if message == "ranges" or message == "diagnose" then
        PrintCVarDiagnostics()
    elseif message == "normal" then
        if IsPlayerInRaid() then
            Print("Manual graphics restoration is disabled during raids.")
        elseif IsInMajorCity() then
            Print("You're in a major city. Leave the city to restore normal graphics.")
        else
            currentMode = nil
            RestoreNormalGraphics()
        end
    elseif message == "check" then
        CheckLocation()
    elseif message == "status" then
        PrintStatus()
    elseif message == "refresh" then
        RefreshLiveValues()
    elseif message == "capture" then
        StaticPopup_Show("CGS_REFRESH_DEFAULTS")
    elseif message == "minimap shape" then
        PrintMinimapShapeDiagnostics()
    elseif message == "minimap" then
        ToggleMinimapButton()
    elseif message == "minimap show" then
        SetMinimapButtonShown(true)
    elseif message == "minimap hide" then
        SetMinimapButtonShown(false)
    elseif message == "help" then
        PrintHelp()
    else
        TogglePanel()
    end
end

--============================================================
-- EVENT REGISTRATION AND INITIALIZATION
--============================================================

addon:RegisterEvent("PLAYER_LOGIN")
addon:RegisterEvent("ZONE_CHANGED")
addon:RegisterEvent("ZONE_CHANGED_INDOORS")
addon:RegisterEvent("ZONE_CHANGED_NEW_AREA")
addon:RegisterEvent("PLAYER_ENTERING_WORLD")
addon:RegisterEvent("PLAYER_REGEN_DISABLED")
addon:RegisterEvent("PLAYER_REGEN_ENABLED")
addon:RegisterEvent("CVAR_UPDATE")
addon:RegisterEvent("DISPLAY_SIZE_CHANGED")
addon:RegisterEvent("UI_SCALE_CHANGED")

addon:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        -- CVars are available by PLAYER_LOGIN in the target client.
        DiscoverSettings()
        InitializeDatabase()
        CreatePanel()
        CreateMinimapButton()

        selectedProfile = CityGraphicsSwitcherDB.activeProfile
        RefreshProfileDropdown()
        LoadEditorValues()

        Print("Loaded successfully!")
        Print("IV Therapy - Waffle House - WoW Forever PVP")
        Print("Version " .. VERSION)
        Print("Type /cgs to open the configuration window.")
        Print("Click the minimap gear to open settings; drag it to reposition.")
        Print("Type /cgs help for the command list, or /cgs ranges for CVar diagnostics.")

        InitialGraphicsCheck()
        StartLocationMonitor()

    elseif event == "CVAR_UPDATE" then
        local changedCVar = ...
        local setting = settingsByCVar[changedCVar]
        if setting then
            setting.currentValue = GetCVarValue(setting.cvar)
        end

    elseif event == "DISPLAY_SIZE_CHANGED" or event == "UI_SCALE_CHANGED" then
        RefreshMinimapButtonPosition()

    elseif event == "PLAYER_REGEN_DISABLED"
        or event == "PLAYER_REGEN_ENABLED"
        or event == "ZONE_CHANGED"
        or event == "ZONE_CHANGED_INDOORS"
        or event == "ZONE_CHANGED_NEW_AREA"
        or event == "PLAYER_ENTERING_WORLD" then
        CheckLocation()
        if event == "PLAYER_ENTERING_WORLD" then
            RefreshMinimapButtonPosition()
        end
    end
end)
