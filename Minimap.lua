-- SlimFrames: Minimap-Symbol und Eintrag im Addonmenue an der Minimap (AddonCompartment)
--   Beides kommt aus LibDBIcon (Libs/): Symbol am Rand der Minimap verschiebbar, Position in DB.minimap.
--   Linksklick = Einstellungen, Rechtsklick = Frames verschieben an/aus. Die Option "Minimap-Symbol"
--   blendet nur das Symbol aus (DB.minimap.hide), der Eintrag im Addonmenue bleibt.
--   SetupMinimap() bei PLAYER_LOGIN, IsMinimapShown, SetMinimapShown (Config.lua)

local ADDON, ns = ...
local S = ns.state
local DB = ns.DB -- Core.lua
local SetUnlocked = ns.SetUnlocked -- UnitFrame.lua

local function Icon() return LibStub("LibDBIcon-1.0") end

local function SetupMinimap()
    DB.minimap = DB.minimap or {}
    DB.minimap.showInCompartment = true
    local obj = LibStub("LibDataBroker-1.1"):NewDataObject(ADDON, {
        type = "launcher",
        label = "SlimFrames",
        icon = "Interface\\AddOns\\SlimFrames\\Media\\Symbol",
        OnClick = function(_, button)
            if button == "RightButton" then
                SetUnlocked(not S.unlocked)
                ns.RefreshPanel() -- Haken "Frames verschieben" im Fenster (Config.lua, spaeter geladen)
            else
                ns.TogglePanel()
            end
        end,
        OnTooltipShow = function(tip)
            tip:AddLine("SlimFrames")
            tip:AddLine("Linksklick: Einstellungen", 1, 1, 1)
            tip:AddLine("Rechtsklick: Frames verschieben an/aus", 1, 1, 1)
        end,
    })
    Icon():Register(ADDON, obj, DB.minimap)
end

local function IsMinimapShown() return not (DB.minimap and DB.minimap.hide) end

local function SetMinimapShown(on)
    DB.minimap.hide = not on or nil
    Icon():Refresh(ADDON, DB.minimap)
end

ns.SetupMinimap = SetupMinimap
ns.IsMinimapShown = IsMinimapShown
ns.SetMinimapShown = SetMinimapShown
