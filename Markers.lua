-- SlimFrames: Markierungen: Zufriedenheit/Kampf-Punkt, Zielmarkierung, Gruppenleiter-Krone, PvP-Wappen

local ADDON, ns = ...
local UpdatePlayerVisibility = ns.UpdatePlayerVisibility -- Core.lua
local CapStyle, MEDIA = ns.CapStyle, ns.MEDIA -- Media.lua

------------------------------------------------------------------------
-- Zufriedenheit des Jaeger-Begleiters (WoW Forever: C_PetInfo.GetPetHappiness).
-- Runder Punkt mittig auf der rechten Klammer des Pet-Frames (gespiegelt: links).
------------------------------------------------------------------------
local HAPPINESS = {
    [1] = { label = "Ungluecklich", dmg = 75,  color = { 0.90, 0.15, 0.12 } },
    [2] = { label = "Zufrieden",    dmg = 100, color = { 0.95, 0.80, 0.15 } },
    [3] = { label = "Gluecklich",   dmg = 125, color = { 0.18, 0.68, 0.24 } },
}
------------------------------------------------------------------------
-- Zielmarkierung (Totenkopf, Kreuz, ...) am Target-Frame. Der Index kann im Kampf
-- geheim sein; SetRaidTargetIconTexture nimmt ihn trotzdem an (wie Blizzard/MSUF).
------------------------------------------------------------------------
local RAID_ICON_SIZE = 18
local RAID_ICON_TEX = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"

local function CreateRaidIcon(f)
    local t = f.caps:CreateTexture(nil, "OVERLAY") -- ueber Balken und Klammer
    t:SetSize(RAID_ICON_SIZE, RAID_ICON_SIZE)
    t:SetTexture(RAID_ICON_TEX)
    t:Hide()
    f.raidIcon = t
end

local function ShowRaidIcon(f, index)
    local t = f.raidIcon
    if index == nil then t:Hide() return end
    SetRaidTargetIconTexture(t, index)
    t:Show()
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

-- Gruppenleiter: Krone auf der oberen Kante des Frames, auf der Namensseite (ApplyMirror)
local LEADER_TEX, LEADER_SIZE = "Interface\\GroupFrame\\UI-Group-LeaderIcon", 12

local function CreateLeaderIcon(f)
    local t = f.caps:CreateTexture(nil, "OVERLAY") -- ueber Balken und Klammer
    t:SetSize(LEADER_SIZE, LEADER_SIZE)
    t:SetTexture(LEADER_TEX)
    t:Hide()
    f.leader = t
end

local function UpdateLeaderIcon(f)
    local ok = UnitExists(f.unit) and UnitIsGroupLeader and UnitIsGroupLeader(f.unit)
    if issecretvalue and issecretvalue(ok) then f.leader:Hide() return end
    f.leader:SetShown(ok and true or false)
end

-- PvP-Markierung (nur Player): Fraktionswappen auf der oberen Kante, gegenueber der Krone.
-- Frei-fuer-alle hat Vorrang vor der normalen Markierung.
local PvP = { SIZE = 18 }
PvP.TEX = {
    FFA      = "Interface\\TargetingFrame\\UI-PVP-FFA",
    Horde    = "Interface\\TargetingFrame\\UI-PVP-Horde",
    Alliance = "Interface\\TargetingFrame\\UI-PVP-Alliance",
}

function PvP.Create(f)
    local t = f.caps:CreateTexture(nil, "OVERLAY")
    t:SetSize(PvP.SIZE, PvP.SIZE)
    t:SetTexCoord(0, 0.625, 0, 0.625) -- Wappen sitzt oben links in der 64er-Textur
    t:Hide()
    f.pvp = t
end

function PvP.Show(f, kind)
    local tex = kind and PvP.TEX[kind]
    if not tex then f.pvp:Hide() return end
    f.pvp:SetTexture(tex)
    f.pvp:Show()
end

function PvP.Update(f)
    local ffa, pvp = UnitIsPVPFreeForAll(f.unit), UnitIsPVP(f.unit)
    if issecretvalue and (issecretvalue(ffa) or issecretvalue(pvp)) then f.pvp:Hide() return end
    local kind
    if ffa then
        kind = "FFA"
    elseif pvp then
        kind = UnitFactionGroup(f.unit)
        if kind ~= "Horde" and kind ~= "Alliance" then kind = "FFA" end -- z.B. neutraler Pandaren
    end
    PvP.Show(f, kind)
