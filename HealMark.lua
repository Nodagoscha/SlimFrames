-- SlimFrames: Heil-Marker auf Player und Gruppe (Druide)
--   Kurze Striche wie an einem Lineal, von den Schneiden des Frames nach innen, bei Max-Leben
--   minus durchschnittlicher Heilung: steht das Leben links vom Strich, heilt der Zauber ohne
--   Ueberheilung.
--     oben (von der oberen Kante nach unten): Nachwachsen, fester (direkter) Anteil; daneben
--       4 px kuerzer: Direktheilung + HoT-Anteil
--     unten (von der unteren Kante nach oben): Heilende Beruehrung
--   Striche 1 px breit, silbern, mit 1 px dunkelgrauer Kontur
--   Rang: je Zauber der hoechste Rang, der in den Klick-Zaubern (Freund-Belegung) liegt; keiner = kein Strich.
--   Heilung: Mittel aus dem Zaubertext (Ersatz: Tabellen) + Bonusheilung x Koeffizient
--   (Heilende Beruehrung: Zauberzeit/3,5; Nachwachsen: 0,286 direkt + 0,7 HoT; Abzug fuer Raenge
--   unter Stufe 20). Talente zaehlen nicht. Bonusheilung secret (z.B. im Kampf): letzter lesbarer Wert.
--   Max-Leben ist secret, darum wird nichts verrechnet: je Zauber ein unsichtbarer Balken ueber dem
--   ganzen Frame (Max = UnitHealthMax, Wert = Heilung) fuellt vom vollen Ende her, an der Kante
--   seiner Fuellung haengt der Strich. Gespiegelte Frames: Hook auf f.hp:SetReverseFill.
--   Schlaegt ein Setzen fehl (z.B. beim Formwandeln), bleibt der Strich stehen; Fehler einmal im Chat.
--   Tooltip: bei Nachwachsen, Heilende Beruehrung, Verjuengung eine Zeile "HP/Mana" (Heilung wie oben,
--   Kosten aus GetSpellPowerCost), ueberall wo WoW den Zauber-Tooltip zeigt.
--   SetupHealMark() nach SetupClickCast, RefreshHealMark() ruft ClickCast.lua nach jeder Aenderung
--
-- Inhalt: Rang-Tabellen (HT, REGROWTH, REJUV), HEALS/BY_ID, SPELLS (Marker) - Heilwert (ParseDesc,
--   BaseHeal, Coef, BoundSpell, HealFor, ComputeHeal) - Tooltip HP/Mana (ManaCost, HealLine,
--   HookTooltips) - Marker je Frame (Anchor, Create, UpdateFrame) - Refresh/Ereignisse - Setup

local ADDON, ns = ...
local FLAT, frames, PlayerClass = ns.FLAT, ns.frames, ns.PlayerClass -- Core.lua
local ClickDB = ns.ClickDB -- ClickCast.lua

local TICK_W, TICK_LEN = 1, 7 -- Lineal-Strich: Breite (echte Pixel), Laenge von der Kante nach innen (Rand + Schneide)
local MARK_FRAMES = { "player", "party0", "party1", "party2", "party3", "party4" }

-- Heilende Beruehrung je Rang: Zauber-ID -> Rang, Stufe, Zauberzeit ohne Talent, Basisheilung
-- (min/max nur Ersatz, falls der Zaubertext nicht lesbar ist)
local HT = {
    [5185]  = { rank = 1,  level = 1,  cast = 1.5, min = 37,   max = 51 },
    [5186]  = { rank = 2,  level = 8,  cast = 2.0, min = 88,   max = 112 },
    [5187]  = { rank = 3,  level = 14, cast = 2.5, min = 195,  max = 243 },
    [5188]  = { rank = 4,  level = 20, cast = 3.0, min = 363,  max = 445 },
    [5189]  = { rank = 5,  level = 26, cast = 3.5, min = 572,  max = 694 },
    [6778]  = { rank = 6,  level = 32, cast = 3.5, min = 742,  max = 894 },
    [8903]  = { rank = 7,  level = 38, cast = 3.5, min = 936,  max = 1120 },
    [9758]  = { rank = 8,  level = 44, cast = 3.5, min = 1199, max = 1427 },
    [9888]  = { rank = 9,  level = 50, cast = 3.5, min = 1516, max = 1796 },
    [9889]  = { rank = 10, level = 56, cast = 3.5, min = 1890, max = 2230 },
    [25297] = { rank = 11, level = 60, cast = 3.5, min = 2267, max = 2677 },
    [26978] = { rank = 12, level = 62, cast = 3.5, min = 2364, max = 2790 },
    [26979] = { rank = 13, level = 69, cast = 3.5, min = 2707, max = 3197 },
    [48377] = { rank = 14, level = 74, cast = 3.5, min = 3223, max = 3805 },
    [48378] = { rank = 15, level = 79, cast = 3.5, min = 3750, max = 4428 },
}

