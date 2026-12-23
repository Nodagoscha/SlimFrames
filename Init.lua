-- SlimFrames: Start und globale Events, /slim
--   ADDON_LOADED: gespeicherte Einstellungen laden; PLAYER_LOGIN: Frames bauen.
--   Danach: Kampf an/aus, Ziel, Erholung, Gruppe/Leiter, PvP-Flag.
--   /slim = Fenster, /slim test = Testmodus, /slim spick = Spickzettel dazu,
--   /slim verkauft, scan, favoriten = weiter an das Addon SlimAuction, /slim reset = Positionen zuruecksetzen

local ADDON, ns = ...
local S = ns.state
local DB, defaults, frames, ORDER, UpdatePlayerVisibility = ns.DB, ns.defaults, ns.frames, ns.ORDER, ns.UpdatePlayerVisibility -- Core.lua
local ShowCombatDot, UpdateLeaderIcon, UpdatePvPIcon = ns.ShowCombatDot, ns.UpdateLeaderIcon, ns.UpdatePvPIcon -- Markers.lua
local CreateBlockCaps, LayoutBlockCaps = ns.CreateBlockCaps, ns.LayoutBlockCaps -- Party.lua
local UpdateThreat = ns.UpdateThreat -- Bars.lua
local ApplyAll, CreateAuraBars = ns.ApplyAll, ns.CreateAuraBars -- Layout.lua
local CreateClassBar = ns.CreateClassBar -- ClassBars.lua
local CreateHerbMark, CreatePartyBuffs = ns.CreateHerbMark, ns.CreatePartyBuffs -- PartyBuffs.lua
local CreateHots = ns.CreateHots -- Hots.lua
local CreateDispel = ns.CreateDispel -- Dispel.lua
local ResetAllPositions = ns.ResetAllPositions -- Mover.lua
local CreateUnitFrame, EndModes, HideBlizzard, SetTestMode, Update = ns.CreateUnitFrame, ns.EndModes, ns.HideBlizzard, ns.SetTestMode, ns.Update -- UnitFrame.lua
local SetupClickCast, ToggleClickDebug = ns.SetupClickCast, ns.ToggleClickDebug -- ClickCast.lua
local SetupClickSheet, ToggleClickSheet = ns.SetupClickSheet, ns.ToggleClickSheet -- ClickSheet.lua
local SetupHealMark = ns.SetupHealMark -- HealMark.lua
local SetupMinimap = ns.SetupMinimap -- Minimap.lua
local BuildPanel, RefreshPanel, TogglePanel = ns.BuildPanel, ns.RefreshPanel, ns.TogglePanel -- Config.lua

-- Einstellungen laden: gespeicherte Werte in die feste DB-Tabelle (siehe Core.lua), fehlende
-- mit den Standards fuellen, alte/gestrichene Eintraege aufraeumen
local function LoadSettings()
    for k, v in pairs(SlimFramesDB or {}) do DB[k] = v end
    SlimFramesDB = DB
    if DB.caps == false then DB.capStyle = "Ohne" end -- alte Ein/Aus-Option der Klammern
    -- gestrichen: Klammern ein/aus, /slim dots, Bedrohung (immer an), Mikromenue-Skin, Balken-Textur (immer Klinge),
    -- Entfluchen: eine Taste (Makro)
    DB.caps, DB.dotLog, DB.threat, DB.microSkin, DB.barTexture, DB.dispelAll = nil, nil, nil, nil, nil, nil
    for k, v in pairs(defaults) do if DB[k] == nil then DB[k] = v end end
    DB.pos = DB.pos or {}
end

