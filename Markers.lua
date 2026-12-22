-- SlimFrames: Markierungen am Frame
--   Status-Punkt (f.happy) auf der rechten Klammer: Pet = Zufriedenheit, Player = Kampf/Erholung;
--   Gruppe (party1-4): rot = ausser Reichweite
--   Symbole auf f.caps (ueber Balken und Klammer): Zielmarkierung (Target), Krone (Player/Gruppe),
--   PvP-Wappen (Player). PlaceMarkers setzt alle Positionen (aufgerufen von ApplyMirror).

local ADDON, ns = ...
local FADING, UpdatePlayerVisibility = ns.FADING, ns.UpdatePlayerVisibility -- Core.lua
local CapStyle, MEDIA = ns.CapStyle, ns.MEDIA -- Media.lua

-- Symbol-Textur auf f.caps anlegen, versteckt
local function CreateIcon(f, size, tex)
    local t = f.caps:CreateTexture(nil, "OVERLAY")
    t:SetSize(size, size)
    if tex then t:SetTexture(tex) end
    t:Hide()
    return t
end

------------------------------------------------------------------------
-- Zielmarkierung (Totenkopf, Kreuz, ...) am Target-Frame. Der Index kann im Kampf
-- geheim sein; SetRaidTargetIconTexture nimmt ihn trotzdem an (wie Blizzard/MSUF).
------------------------------------------------------------------------
local function CreateRaidIcon(f)
    f.raidIcon = CreateIcon(f, 18, "Interface\\TargetingFrame\\UI-RaidTargetingIcons")
end

local function ShowRaidIcon(f, index)
    if index == nil then f.raidIcon:Hide() return end
    SetRaidTargetIconTexture(f.raidIcon, index)
    f.raidIcon:Show()
end

local function UpdateRaidIcon(f)
    if not UnitExists(f.unit) then f.raidIcon:Hide() return end
    local index = GetRaidTargetIndex(f.unit)
    if issecretvalue and issecretvalue(index) then
        SetRaidTargetIconTexture(f.raidIcon, index) -- geheimer Index: nicht pruefbar, wie MSUF anzeigen
        f.raidIcon:Show()
        return
    end
    ShowRaidIcon(f, index)
end

------------------------------------------------------------------------
-- Gruppenleiter: Krone auf der oberen Kante, auf der Namensseite
------------------------------------------------------------------------
local function CreateLeaderIcon(f)
    f.leader = CreateIcon(f, 12, "Interface\\GroupFrame\\UI-Group-LeaderIcon")
end

local function UpdateLeaderIcon(f)
    local ok = UnitExists(f.unit) and UnitIsGroupLeader and UnitIsGroupLeader(f.unit)
    if issecretvalue and issecretvalue(ok) then f.leader:Hide() return end
    f.leader:SetShown(ok and true or false)
end

------------------------------------------------------------------------
-- PvP-Markierung (nur Player): Fraktionswappen auf der oberen Kante, gegenueber der Krone.
-- Frei-fuer-alle hat Vorrang vor der normalen Markierung.
------------------------------------------------------------------------
local PVP_TEX = {
    FFA      = "Interface\\TargetingFrame\\UI-PVP-FFA",
    Horde    = "Interface\\TargetingFrame\\UI-PVP-Horde",
    Alliance = "Interface\\TargetingFrame\\UI-PVP-Alliance",
}

local function CreatePvPIcon(f)
    f.pvp = CreateIcon(f, 18)
    f.pvp:SetTexCoord(0, 0.625, 0, 0.625) -- Wappen sitzt oben links in der 64er-Textur
end

-- kind: "FFA", "Horde", "Alliance" oder nil (nicht geflaggt)
local function ShowPvPIcon(f, kind)
    local tex = kind and PVP_TEX[kind]
    if not tex then f.pvp:Hide() return end
    f.pvp:SetTexture(tex)
    f.pvp:Show()
end

local function UpdatePvPIcon(f)
    local ffa, pvp = UnitIsPVPFreeForAll(f.unit), UnitIsPVP(f.unit)
    if issecretvalue and (issecretvalue(ffa) or issecretvalue(pvp)) then f.pvp:Hide() return end
    local kind
    if ffa then
        kind = "FFA"
    elseif pvp then
        kind = UnitFactionGroup(f.unit)
        if not PVP_TEX[kind] then kind = "FFA" end -- z.B. neutraler Pandaren
    end
    ShowPvPIcon(f, kind)