-- Nachwachsen je Rang: Direktheilung min/max + HoT gesamt (nur Ersatz; spaete Raenge ohne Ersatz)
local REGROWTH = {
    [8936]  = { rank = 1,  level = 12, min = 93,   max = 107,  hot = 98 },
    [8938]  = { rank = 2,  level = 18, min = 176,  max = 201,  hot = 175 },
    [8939]  = { rank = 3,  level = 24, min = 255,  max = 290,  hot = 259 },
    [8940]  = { rank = 4,  level = 30, min = 336,  max = 378,  hot = 343 },
    [8941]  = { rank = 5,  level = 36, min = 425,  max = 479,  hot = 427 },
    [9750]  = { rank = 6,  level = 42, min = 534,  max = 600,  hot = 546 },
    [9856]  = { rank = 7,  level = 48, min = 672,  max = 750,  hot = 686 },
    [9857]  = { rank = 8,  level = 54, min = 839,  max = 935,  hot = 861 },
    [9858]  = { rank = 9,  level = 60, min = 1003, max = 1119, hot = 1064 },
    [26980] = { rank = 10, level = 65, min = 1215, max = 1355, hot = 1274 },
    [48442] = { rank = 11, level = 71 },
    [48443] = { rank = 12, level = 77 },
}

-- Verjuengung je Rang: HoT gesamt ueber 12 Sek. (nur Ersatz; spaete Raenge ohne Ersatz)
local REJUV = {
    [774]   = { rank = 1,  level = 4,  hot = 32 },
    [1058]  = { rank = 2,  level = 10, hot = 56 },
    [1430]  = { rank = 3,  level = 16, hot = 116 },
    [2090]  = { rank = 4,  level = 22, hot = 180 },
    [2091]  = { rank = 5,  level = 28, hot = 244 },
    [3627]  = { rank = 6,  level = 34, hot = 304 },
    [8910]  = { rank = 7,  level = 40, hot = 388 },
    [9839]  = { rank = 8,  level = 46, hot = 488 },
    [9840]  = { rank = 9,  level = 52, hot = 608 },
    [9841]  = { rank = 10, level = 58, hot = 756 },
    [25299] = { rank = 11, level = 60, hot = 888 },
    [26981] = { rank = 12, level = 63 },
    [26982] = { rank = 13, level = 69 },
    [48440] = { rank = 14, level = 75 },
    [48441] = { rank = 15, level = 80 },
}

-- Eigene Heilzauber. kind: "direct" (min-max), "hybrid" (min-max + HoT), "hot" (nur HoT);
-- coef: Anteil der Bonusheilung (nil = Zauberzeit/3,5)
local REGROWTH_SPELL = { key = "regrowth", ranks = REGROWTH, kind = "hybrid", coef = 0.286 + 0.7, hotCoef = 0.7 }
local HT_SPELL = { key = "ht", ranks = HT, kind = "direct" }
local HEALS = { REGROWTH_SPELL, HT_SPELL, { key = "rejuv", ranks = REJUV, kind = "hot", coef = 0.8 } }
local BY_ID = {} -- Zauber-ID -> Eintrag aus HEALS (Tooltip)
for _, spell in ipairs(HEALS) do
    for id in pairs(spell.ranks) do BY_ID[id] = spell end
end

-- Marker: edge = Kante des Frames, von der der Strich ausgeht; direct = nur der feste Anteil
-- (ohne HoT); short = um so viele px kuerzer
local SPELLS = {
    { spell = REGROWTH_SPELL, key = "regrowth",       edge = "TOP", short = 4 },
    { spell = REGROWTH_SPELL, key = "regrowthDirect", edge = "TOP", direct = true },
    { spell = HT_SPELL,       key = "ht",             edge = "BOTTOM" },
}

