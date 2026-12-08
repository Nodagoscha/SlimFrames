-- SlimFrames: Spiegeln, Groesse und Position der Frames
--   ApplyMirror(f): Fuellrichtung, Texte, Klassen-Icon, Markierungen, Testbalken, Combopunkte (PlaceCombo) je nach Seite
--   ApplyLayout(f): Groesse, Balken-Lage/-Texturen, Position; ApplyAll: alle Frames (nicht im Kampf)
--   CreateAuraBars(f): Aura-Balken anlegen (My-DoTs am Target, Klassenleiste am Player)

local ADDON, ns = ...
local S = ns.state
local DB, frames, FrameWidth, HP_H, LAYOUT, PARTY_GAP, PP_H = ns.DB, ns.frames, ns.FrameWidth, ns.HP_H, ns.LAYOUT, ns.PARTY_GAP, ns.PP_H -- Core.lua
local CAP_INSET, CapStyle, RolePath, ShadeBarBg = ns.CAP_INSET, ns.CapStyle, ns.RolePath, ns.ShadeBarBg -- Media.lua
local PlaceMarkers = ns.PlaceMarkers -- Markers.lua
local AnchorCastGlint = ns.AnchorCastGlint -- Bars.lua
local CreateNativeDots, CreateTestDots, LayoutNativeDots, PlaceTestDots = ns.CreateNativeDots, ns.CreateTestDots, ns.LayoutNativeDots, ns.PlaceTestDots -- Dots.lua

------------------------------------------------------------------------
-- Spiegeln (Option): Frames auf der rechten Bildschirmhaelfte laufen von rechts nach links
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

-- Combopunkte (ComboPoints.lua) unter dem Frame, innerhalb der Klammer-Enden: Segmente im
-- 1-px-Rand mit 1 px Fuge; gespiegelt liegt Punkt 1 rechts
local function PlaceCombo(f, m)
    local c, n = f.combo, #f.combo.segs
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", f, "BOTTOMLEFT", CAP_INSET, -2)
    c:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", -CAP_INSET, -2)
    local w = (FrameWidth(f.key) - 2 * CAP_INSET - 2 - (n - 1)) / n
    for i, s in ipairs(c.segs) do
        s:ClearAllPoints()
        s:SetWidth(w)
        local x = 1 + (i - 1) * (w + 1)
        if m then s:SetPoint("TOPRIGHT", c, "TOPRIGHT", -x, -1) else s:SetPoint("TOPLEFT", c, "TOPLEFT", x, -1) end
    end
end

local function ApplyMirror(f)
    local m = IsMirrored(f)
    f.mirrored = m
    f.hp:SetReverseFill(m)
    f.pp:SetReverseFill(m)
    if f.threat then f.threat:SetReverseFill(m) end
    if f.combo then PlaceCombo(f, m) end
    if f.cast then
        f.cast:SetReverseFill(m)
        if f.cast.isGlint then
            AnchorCastGlint(f, m)
        else
            -- Zauberbalken unter dem Frame (bzw. unter den sichtbaren Combopunkten), innerhalb der Klammer-Enden
            local top = f.combo and f.combo:IsShown() and f.combo or f
            local inset = top == f and CAP_INSET or 0
            f.cast:ClearAllPoints()
            f.cast:SetPoint("TOPLEFT", top, "BOTTOMLEFT", inset, -2)
            f.cast:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT", -inset, -2)
        end
    end
    -- HP-Text und Name auf gegenueberliegenden Seiten, senkrecht mittig in der Kehle (f.textY)
    local ty = f.textY or 0
    f.hpText:ClearAllPoints()
    if m then f.hpText:SetPoint("LEFT", 4, ty) else f.hpText:SetPoint("RIGHT", -4, ty) end
    local gap = f.hpText:IsShown() and 40 or 4 -- Platz fuer den HP-Text freihalten
    f.name:ClearAllPoints()
    if m then
        f.name:SetPoint("RIGHT", -4, ty); f.name:SetPoint("LEFT", gap, ty); f.name:SetJustifyH("RIGHT")
    else
        f.name:SetPoint("LEFT", 4, ty); f.name:SetPoint("RIGHT", -gap, ty); f.name:SetJustifyH("LEFT")
    end
    -- Klassen-Icon aussen neben der Klammer
    local out = CapStyle().out
    f.classIcon:ClearAllPoints()
    if m then
        f.classIcon:SetPoint("LEFT", f, "RIGHT", 2 + out, 0)
    else
        f.classIcon:SetPoint("RIGHT", f, "LEFT", -2 - out, 0)
    end
    PlaceMarkers(f, m, OnRightHalf(f))
    if f.dots then PlaceTestDots(f, m) end