local function BuildFrames()
    for _, unit in ipairs(ORDER) do CreateUnitFrame(unit) end
    ApplyAll()
    -- Aura-Balken erst nach dem ersten Layout: ihre Spiegelung haengt von der Position ab
    CreateAuraBars(frames.target)
    CreateClassBar(frames.player)
    CreateHots(frames.player) -- Druide: eigene HoTs als ablaufende Striche
    CreatePartyBuffs(frames.player) -- MdW (Druide), Satt
    CreateHerbMark(frames.player) -- Kraeutersuche nicht aktiv
    CreateDispel(frames.player) -- Entfluchen: klickbare Felder je Zauber
    for i = 0, 4 do -- Druide: MdW-Markierung und HoTs; Entfluchen (party0 = ich)
        local f = frames["party" .. i]
        CreatePartyBuffs(f)
        CreateHots(f)
        CreateDispel(f)
    end
    CreateBlockCaps()
    LayoutBlockCaps()
    HideBlizzard()
    for _, f in pairs(frames) do Update(f) end
    SetupClickCast() -- Klick-Zauber auf Player, Ziel und Gruppe
    SetupClickSheet() -- Spickzettel (braucht die Klick-Daten)
    SetupHealMark() -- Heil-Marker Nachwachsen/Heilende Beruehrung (Raenge aus den Klick-Daten)
    BuildPanel()
    SetupMinimap() -- Minimap-Symbol und Eintrag im Addonmenue
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
                     "PLAYER_TARGET_CHANGED", "GROUP_ROSTER_UPDATE", "PLAYER_UPDATE_RESTING",
                     "PARTY_LEADER_CHANGED", "PLAYER_FLAGS_CHANGED" }) do
    ev:RegisterEvent(e)
end
ev:RegisterUnitEvent("UNIT_FACTION", "player") -- PvP-Flag an/aus

ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON then LoadSettings() end
        return
    elseif event == "PLAYER_LOGIN" then
        BuildFrames()
        return
    end
    local player = frames.player
    if not player then return end -- vor dem Login

    if event == "PLAYER_REGEN_DISABLED" then
        -- Kampf beginnt: im Handler ist noch kein Lockdown aktiv, also echte Anzeige wiederherstellen
        if EndModes() then
            RefreshPanel()
            print("|cffffd200SlimFrames:|r Kampf - Test-/Verschiebemodus beendet.")
        end
        UpdatePlayerVisibility(player, true); UpdatePlayerVisibility(frames.pet, true)
        ShowCombatDot(player, true)
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- Kampf vorbei: im Kampf gesperrte Aenderungen nachholen
        if S.pendingApply then ApplyAll() end
        if S.blockCapsPending then LayoutBlockCaps() end
        HideBlizzard()
        UpdatePlayerVisibility(player, false); UpdatePlayerVisibility(frames.pet, false)
        if not S.testMode then
            ShowCombatDot(player, false)
            UpdateThreat(frames.target)
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        UpdatePlayerVisibility(player, InCombatLockdown()); UpdatePlayerVisibility(frames.pet, InCombatLockdown())
    elseif event == "PLAYER_UPDATE_RESTING" then
        if not S.testMode then ShowCombatDot(player, UnitAffectingCombat("player")) end
        UpdatePlayerVisibility(player, InCombatLockdown()); UpdatePlayerVisibility(frames.pet, InCombatLockdown())
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PARTY_LEADER_CHANGED" then
        if event == "GROUP_ROSTER_UPDATE" then LayoutBlockCaps() end -- Klammer waechst/schrumpft mit der Gruppe
        if not S.testMode then -- Krone: Leiterwechsel, Gruppe beigetreten/verlassen
            for _, f in pairs(frames) do if f.leader then UpdateLeaderIcon(f) end end
        end
    elseif event == "UNIT_FACTION" or event == "PLAYER_FLAGS_CHANGED" then
        if not S.testMode then UpdatePvPIcon(player) end
    end
end)

SLASH_SLIMFRAMES1 = "/slim"
SLASH_SLIMFRAMES2 = "/slimframes"
SlashCmdList["SLIMFRAMES"] = function(msg)
    msg = (msg or ""):lower()
    if msg == "reset" then
        ResetAllPositions()
    elseif msg == "spick" then
        ToggleClickSheet()
        RefreshPanel() -- Haken "Spickzettel Freund/Feind" im Fenster
    elseif msg == "verkauft" or msg == "scan" or msg == "favoriten" then
        -- Auktionshaus: eigenes Addon SlimAuction
        if SlashCmdList["SLIMAUCTION"] then
            SlashCmdList["SLIMAUCTION"](msg)
        else
            print("|cffffd200SlimFrames:|r Dafuer muss das Addon SlimAuction aktiv sein.")
        end
    elseif msg == "clickdebug" then
        ToggleClickDebug()
    elseif msg == "test" then
        SetTestMode(not S.testMode)
        RefreshPanel()
    else
        TogglePanel()
    end
end