local heal = {} -- [key] = aktuelle durchschnittliche Heilung (nil = kein Rang gebunden)

------------------------------------------------------------------------
-- Heilwert
------------------------------------------------------------------------
local function Desc(id)
    if C_Spell and C_Spell.GetSpellDescription then return C_Spell.GetSpellDescription(id) end
    return GetSpellDescription and GetSpellDescription(id)
end

-- direct: "Heilt ... um 572 bis 694 Punkt(e)." -> 633; hybrid: "... um 93 bis 107 ... und
-- weitere 98 ... im Verlauf von 21 Sek." -> 100 + 98 (groesste Zahl nach min/max); hot: "... im Verlauf von 12 Sek. um 32
-- Punkt(e)." -> 32 (groesste Zahl, die Dauer ist kleiner). nil = nicht lesbar
local function ParseDesc(id, kind)
    local text = Desc(id)
    if type(text) ~= "string" or text == "" then return nil end
    text = text:gsub("(%d)[%.,](%d%d%d)", "%1%2") -- Tausendertrenner
    local n = {}
    for d in text:gmatch("%d+") do n[#n + 1] = tonumber(d) end
    if kind == "hot" then
        local best
        for _, v in ipairs(n) do if not best or v > best then best = v end end
        return best and best > 0 and best or nil
    end
    local a, b = n[1], n[2]
    if not (a and b and a > 0 and b >= a) then return nil end
    if kind == "direct" then return (a + b) / 2 end
    -- HoT = groesste Zahl nach min/max; die Dauer (21 Sek.) ist kleiner, egal ob sie
    -- im Text vor oder nach dem HoT-Wert steht
    local hot
    for i = 3, #n do if not hot or n[i] > hot then hot = n[i] end end
    if not (hot and hot > 21) then return nil end
    return (a + b) / 2 + hot, hot
end

local function BaseHeal(spell, id)
    local ok, v, hot = pcall(ParseDesc, id, spell.kind)
    if ok and v then return v, hot end
    local r = spell.ranks[id]
    if not (r.min or r.hot) then return nil end
    return (r.min and (r.min + r.max) / 2 or 0) + (r.hot or 0), r.min and r.hot
end

-- Anteil der Bonusheilung; Raenge unter Stufe 20 mit Abzug
local function Coef(spell, r)
    local c = spell.coef or math.min(r.cast, 3.5) / 3.5
    if r.level < 20 then c = c * (1 - (20 - r.level) * 0.0375) end
    return c
end

-- Bonusheilung ist zeitweise secret (z.B. im Kampf): dann der letzte lesbare Wert (anfangs 0)
local lastBonus = 0
local function BonusHealing()
    local ok, v = pcall(GetSpellBonusHealing)
    if not ok or type(v) ~= "number" or (issecretvalue and issecretvalue(v)) then return lastBonus end
    lastBonus = v
    return v
end

-- Hoechster Rang des Zaubers in der Freund-Belegung der Klick-Zauber
local function BoundSpell(spell)
    local db = ClickDB()
    local best
    for _, b in pairs(db and db.bind or {}) do
        local r = b.kind == "spell" and spell.ranks[b.id]
        if r and (not best or r.rank > spell.ranks[best].rank) then best = b.id end
    end
    return best
end

-- Durchschnittliche Heilung eines Rangs inkl. Bonusheilung (nil = unbekannt);
-- zweiter Wert: davon HoT-Anteil (nur bei hybrid, sonst nil)
local function HealFor(spell, id)
    local base, hot = BaseHeal(spell, id)
    if not base then return nil end
    local bonus, c = BonusHealing(), Coef(spell, spell.ranks[id])
    if hot and spell.hotCoef then hot = hot + bonus * c * spell.hotCoef / spell.coef end
    return base + bonus * c, hot
end

-- Heilung und HoT-Anteil (nicht "id and HealFor()": das liefert nur den ersten Wert)
local function ComputeHeal(spell)
    local id = BoundSpell(spell)
    if not id then return nil end
    return HealFor(spell, id)
end

------------------------------------------------------------------------
-- Tooltip: "HP/Mana" bei den eigenen Heilzaubern (ueberall: Aktionsleiste, Zauberbuch,
-- Spickzettel), ueber Blizzards Tooltip-Hook
------------------------------------------------------------------------
local function ManaCost(id)
    local costs = C_Spell and C_Spell.GetSpellPowerCost and C_Spell.GetSpellPowerCost(id)
        or GetSpellPowerCost and GetSpellPowerCost(id)
    for _, c in ipairs(costs or {}) do
        if c.type == 0 and c.cost and c.cost > 0 then return c.cost end -- 0 = Mana
    end
end

local function HealLine(id)
    local spell = BY_ID[id]
    if not spell then return nil end
    local h, hot = HealFor(spell, id)
    local m = ManaCost(id)
    if not (h and m) then return nil end
    local ratio = ("%.2f"):format(h / m):gsub("%.", ",")
    local hp = hot and ("%d HP, davon HoT %d"):format(h + 0.5, hot + 0.5) or ("%d HP"):format(h + 0.5)
    return ("HP/Mana: %s  (%s / %d Mana)"):format(ratio, hp, m)
end

local function AddHealLine(tt, id)
    if type(id) ~= "number" then return end
    local ok, text = pcall(HealLine, id)
    if ok and text then tt:AddLine(text, 0.3, 1, 0.3) end
end

local function HookTooltips()
    if TooltipDataProcessor and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Spell, function(tt, data)
            if tt == GameTooltip then AddHealLine(tt, data and data.id) end
        end)
    else
        GameTooltip:HookScript("OnTooltipSetSpell", function(tt)
            AddHealLine(tt, select(2, tt:GetSpell()))
        end)
    end
