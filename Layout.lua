-- SlimFrames: Spiegeln, Groesse und Position der Frames

local ADDON, ns = ...
local S = ns.state
local DB, frames, FrameWidth, HP_H, LAYOUT, PARTY_GAP, PP_H = ns.DB, ns.frames, ns.FrameWidth, ns.HP_H, ns.LAYOUT, ns.PARTY_GAP, ns.PP_H -- Core.lua
local BarGap, BladeMode, CapInset, CapOffset, RolePath, ShadeBarBg = ns.BarGap, ns.BladeMode, ns.CapInset, ns.CapOffset, ns.RolePath, ns.ShadeBarBg -- Media.lua
local PlaceHappiness = ns.PlaceHappiness -- Markers.lua
local AnchorCastGlint = ns.AnchorCastGlint -- Bars.lua
local CreateNativeDots, CreateTestDots, DOT_GAP, DOT_H, LayoutNativeDots = ns.CreateNativeDots, ns.CreateTestDots, ns.DOT_GAP, ns.DOT_H, ns.LayoutNativeDots -- Dots.lua

------------------------------------------------------------------------
-- Spiegeln: Frames auf der rechten Bildschirmhaelfte laufen von rechts nach links
-- (Balken fuellen nach links, HP-Text links, Klassen-Icon rechts, DoT-Icons rechts)
------------------------------------------------------------------------
local function OnRightHalf(f)
    local x = f:GetCenter()
    if not x then return false end
    return x * f:GetEffectiveScale() > UIParent:GetWidth() * UIParent:GetEffectiveScale() / 2
end

local function IsMirrored(f)
    return DB.mirror and OnRightHalf(f) or false
end

local function ApplyMirror(f)
    local m = IsMirrored(f)
    f.mirrored = m
    f.hp:SetReverseFill(m)
    f.pp:SetReverseFill(m)
    local inset = CapInset()
    if f.cast and f.cast.isGlint then
        f.cast:SetReverseFill(m)
        AnchorCastGlint(f, m)
    elseif f.cast then
        f.cast:SetReverseFill(m)
        f.cast:ClearAllPoints()
        f.cast:SetPoint("TOPLEFT", f, "BOTTOMLEFT", inset, -2)
        f.cast:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", -inset, -2)
    end
    -- Texte mittig in der sichtbaren Kehle: hat die Health ihre eigene obere Schneide (Klinge ohne
    -- oberen Balken), liegt die Kehle PP_H/2 tiefer als die Mitte des Health-Balkens
    local ty = f.textY or 0
    f.hpText:ClearAllPoints()
    if m then f.hpText:SetPoint("LEFT", 4, ty) else f.hpText:SetPoint("RIGHT", -4, ty) end
    -- Name auf der anderen Seite als der HP-Text; Platz fuer den HP-Text freihalten
    local gap = f.hpText:IsShown() and 40 or 4
    f.name:ClearAllPoints()
    if m then
        f.name:SetPoint("RIGHT", -4, ty); f.name:SetPoint("LEFT", gap, ty); f.name:SetJustifyH("RIGHT")
    else
        f.name:SetPoint("LEFT", 4, ty); f.name:SetPoint("RIGHT", -gap, ty); f.name:SetJustifyH("LEFT")
    end
    f.classIcon:ClearAllPoints()
    if m then
        f.classIcon:SetPoint("LEFT", f, "RIGHT", 2 + CapOffset(), 0)
    else
        f.classIcon:SetPoint("RIGHT", f, "LEFT", -2 - CapOffset(), 0)
    end
    -- DoT-Stapel ueber dem Frame (die Bedrohung liegt im Frame ueber der Health).
    -- Alle Balken innerhalb der Klammer-Enden, Icon (nur DoTs) aussen davor (gespiegelt: dahinter).
    local function place(bar, slot)
        local y = DOT_GAP + slot * (DOT_H + DOT_GAP)
        bar:ClearAllPoints()
        bar:SetPoint("BOTTOMLEFT", f, "TOPLEFT", inset, y)
        bar:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -inset, y)
        if bar.icon then
            bar.icon:ClearAllPoints()
            if m then
                bar.icon:SetPoint("LEFT", bar, "RIGHT", DOT_GAP, 0)
            else
                bar.icon:SetPoint("RIGHT", bar, "LEFT", -DOT_GAP, 0)
            end
        end
        bar:SetReverseFill(m)
    end
    if f.threat then f.threat:SetReverseFill(m) end
    if f.happy then PlaceHappiness(f) end
    -- Zielmarkierung aussen neben der Klammer (von der Bildschirmmitte weg)
    if f.raidIcon then
        f.raidIcon:ClearAllPoints()
        if OnRightHalf(f) then
            f.raidIcon:SetPoint("LEFT", f, "RIGHT", CapOffset() + 3, 0)
        else
            f.raidIcon:SetPoint("RIGHT", f, "LEFT", -CapOffset() - 3, 0)
        end
    end
    -- Krone mittig auf der oberen Kante, auf der Seite des Namens
    if f.leader then
        f.leader:ClearAllPoints()
        if m then
            f.leader:SetPoint("CENTER", f, "TOPRIGHT", -14, 0)
        else
            f.leader:SetPoint("CENTER", f, "TOPLEFT", 14, 0)
        end
    end
    -- PvP-Wappen auf der oberen Kante, gegenueber der Krone
    if f.pvp then
        f.pvp:ClearAllPoints()
        if m then
            f.pvp:SetPoint("CENTER", f, "TOPLEFT", 14, 0)
        else
            f.pvp:SetPoint("CENTER", f, "TOPRIGHT", -14, 0)
        end
    end
    if f.dots and f.dotInline then
        for _, bar in ipairs(f.dots) do
            bar:ClearAllPoints()
            bar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
            bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
            bar:SetReverseFill(m)
        end
    elseif f.dots then
        for i, bar in ipairs(f.dots) do place(bar, i - 1) end
    end
