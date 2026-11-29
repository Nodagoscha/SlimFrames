-- SlimFrames: Verschiebemodus: Ziehen mit Einrasten an der Bildschirmmitte

local ADDON, ns = ...
local DB, frames = ns.DB, ns.frames -- Core.lua
local ApplyMirrorAll = ns.ApplyMirrorAll -- Layout.lua

------------------------------------------------------------------------
-- Ziehen im Verschiebemodus mit Einrasten an der Bildschirmmitte (wie Bartender).
-- Eigenes Ziehen statt StartMoving, damit der Frame schon waehrend der Bewegung einrastet.
-- Gruppenframes rasten mit der Mitte des ganzen Blocks ein.
------------------------------------------------------------------------
local SNAP_DIST = 12 -- Bildschirmpixel (UIParent), ab denen eingerastet wird
local guideV, guideH

local function Guide(vertical)
    local t = UIParent:CreateTexture(nil, "OVERLAY")
    t:SetColorTexture(1, 0.82, 0, 0.8)
    if vertical then
        t:SetWidth(1); t:SetPoint("TOP", UIParent, "TOP"); t:SetPoint("BOTTOM", UIParent, "BOTTOM")
    else
        t:SetHeight(1); t:SetPoint("LEFT", UIParent, "LEFT"); t:SetPoint("RIGHT", UIParent, "RIGHT")
    end
    t:Hide()
    return t
end

local function ShowGuides(v, h)
    if not guideV then
        -- eigener Rahmen ueber allem, damit die Linien nicht hinter Frames verschwinden
        local holder = CreateFrame("Frame", nil, UIParent)
        holder:SetAllPoints(); holder:SetFrameStrata("TOOLTIP")
        guideV = Guide(true); guideV:SetParent(holder)
        guideH = Guide(false); guideH:SetParent(holder)
    end
    guideV:SetShown(v); guideH:SetShown(h)
end

-- Mitte des Blocks (Frame bzw. party1..party4) relativ zur Mitte von root
local function BlockOffset(root)
    local last = root == frames.party1 and frames.party4 or root
    local l, r, t, b = root:GetLeft(), root:GetRight(), root:GetTop(), last:GetBottom()
    local cx, cy = root:GetCenter()
    if not (l and r and t and b and cx and cy) then return 0, 0 end
    return (l + r) / 2 - cx, (t + b) / 2 - cy
end

local function DragUpdate(mover)
    local d = mover.drag
    if not d or InCombatLockdown() then return end
    local root, s = d.root, d.root:GetEffectiveScale()
    local mx, my = GetCursorPosition()
    local nx, ny = mx / s + d.ox, my / s + d.oy
    -- Bildschirmmitte und Einrastabstand in den Koordinaten des Frames
    local us = UIParent:GetEffectiveScale() / s
    local sx, sy = UIParent:GetCenter()
    sx, sy = sx * us, sy * us
    local tol = SNAP_DIST * us
    local snapX = math.abs(nx + d.bx - sx) < tol
    local snapY = math.abs(ny + d.by - sy) < tol
    if snapX then nx = sx - d.bx end
    if snapY then ny = sy - d.by end
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "BOTTOMLEFT", nx, ny)
    d.x, d.y = nx, ny
    ShowGuides(snapX, snapY)
end

local function DragStart(mover, root)
    if InCombatLockdown() then return end
    local s = root:GetEffectiveScale()
    local mx, my = GetCursorPosition()
    local cx, cy = root:GetCenter()
    if not cx then return end
    local bx, by = BlockOffset(root)
    mover.drag = { root = root, ox = cx - mx / s, oy = cy - my / s, bx = bx, by = by }
    mover:SetScript("OnUpdate", DragUpdate)
end

local function DragStop(mover)
    local d = mover.drag
    mover:SetScript("OnUpdate", nil)
    mover.drag = nil
    ShowGuides(false, false)
    if not (d and d.x) then return end
    DB.pos = DB.pos or {}
    DB.pos[d.root.unit] = { "CENTER", "BOTTOMLEFT", d.x, d.y }
    ApplyMirrorAll()
end

-- fuer die anderen Dateien
ns.DragStart = DragStart
ns.DragStop = DragStop