end

------------------------------------------------------------------------
-- Status-Punkt: runder Stein mittig auf der rechten Klammer (gespiegelt: links), mit Tooltip.
-- Pet: Zufriedenheit des Jaeger-Begleiters (WoW Forever: C_PetInfo.GetPetHappiness).
-- Player: rot im Kampf, gruen beim Erholen (Gasthaus/Hauptstadt); Kampf hat Vorrang.
------------------------------------------------------------------------
local HAPPINESS = {
    [1] = { label = "Ungluecklich", dmg = 75,  color = { 0.90, 0.15, 0.12 } },
    [2] = { label = "Zufrieden",    dmg = 100, color = { 0.95, 0.80, 0.15 } },
    [3] = { label = "Gluecklich",   dmg = 125, color = { 0.18, 0.68, 0.24 } },
}
local HAPPY_SIZE = 8 -- inkl. 1 px Rand je Seite
local GetPetHappinessAPI = (C_PetInfo and C_PetInfo.GetPetHappiness) or GetPetHappiness

-- 1..3 oder nil (kein Jaeger-Pet, API fehlt, Wert geheim)
local function PetHappiness()
    if not GetPetHappinessAPI or not UnitExists("pet") then return nil end
    local ok, h = pcall(GetPetHappinessAPI)
    if not ok or (issecretvalue and issecretvalue(h)) then return nil end
    h = tonumber(h)
    if not h or not HAPPINESS[h] then return nil end
    if HasPetUI then
        local _, isHunterPet = HasPetUI()
        if isHunterPet == false then return nil end
    end
    return h
end

-- Punkt zeigen: label = Tooltip-Titel, line = zweite Zeile (oder nil), c = Farbe
local function PaintDot(f, label, line, c)
    f.happy.tip = { label, line, c }
    f.happy.gem:SetVertexColor(c[1], c[2], c[3])
    f.happy:Show()
end

local function ShowHappiness(f, h)
    local d = h and HAPPINESS[h]
    if not d then f.happy:Hide() return end
    PaintDot(f, d.label, d.dmg .. " % Schaden", d.color)
end

local function ShowCombatDot(f, inCombat)
    if inCombat then
        PaintDot(f, "Im Kampf", nil, HAPPINESS[1].color)
    elseif IsResting and IsResting() then
        PaintDot(f, "Erholung", nil, HAPPINESS[3].color)
    else
        f.happy:Hide()
    end
end

-- Gruppe: rot, solange das Mitglied ausser Reichweite ist (UnitInRange, ca. 40 m).
-- UpdateRangeDot laeuft per OnUpdate (UnitFrame.lua).
local function ShowRangeDot(f, far)
    f.happy:SetAlpha(1)
    if far then PaintDot(f, "Ausser Reichweite", nil, HAPPINESS[1].color) else f.happy:Hide() end
end

local function UpdateRangeDot(f)
    if f.offline or not UnitExists(f.unit) then f.happy:Hide() return end -- offline: eigene Anzeige (Bars.lua)
    local ok, inRange = pcall(UnitInRange, f.unit)
    if not ok then f.happy:Hide() return end
    if issecretvalue and issecretvalue(inRange) then
        -- geheimer Wert (Midnight): nicht pruefbar, aber SetAlphaFromBoolean nimmt ihn an
        -- (wie Blizzards Gruppenframes): in Reichweite = unsichtbar, sonst sichtbar
        if not f.happy.SetAlphaFromBoolean then f.happy:Hide() return end
        PaintDot(f, "Ausser Reichweite", nil, HAPPINESS[1].color)
        f.happy:SetAlphaFromBoolean(inRange, 0, 1)
        return
    end
    ShowRangeDot(f, not inRange) -- "checked" nicht abfragen: manche Clients liefern dort immer false
end