end

local function ApplyMirrorAll()
    for _, f in pairs(frames) do ApplyMirror(f) end
end

-- Erst aufrufen, wenn der Target-Frame positioniert ist (Spiegelung haengt von der Position ab)
local function CreateDots(f)
    CreateTestDots(f)
    f.dotMirrored = IsMirrored(f)
    CreateNativeDots(f)
    ApplyMirror(f)
end

------------------------------------------------------------------------
-- Frames bauen
------------------------------------------------------------------------
-- Texturen von Health/Mana/oberem Balken nach Rolle (Klinge-Modus); nach einem Wechsel
-- neu einfaerben, weil SetStatusBarTexture die Farbe zuruecksetzt
local function ApplyFrameTextures(f, hasTop)
    local hpRole = hasTop and "hp" or "hpEdge"
    local hpTex, ppTex, topTex = RolePath(hpRole), RolePath("pp"), RolePath("top")
    if f.slimTex == hpTex .. ppTex .. topTex then return end
    f.slimTex = hpTex .. ppTex .. topTex
    f.hp:SetStatusBarTexture(hpTex)
    f.hp.bg.slimRole = hpRole
    ShadeBarBg(f.hp.bg)
    f.pp:SetStatusBarTexture(ppTex)
    if f.threat then f.threat:SetStatusBarTexture(topTex) end
    ns.Update(f)
end

local function ApplyLayout(f)
    local cfg = LAYOUT[f.unit]
    f:SetScale(DB.scale)
    -- Oberer Balken: Schamane/Jaeger immer, Target nur mit Bedrohungs-Option
    if f.threat then f.threatBg:SetShown(DB.threat) end
    local hasTop = f.hasTopBar or (f.threat ~= nil and DB.threat)
    local gap = BarGap()
    f.topExtra = hasTop and (PP_H + gap) or 0
    local top = -1 - f.topExtra
    f.hp:ClearAllPoints()
    f.hp:SetPoint("TOPLEFT", 1, top)
    f.hp:SetPoint("TOPRIGHT", -1, top)
    f.pp:ClearAllPoints()
    f.pp:SetPoint("TOPLEFT", f.hp, "BOTTOMLEFT", 0, -gap)
    f.pp:SetPoint("TOPRIGHT", f.hp, "BOTTOMRIGHT", 0, -gap)
    ApplyFrameTextures(f, hasTop)
    f.textY = (BladeMode() and not hasTop) and -PP_H / 2 or 0 -- Texte in die Mitte der Kehle (ApplyMirror)
    f:SetSize(FrameWidth(f.unit), HP_H + PP_H + 2 + gap + f.topExtra)
    f:ClearAllPoints()
    if cfg.below then
        f:SetPoint("TOPLEFT", frames[cfg.below], "BOTTOMLEFT", 0, -PARTY_GAP)
        return
    end
    local p = DB.pos and DB.pos[f.unit] or cfg.pos
    f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    if f.dotContainer then pcall(LayoutNativeDots, f) end
end

local function ApplyAll()
    if InCombatLockdown() then S.pendingApply = true return end
    S.pendingApply = false
    for _, f in pairs(frames) do ApplyLayout(f) end
    ApplyMirrorAll() -- erst wenn alle (auch party1 als Anker) positioniert sind
end

-- fuer die anderen Dateien
ns.ApplyAll = ApplyAll
ns.CreateDots = CreateDots
ns.ApplyMirrorAll = ApplyMirrorAll
ns.ApplyMirror = ApplyMirror
ns.IsMirrored = IsMirrored
