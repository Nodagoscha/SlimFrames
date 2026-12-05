-- SlimFrames: Verschiebemodus
--   CreateMover(f): blauer Ziehgriff ueber dem Frame (nur sichtbar bei "Frames verschieben"),
--   Linksziehen verschiebt, Rechtsklick oeffnet das Kontextmenue (Config.lua).
--   Ziehen rastet an der Bildschirmmitte ein (wie Bartender); Gruppenframes bewegen sich als Block
--   (MoveRoot = party1) und rasten mit der Mitte des ganzen Blocks ein.
--   CenterFrame, ResetFramePosition fuer das Kontextmenue. Positionen: DB.pos[unit].

local ADDON, ns = ...
local DB, FONT, frames = ns.DB, ns.FONT, ns.frames -- Core.lua
local ApplyAll, ApplyMirrorAll = ns.ApplyAll, ns.ApplyMirrorAll -- Layout.lua

local SNAP_DIST = 12 -- Bildschirmpixel (UIParent), ab denen eingerastet wird
local guideV, guideH -- gelbe Hilfslinien, beim ersten Einrasten angelegt

-- Gruppenframes werden als Block behandelt; party1 traegt die Position
local function MoveRoot(f)
    return f.key:find("^party") and frames.party1 or f
end

-- Aussenkanten des Blocks (Frame bzw. party0..party4) und Mitte von root; nil, solange unplatziert
local function BlockRect(root)
    local last = root == frames.party1 and frames.party4 or root
    local top = root == frames.party1 and frames.party0 or root -- ich selbst ueber party1
    local l, r, t, b = root:GetLeft(), root:GetRight(), top:GetTop(), last:GetBottom()
    local cx, cy = root:GetCenter()
    if not (l and r and t and b and cx and cy) then return nil end
    return l, r, t, b, cx, cy
end

local function Guide(vertical, parent)
    local t = parent:CreateTexture(nil, "OVERLAY")
    t:SetColorTexture(1, 0.82, 0, 0.8)
    if vertical then
        t:SetWidth(1); t:SetPoint("TOP"); t:SetPoint("BOTTOM")
    else
        t:SetHeight(1); t:SetPoint("LEFT"); t:SetPoint("RIGHT")
    end
    return t
end

local function ShowGuides(v, h)
    if not guideV then
        -- eigener Rahmen ueber allem, damit die Linien nicht hinter Frames verschwinden
        local holder = CreateFrame("Frame", nil, UIParent)
        holder:SetAllPoints(); holder:SetFrameStrata("TOOLTIP")
        guideV, guideH = Guide(true, holder), Guide(false, holder)
    end
    guideV:SetShown(v); guideH:SetShown(h)
end

-- Eigenes Ziehen statt StartMoving, damit der Frame schon waehrend der Bewegung einrastet.
-- mover.drag: root, ox/oy = Abstand Cursor -> Mitte, bx/by = Blockmitte relativ zur root-Mitte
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
    local l, r, t, b, cx, cy = BlockRect(root)
    if not l then return end
    local s = root:GetEffectiveScale()
    local mx, my = GetCursorPosition()
    mover.drag = { root = root, ox = cx - mx / s, oy = cy - my / s, bx = (l + r) / 2 - cx, by = (t + b) / 2 - cy }
    mover:SetScript("OnUpdate", DragUpdate)
end

local function DragStop(mover)
    local d = mover.drag
    mover:SetScript("OnUpdate", nil)
    mover.drag = nil
    ShowGuides(false, false)
    if not (d and d.x) then return end
    DB.pos[d.root.key] = { "CENTER", "BOTTOMLEFT", d.x, d.y }
    ApplyMirrorAll()
end

local function CreateMover(f)
    local mv = CreateFrame("Frame", nil, UIParent)
    mv:SetAllPoints(f)
    mv:SetFrameStrata("DIALOG")
    mv:EnableMouse(true)
    mv:RegisterForDrag("LeftButton")
    local tex = mv:CreateTexture(nil, "OVERLAY")
    tex:SetAllPoints()
    tex:SetColorTexture(0.2, 0.5, 1, 0.45)
    local label = mv:CreateFontString(nil, "OVERLAY")
    label:SetFont(FONT, 11, "")
    label:SetShadowOffset(1, -1)
    label:SetPoint("CENTER")
    label:SetText(f.key)
    mv:SetScript("OnDragStart", function(self) DragStart(self, MoveRoot(f)) end)
    mv:SetScript("OnDragStop", DragStop)
    mv:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and ns.OpenFrameMenu then ns.OpenFrameMenu(f) end
    end)
    mv:Hide()
    f.mover = mv
end

-- Frame (bzw. Gruppenblock) horizontal und/oder vertikal auf die Bildschirmmitte setzen
local function CenterFrame(f, horizontal, vertical)
    if InCombatLockdown() then return end
    local root = MoveRoot(f)
    local l, r, t, b, rx, ry = BlockRect(root)
    if not l then return end
    -- Bildschirmmitte in den Koordinaten des Frames (Skalierung beachten)
    local s = UIParent:GetEffectiveScale() / root:GetEffectiveScale()
    local sx, sy = UIParent:GetCenter()
    if horizontal then rx = rx + (sx * s - (l + r) / 2) end
    if vertical then ry = ry + (sy * s - (t + b) / 2) end
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "BOTTOMLEFT", rx, ry)
    DB.pos[root.key] = { "CENTER", "BOTTOMLEFT", rx, ry }
    ApplyMirrorAll()
end

local function ResetFramePosition(f)
    if InCombatLockdown() then return end
    DB.pos[MoveRoot(f).key] = nil
    ApplyAll()
end

-- alle Positionen auf den Standard (Knopf im Fenster, /slim reset); im Kampf holt ApplyAll es nach
local function ResetAllPositions()
    wipe(DB.pos)
    ApplyAll()
end

-- fuer die anderen Dateien
ns.MoveRoot = MoveRoot
ns.CreateMover = CreateMover
ns.CenterFrame = CenterFrame
ns.ResetFramePosition = ResetFramePosition
ns.ResetAllPositions = ResetAllPositions