local function CreateHappiness(f)
    local p = CreateFrame("Frame", nil, f)
    p:SetSize(HAPPY_SIZE, HAPPY_SIZE)
    -- ganz vorn: ueber Klammer (+5), Block-Klammer (+6), MdW-Markierung (+8), Heil-Marker (+10)
    p:SetFrameLevel(f:GetFrameLevel() + 20)
    p.gem = p:CreateTexture(nil, "ARTWORK")
    p.gem:SetPoint("TOPLEFT", 1, -1); p.gem:SetPoint("BOTTOMRIGHT", -1, 1)
    p.gem:SetTexture(MEDIA .. "PunktStein")
    -- Rand: derselbe gewoelbte Stein 1 px groesser dahinter, silbern eingefaerbt
    p.rim = p:CreateTexture(nil, "BORDER")
    p.rim:SetAllPoints(); p.rim:SetTexture(MEDIA .. "PunktStein")
    p.rim:SetVertexColor(0.85, 0.87, 0.92)
    p:EnableMouse(true)
    -- Hover zaehlt fuer das Einblenden von Player/Pet mit (Gruppe blendet nicht aus)
    p:SetScript("OnEnter", function(self)
        if FADING[f.key] then
            f.hover = true
            UpdatePlayerVisibility(f, InCombatLockdown())
        end
        local tip = self.tip
        if not tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(tip[1], tip[3][1], tip[3][2], tip[3][3])
        if tip[2] then GameTooltip:AddLine(tip[2], 1, 1, 1) end
        GameTooltip:Show()
    end)
    p:SetScript("OnLeave", function()
        if FADING[f.key] then
            f.hover = false
            UpdatePlayerVisibility(f, InCombatLockdown())
        end
        GameTooltip:Hide()
    end)
    p:Hide()
    f.happy = p
end

------------------------------------------------------------------------
-- Positionen (m = gespiegelt, onRight = Frame auf der rechten Bildschirmhaelfte)
------------------------------------------------------------------------
local function PlaceMarkers(f, m, onRight)
    local s = CapStyle()
    if f.happy then
        -- Mitte des Punkts = Mitte der Klammerstange. Ungerade Stangenbreite (Mitte auf halbem
        -- Pixel) braucht einen ungeraden Punkt, sonst wird er um 1 px verschoben gezeichnet.
        local mid = s.mid
        local size = (mid % 1 ~= 0) and HAPPY_SIZE + 1 or HAPPY_SIZE
        f.happy:SetSize(size, size)
        f.happy:ClearAllPoints()
        if m then
            f.happy:SetPoint("CENTER", f, "LEFT", -mid, 0)
        else
            f.happy:SetPoint("CENTER", f, "RIGHT", mid, 0)
        end
    end
    -- Zielmarkierung aussen neben der Klammer, von der Bildschirmmitte weg
    if f.raidIcon then
        f.raidIcon:ClearAllPoints()
        if onRight then
            f.raidIcon:SetPoint("LEFT", f, "RIGHT", s.out + 3, 0)
        else
            f.raidIcon:SetPoint("RIGHT", f, "LEFT", -s.out - 3, 0)
        end
    end
    -- Krone auf der oberen Kante auf der Namensseite, PvP-Wappen gegenueber
    local nameSide, otherSide = "TOPLEFT", "TOPRIGHT"
    if m then nameSide, otherSide = otherSide, nameSide end
    if f.leader then
        f.leader:ClearAllPoints()
        f.leader:SetPoint("CENTER", f, nameSide, nameSide == "TOPLEFT" and 14 or -14, 0)
    end
    if f.pvp then
        f.pvp:ClearAllPoints()
        f.pvp:SetPoint("CENTER", f, otherSide, otherSide == "TOPLEFT" and 14 or -14, 0)
    end
end

-- fuer die anderen Dateien
ns.CreateRaidIcon = CreateRaidIcon
ns.ShowRaidIcon = ShowRaidIcon
ns.UpdateRaidIcon = UpdateRaidIcon
ns.CreateLeaderIcon = CreateLeaderIcon
ns.UpdateLeaderIcon = UpdateLeaderIcon
ns.CreatePvPIcon = CreatePvPIcon
ns.ShowPvPIcon = ShowPvPIcon
ns.UpdatePvPIcon = UpdatePvPIcon
ns.PetHappiness = PetHappiness
ns.ShowHappiness = ShowHappiness
ns.ShowCombatDot = ShowCombatDot
ns.ShowRangeDot = ShowRangeDot
ns.UpdateRangeDot = UpdateRangeDot
ns.CreateHappiness = CreateHappiness
ns.PlaceMarkers = PlaceMarkers
