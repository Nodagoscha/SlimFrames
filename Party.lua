-- SlimFrames: Gemeinsame Klammer um den Gruppenblock

local ADDON, ns = ...
local S = ns.state
local frames = ns.frames -- Core.lua
local CapStyle, MEDIA = ns.CapStyle, ns.MEDIA -- Media.lua

------------------------------------------------------------------------
-- Gemeinsame Klammer um den Gruppenblock (party1 .. letztes Mitglied).
-- Jede Seite besteht aus drei Stuecken derselben Textur: oberes Ende, gerades
-- Mittelstueck (wird gestreckt) und unteres Ende. So passt eine Textur fuer
-- 1 bis 4 Mitglieder, ohne dass Knicke/Rauten verzerren.
------------------------------------------------------------------------
local blockCaps

local function CreateBlockCaps()
    local p1 = frames.party1
    if not p1 then return end
    -- Kind von party1: verschwindet mit dem Block, wenn keine Gruppe da ist
    blockCaps = CreateFrame("Frame", nil, p1)
    blockCaps:SetAllPoints(p1)
    blockCaps:SetFrameLevel(p1:GetFrameLevel() + 6)
    for _, side in ipairs({ "L", "R" }) do
        local parts = {}
        for _, part in ipairs({ "top", "mid", "bot" }) do
            parts[part] = blockCaps:CreateTexture(nil, "OVERLAY")
        end
        blockCaps[side] = parts
    end
end

-- Anzahl sichtbarer Gruppenframes (Test- und Verschiebemodus: alle 4)
local function PartyCount()
    if S.testMode or S.unlocked then return 4 end
    local n = GetNumSubgroupMembers and GetNumSubgroupMembers() or 0
    return math.max(1, math.min(4, n))
end


local function LayoutBlockCaps()
    if not blockCaps then return end
    -- im Kampf nichts an Gruppenframes verankern; nach dem Kampf nachholen
    if InCombatLockdown() then S.blockCapsPending = true return end
    S.blockCapsPending = false
    local s = CapStyle()
    blockCaps:SetShown(s.tex ~= nil)
    if not s.tex then return end
    local first, last = frames.party1, frames["party" .. PartyCount()]
    -- Hoehe der Enden wie bei einer Einzelklammer (gleiche Skalierung der Textur)
    local capH = first:GetHeight() + 2 * s.over
    local endH = capH * s.slice
    for _, side in ipairs({ "L", "R" }) do
        local p = blockCaps[side]
        local tex = MEDIA .. ((side == "R" and s.texR) or s.tex)
        -- x-Koordinaten der Textur: rechts ohne eigene Textur gespiegelt
        local x1, x2 = 0, 1
        if side == "R" and not s.texR then x1, x2 = 1, 0 end
        for _, part in pairs(p) do
            part:SetTexture(tex)
            part:SetWidth(s.w)
            part:ClearAllPoints()
        end
        p.top:SetTexCoord(x1, x2, 0, s.slice)
        p.mid:SetTexCoord(x1, x2, s.slice, 1 - s.slice)
        p.bot:SetTexCoord(x1, x2, 1 - s.slice, 1)
        p.top:SetHeight(endH)
        p.bot:SetHeight(endH)
        if side == "L" then
            p.top:SetPoint("TOPLEFT", first, "TOPLEFT", -s.out, s.over)
            p.bot:SetPoint("BOTTOMLEFT", last, "BOTTOMLEFT", -s.out, -s.over)
        else
            p.top:SetPoint("TOPRIGHT", first, "TOPRIGHT", s.out, s.over)
            p.bot:SetPoint("BOTTOMRIGHT", last, "BOTTOMRIGHT", s.out, -s.over)
        end
        p.mid:SetPoint("TOPLEFT", p.top, "BOTTOMLEFT")
        p.mid:SetPoint("BOTTOMRIGHT", p.bot, "TOPRIGHT")
    end
end

-- fuer die anderen Dateien
ns.CreateBlockCaps = CreateBlockCaps
ns.LayoutBlockCaps = LayoutBlockCaps