end

local function ApplyMirrorAll()
    for _, f in pairs(frames) do ApplyMirror(f) end
end

-- Aura-Balken anlegen (Felder f.dot* vorher setzen, siehe Dots.lua). Erst aufrufen, wenn der
-- Frame positioniert ist: die Spiegelung haengt von der Position ab und ist danach fest.
local function CreateAuraBars(f, testCount)
    CreateTestDots(f, testCount)
    f.dotMirrored = IsMirrored(f)
    CreateNativeDots(f)
    ApplyMirror(f)
end

------------------------------------------------------------------------
-- Groesse und Position. Balken von oben: [oberer Balken PP_H] Health HP_H, Mana PP_H,
-- ohne Fugen, im 1-px-Rand. Oberer Balken = Klassenleiste (Player) bzw. Bedrohung (Target).
------------------------------------------------------------------------
-- Health-Textur: mit oberem Balken die Kehle, ohne eine Kehle mit eigener oberer Schneide.
-- SetStatusBarTexture setzt die Farbe zurueck, deshalb danach Update (neu einfaerben).
local function ApplyFrameTextures(f, hasTop)
    local hpRole = hasTop and "hp" or "hpEdge"
    if f.hpRole == hpRole then return end
    f.hpRole = hpRole
    f.hp:SetStatusBarTexture(RolePath(hpRole))
    f.hp.bg.slimRole = hpRole
    ShadeBarBg(f.hp.bg)
    f.pp:SetStatusBarTexture(RolePath("pp"))
    if f.threat then f.threat:SetStatusBarTexture(RolePath("top")) end
    ns.Update(f)
end

local function ApplyLayout(f)
    local cfg = LAYOUT[f.key]
    f:SetScale(DB.scale)
    local hasTop = f.hasTopBar or f.threat ~= nil
    f.topExtra = hasTop and PP_H or 0
    f.hp:ClearAllPoints()
    f.hp:SetPoint("TOPLEFT", 1, -1 - f.topExtra)
    f.hp:SetPoint("TOPRIGHT", -1, -1 - f.topExtra)
    f.pp:ClearAllPoints()
    f.pp:SetPoint("TOPLEFT", f.hp, "BOTTOMLEFT")
    f.pp:SetPoint("TOPRIGHT", f.hp, "BOTTOMRIGHT")
    ApplyFrameTextures(f, hasTop)
    -- ohne oberen Balken liegt die sichtbare Kehle PP_H/2 tiefer (eigene obere Schneide)
    f.textY = hasTop and 0 or -PP_H / 2
    f:SetSize(FrameWidth(f.key), HP_H + PP_H + 2 + f.topExtra)
    f:ClearAllPoints()
    if cfg.below then
        f:SetPoint("TOPLEFT", frames[cfg.below], "BOTTOMLEFT", 0, -PARTY_GAP)
        return
    end
    if cfg.above then -- ich selbst (party0) ueber party1
        f:SetPoint("BOTTOMLEFT", frames[cfg.above], "TOPLEFT", 0, PARTY_GAP)
        return
    end
    local p = DB.pos[f.key] or cfg.pos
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
ns.ApplyMirror = ApplyMirror
ns.ApplyMirrorAll = ApplyMirrorAll
ns.CreateAuraBars = CreateAuraBars
ns.ApplyAll = ApplyAll