end

------------------------------------------------------------------------
-- Marker je Frame
------------------------------------------------------------------------
-- m = Lebensbalken gespiegelt (waechst nach links): Fuellung dann von links, Strich an ihrer rechten Kante
local function Anchor(f, m)
    local side = m and "RIGHT" or "LEFT"
    for _, spell in ipairs(SPELLS) do
        local z = f.healMarks[spell.key]
        z:SetReverseFill(not m)
        local fill = z:GetStatusBarTexture()
        local rim, core = z.ticks[1], z.ticks[2]
        -- Kontur 1 px ueber die Frame-Kante hinaus nach aussen
        local dy = spell.edge == "TOP" and -1 or 1 -- Richtung nach innen
        rim:ClearAllPoints()
        if PixelUtil then
            PixelUtil.SetPoint(rim, spell.edge, fill, spell.edge .. side, 0, -dy)
        else
            rim:SetPoint(spell.edge, fill, spell.edge .. side, 0, -dy)
        end
        -- Kern = Kontur, an allen Seiten 1 echtes Pixel nach innen (zwei Ecken, keine eigene Groesse):
        -- mit eigener 1-px-Groesse rundete WoW seine Kanten manchmal auf dasselbe Pixel, der Kern
        -- verschwand; so haengen alle Kanten an derselben Rundung wie die Kontur
        core:ClearAllPoints()
        local set = PixelUtil and PixelUtil.SetPoint or function(t, ...) t:SetPoint(...) end
        set(core, "TOPLEFT", rim, "TOPLEFT", 1, -1)
        set(core, "BOTTOMRIGHT", rim, "BOTTOMRIGHT", -1, 1)
    end
end

-- Lineal-Strich: silbern (wie der Rand des Status-Steins) mit dunkelgrauer Kontur (Strich dahinter,
-- 1 px groesser an jeder Seite, auch an beiden Enden); Groesse in echten Pixeln (PixelUtil), sonst verschwimmt 1 px
-- (w = nil: Groesse ergibt sich aus den Ankern, siehe Anchor)
-- Kein Einrasten auf das Pixelraster: WoW rastet jede Kante einzeln ein, an krummen Positionen wurde
-- die Kontur so mal 2, mal 4 px breit und der Kern 0 px. Ohne Einrasten deckt eine Flaeche genau die
-- Pixel, deren Mitte darin liegt - 3 px Breite (in echten Pixeln) sind immer genau 3 Pixel, 1 px
-- immer genau 1. Die Position selbst laesst sich nicht runden (sie folgt dem geheimen Max-Leben).
local function Tick(z, w, len, r, g, b, sub)
    local t = z:CreateTexture(nil, "OVERLAY", nil, sub)
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
    if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    if w then
        if PixelUtil then PixelUtil.SetSize(t, w, len) else t:SetSize(w, len) end
    end
    t:SetColorTexture(r, g, b, 1)
    return t
