-- SlimFrames: Start: Events und /slim

local ADDON, ns = ...
local S = ns.state
local DB, defaults, frames, ORDER, UpdatePlayerVisibility = ns.DB, ns.defaults, ns.frames, ns.ORDER, ns.UpdatePlayerVisibility -- Core.lua
local PvP, ShowCombatDot, UpdateLeaderIcon = ns.PvP, ns.ShowCombatDot, ns.UpdateLeaderIcon -- Markers.lua
local CreateBlockCaps, LayoutBlockCaps = ns.CreateBlockCaps, ns.LayoutBlockCaps -- Party.lua
local UpdateThreat = ns.UpdateThreat -- Bars.lua
local DebugDots = ns.DebugDots -- Dots.lua
local ApplyAll, CreateDots = ns.ApplyAll, ns.CreateDots -- Layout.lua
local TOP_BAR = ns.TOP_BAR -- ClassBars.lua
local ApplyVisibility, CreateUnitFrame, HideBlizzard, SetTestMode, Update = ns.ApplyVisibility, ns.CreateUnitFrame, ns.HideBlizzard, ns.SetTestMode, ns.Update -- UnitFrame.lua
local ApplyMicroSkin = ns.ApplyMicroSkin -- MicroMenu.lua
local BuildPanel = ns.BuildPanel -- Config.lua

------------------------------------------------------------------------
-- Start
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_TARGET_CHANGED")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_UPDATE_RESTING")
ev:RegisterEvent("PARTY_LEADER_CHANGED")
ev:RegisterUnitEvent("UNIT_FACTION", "player") -- PvP-Markierung an/aus
ev:RegisterEvent("PLAYER_FLAGS_CHANGED")
ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        -- gespeicherte Werte in die feste DB-Tabelle kopieren (siehe Core.lua)
        for k, v in pairs(SlimFramesDB or {}) do DB[k] = v end
        SlimFramesDB = DB
        for k, v in pairs(defaults) do if DB[k] == nil then DB[k] = v end end
        DB.pos = DB.pos or {}
        DB.dotLog = nil -- Diagnose von /slim dots nicht dauerhaft mitschleppen
        -- alte Ein/Aus-Option der Klammern -> Form "Ohne"
        if DB.caps == false then DB.capStyle = "Ohne" end
        DB.caps = nil
    elseif event == "PLAYER_LOGIN" then
        for _, unit in ipairs(ORDER) do CreateUnitFrame(unit) end
        ApplyAll()
        CreateDots(frames.target)
        local topBar = TOP_BAR[select(2, UnitClass("player"))]
        if topBar then topBar(frames.player) end
        CreateBlockCaps()
        LayoutBlockCaps()
        HideBlizzard()
        for _, f in pairs(frames) do Update(f) end
        BuildPanel()
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- Bartender ordnet das Mikromenue erst nach dem Login an: kurz warten
        C_Timer.After(1, ApplyMicroSkin)
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- Kampf beginnt: im Handler ist noch kein Lockdown aktiv, also echte Anzeige wiederherstellen
        if S.unlocked or S.testMode then
            S.unlocked, S.testMode = false, false
            ApplyVisibility()
            if ns.panel then ns.panel.Refresh() end
            print("|cffffd200SlimFrames:|r Kampf - Test-/Verschiebemodus beendet.")
        end
        UpdatePlayerVisibility(frames.player, true); UpdatePlayerVisibility(frames.pet, true)
        if frames.player and not S.testMode then ShowCombatDot(frames.player, true) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if S.pendingApply then ApplyAll() end
        HideBlizzard()
        UpdatePlayerVisibility(frames.player, false); UpdatePlayerVisibility(frames.pet, false)
        if frames.player and not S.testMode then ShowCombatDot(frames.player, false) end
        if frames.target and not S.testMode then UpdateThreat(frames.target) end
        if S.blockCapsPending then LayoutBlockCaps() end
        if S.microPending then S.microPending = false; ApplyMicroSkin() end
    elseif event == "PLAYER_TARGET_CHANGED" then
        UpdatePlayerVisibility(frames.player, InCombatLockdown()); UpdatePlayerVisibility(frames.pet, InCombatLockdown())
    elseif event == "PLAYER_UPDATE_RESTING" then
        if frames.player and not S.testMode then ShowCombatDot(frames.player, UnitAffectingCombat("player")) end
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PARTY_LEADER_CHANGED" then
        if event == "GROUP_ROSTER_UPDATE" then LayoutBlockCaps() end -- Klammer waechst/schrumpft mit der Gruppengroesse
        if not S.testMode then -- Krone: Leiterwechsel, Gruppe beigetreten/verlassen
            for _, f in pairs(frames) do if f.leader then UpdateLeaderIcon(f) end end
        end
    elseif event == "UNIT_FACTION" or event == "PLAYER_FLAGS_CHANGED" then
        if frames.player and frames.player.pvp and not S.testMode then PvP.Update(frames.player) end
    end
end)

SLASH_SLIMFRAMES1 = "/slim"
SLASH_SLIMFRAMES2 = "/slimframes"
SlashCmdList["SLIMFRAMES"] = function(msg)
    msg = (msg or ""):lower()
    if msg == "reset" then
        DB.pos = {}; ApplyAll()
    elseif msg == "dots" then
        DebugDots()
    elseif msg == "test" then
        SetTestMode(not S.testMode)
        if ns.panel then ns.panel.Refresh() end
    elseif ns.panel then
        ns.panel:SetShown(not ns.panel:IsShown())
    end
end