end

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

-- Mitte des Punkts = Mitte der Klammerstange (mid: Abstand von der Frame-Kante nach aussen)
local function PlaceHappiness(f)
    local mid = CapStyle().mid or 0
    -- Ungerade Stangenbreite (Mitte auf halbem Pixel) braucht einen ungeraden Punkt,
    -- sonst landet er auf halben Pixeln und wird um 1 px verschoben gezeichnet
    local size = (mid % 1 ~= 0) and HAPPY_SIZE + 1 or HAPPY_SIZE
    f.happy:SetSize(size, size)
    f.happy:ClearAllPoints()
    if f.mirrored then
        f.happy:SetPoint("CENTER", f, "LEFT", -mid, 0)
    else
        f.happy:SetPoint("CENTER", f, "RIGHT", mid, 0)
    end
end

local function ShowHappiness(f, h)
    local d = h and HAPPINESS[h]
    if not d then f.happy:Hide() return end
    f.happy.tip = { d.label, d.dmg .. " % Schaden", d.color }
    f.happy.gem:SetVertexColor(d.color[1], d.color[2], d.color[3])
    f.happy:Show()
end

-- Status-Markierung am Player-Frame: derselbe Punkt, rot im Kampf ("ungluecklich"),
-- gruen beim Erholen (Gasthaus/Hauptstadt). Kampf hat Vorrang.
local function ShowCombatDot(f, inCombat)
    local c, label
    if inCombat then
        c, label = HAPPINESS[1].color, "Im Kampf"
    elseif IsResting and IsResting() then
        c, label = HAPPINESS[3].color, "Erholung"
    else
        f.happy:Hide() return
    end
    f.happy.tip = { label, nil, c }
    f.happy.gem:SetVertexColor(c[1], c[2], c[3])
    f.happy:Show()
end

local function CreateHappiness(f)
    local p = CreateFrame("Frame", nil, f)
    p:SetSize(HAPPY_SIZE, HAPPY_SIZE)
    p:SetFrameLevel(f:GetFrameLevel() + 7) -- ueber der Klammer
    p.gem = p:CreateTexture(nil, "ARTWORK")
    p.gem:SetPoint("TOPLEFT", 1, -1); p.gem:SetPoint("BOTTOMRIGHT", -1, 1)
    p.gem:SetTexture(MEDIA .. "PunktStein")
    -- Rand: derselbe gewoelbte Stein 1 px groesser dahinter, silbern eingefaerbt
    p.rim = p:CreateTexture(nil, "BORDER")
    p.rim:SetAllPoints(); p.rim:SetTexture(MEDIA .. "PunktStein")
    p.rim:SetVertexColor(0.85, 0.87, 0.92)
    p:EnableMouse(true)
    -- Hover zaehlt fuer das Einblenden des Pet-Frames mit
    p:SetScript("OnEnter", function(self)
        f.hover = true
        UpdatePlayerVisibility(f, InCombatLockdown())
        local tip = self.tip
        if not tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(tip[1], tip[3][1], tip[3][2], tip[3][3])
        if tip[2] then GameTooltip:AddLine(tip[2], 1, 1, 1) end
        GameTooltip:Show()
    end)
    p:SetScript("OnLeave", function()
        f.hover = false
        UpdatePlayerVisibility(f, InCombatLockdown())
        GameTooltip:Hide()
    end)
    p:Hide()
    f.happy = p
end

-- fuer die anderen Dateien
ns.PvP = PvP
ns.ShowCombatDot = ShowCombatDot
ns.UpdateLeaderIcon = UpdateLeaderIcon
ns.PlaceHappiness = PlaceHappiness
ns.CreateHappiness = CreateHappiness
ns.CreateLeaderIcon = CreateLeaderIcon
ns.CreateRaidIcon = CreateRaidIcon
ns.PetHappiness = PetHappiness
ns.ShowHappiness = ShowHappiness
ns.ShowRaidIcon = ShowRaidIcon
ns.UpdateRaidIcon = UpdateRaidIcon