end

local function Create(f)
    f.healMarks = {}
    for _, spell in ipairs(SPELLS) do
        -- ueber die ganze Frame-Hoehe, waagrecht so breit wie die Health (1 px Rand)
        local z = CreateFrame("StatusBar", nil, f)
        z:SetPoint("TOPLEFT", f, "TOPLEFT", 1, 0)
        z:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 0)
        z:SetFrameLevel(f:GetFrameLevel() + 10)
        z:SetStatusBarTexture(FLAT)
        z:SetStatusBarColor(0, 0, 0, 0) -- Fuellung unsichtbar, nur ihre Kante zaehlt
        local len = TICK_LEN - (spell.short or 0)
        z.ticks = { Tick(z, TICK_W + 2, len + 2, 0.25, 0.25, 0.25, 0), Tick(z, nil, nil, 0.85, 0.87, 0.92, 1) }
        z:Hide()
        f.healMarks[spell.key] = z
    end
    Anchor(f, f.mirrored)
    hooksecurefunc(f.hp, "SetReverseFill", function(_, m) Anchor(f, m) end)
end

-- Fehler einmal im Chat melden (Diagnose: warum ein Strich nicht nachzieht)
local reported = {}
local function Report(what, err)
    if reported[what] then return end
    reported[what] = true
    print("|cffffd200SlimFrames:|r Heil-Marker, " .. what .. ": " .. tostring(err))
end

local function SetMax(z, u) z:SetMinMaxValues(0, UnitHealthMax(u)) end -- secret: nur durchreichen
local function SetHeal(z, v) z:SetValue(v) end

local function UpdateFrame(f)
    if not f.healMarks then return end
    local u = f.unit
    local exists = u and UnitExists(u)
    for _, spell in ipairs(SPELLS) do
        local z, v = f.healMarks[spell.key], heal[spell.key]
        -- Weg nur ohne gebundenen Rang oder ohne Einheit; schlaegt ein Setzen fehl, bleibt es stehen
        if not v or not exists then
            z:Hide()
        else
            local ok, err = pcall(SetMax, z, u)
            if not ok then Report("Max-Leben", err) end
            ok, err = pcall(SetHeal, z, v)
            if not ok then Report("Heilung", err) end
            z:Show()
        end
    end
end

------------------------------------------------------------------------
-- Refresh/Ereignisse
------------------------------------------------------------------------
local function RefreshHealMark()
    for _, spell in ipairs(SPELLS) do
        local ok, v, hot = pcall(ComputeHeal, spell.spell)
        if ok and spell.direct then v = v and hot and v - hot or nil end -- fester Anteil; ohne HoT-Wert kein Strich
        if ok then heal[spell.key] = v else Report("Heilwert " .. spell.key, v) end -- Fehler: alten Wert behalten
    end
    for _, key in ipairs(MARK_FRAMES) do
        if frames[key] then UpdateFrame(frames[key]) end
    end
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_MAXHEALTH" then
        for _, key in ipairs(MARK_FRAMES) do
            local f = frames[key]
            if f and f.unit == unit then UpdateFrame(f) end
        end
    else
        RefreshHealMark() -- Gruppe, Ausruestung, Bonusheilung, Zauberbuch
    end
end)

------------------------------------------------------------------------
-- Setup
------------------------------------------------------------------------
-- Nur Druiden: andere Klassen haben die Zauber nicht (RefreshHealMark laeuft dann ins Leere)
local function SetupHealMark()
    if PlayerClass() ~= "DRUID" then return end
    for _, key in ipairs(MARK_FRAMES) do
        if frames[key] then Create(frames[key]) end
    end
    -- pcall: nicht jedes Ereignis gibt es in jedem Client
    for _, e in ipairs({ "UNIT_MAXHEALTH", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD",
                         "PLAYER_EQUIPMENT_CHANGED", "PLAYER_DAMAGE_DONE_MODS", "SPELLS_CHANGED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    HookTooltips()
    RefreshHealMark()
end

-- fuer die anderen Dateien
ns.SetupHealMark = SetupHealMark
ns.RefreshHealMark = RefreshHealMark
