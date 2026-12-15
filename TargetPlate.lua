-- SlimFrames: eigene Plakette fuer das Ziel (Neuanfang)
--   Schritt 1: Kopie von Blizzards Plakette (Client 1.60) mit denselben Atlas-Texturen und Schriften,
--   als Grundlage zum Erweitern: Lebensbalken (UI-HUD-CoolDownManager-Bar) mit Hintergrund und
--   gelbem Auswahlrahmen, Name darueber, Stufe im Kaestchen rechts (bzw. Totenkopf).
--   Schritt 2: meine Ressource (Energie, Mana, Wut ... in der Farbe des Player-Frames) direkt unter
--   dem Lebensbalken (weisse Striche, links schwarzer Rand: Wut bei 35, Energie bei 35 und 40), im selben Rahmen: Hintergrund und Auswahlrahmen reichen BELOW tiefer.
--   Der Hintergrund ist dafuer in drei Streifen geteilt (SlicedAtlas): nur die Mitte wird gestreckt,
--   der Innenrand bleibt wie bei Blizzard. Der gelbe Rahmen wird einfach gestreckt (Stretch).
--   Schritt 3 (Zaubername mittig im Lebensbalken): Zauber des Ziels wie im Player-Frame als Reflex, hier innen an der oberen und unteren
--   Kante des Lebensbalkens: unsichtbarer Timer-Balken, an der Spitze seiner Fuellung je ein 1 hoher
--   Schweif (transparent -> weiss; bei "wichtigen Zaubern" 2 dick), an der Spitze je ein Haken 1 nach innen. Blizzards Zauberbalken wird unsichtbar.
--   Unsere Teile liegen genau auf Blizzards (gleiche Anker), Blizzards Teile werden unsichtbar
--   (Alpha 0), solange wir an der Plakette haengen. Debuff-Icons und Raidsymbol
--   bleiben vorerst Blizzards.
--   Nur angreifbare Ziele; verbotene Plaketten (IsForbidden) werden ausgelassen.
--   Werte koennten secret sein: nur an die StatusBar gereicht, Aufrufe in pcall.
--   Ein/Aus: DB.targetPlate, Name und Stufe: DB.targetPlateText (Config.lua).
--   RefreshTargetPlate() (Config.lua, UnitFrame.lua): Plakette auf Stand bringen.
--   Schritt 4 (Option DB.comboPlate statt der Leiste am Target-Frame): Combopunkte als 5 Dreiecke
--   mit der Spitze nach unten, mittig 4 unter dem gelben Rahmen; gefuellt rot, leer dunkel, schwarzer
--   Rand. Dreiecks-Maske Media\Dreieck.tga; jedes Dreieck eine StatusBar mit Min/Max i-1..i
--   (gefuellt oder leer, die Punkte werden nicht verrechnet). Nur Schurke bzw. Druide in Katze.
--   Option DB.plateFlat: schlichter Stil nach der Skizze statt Blizzards Grafiken (TargetPlateFlat.lua);
--   ApplyStyle schaltet Texturen, Schriften und Lage um; im schlichten Stil gegen Flimmern
--   Ebenen zusammengefasst und auf Pixel gerundet (PixelSnap).
--   Schritt 5: mein eigenes Leben (so hoch wie die Ressource) zwischen Ziel-Leben und Ressource, durch
--   eine schwarze Linie vom Ziel-Leben getrennt, im selben Rahmen,
--   in der Farbe des Player-Frames.
--   Die anderen Feind-Plaketten im schlichten Stil: PlatesFlat.lua (ueber ns.RefreshOtherPlates).
--   Ausserdem: an allen Plaketten keine Restzeit-Zahlen auf den Debuff-Icons (HideNumbers).

local ADDON, ns = ...
local CAST_EVENTS, DB, FLAT, HealthColor, PowerColor = ns.CAST_EVENTS, ns.DB, ns.FLAT, ns.HealthColor, ns.PowerColor -- Core.lua
local IsSkull, UpdateCast = ns.IsSkull, ns.UpdateCast -- Bars.lua
local ComboWanted, HasCombo, SetLiveCombo = ns.ComboWanted, ns.HasCombo, ns.SetLiveCombo -- ComboPoints.lua
local BuildFlat, FlatHealthColor, FlatPowerColor, PlaceFlat, ShowFlat = ns.BuildFlat, ns.FlatHealthColor, ns.FlatPowerColor, ns.PlaceFlat, ns.ShowFlat -- TargetPlateFlat.lua
local CopyLevelColor, FlatMyHealthColor, WatchLevelColor = ns.CopyLevelColor, ns.FlatMyHealthColor, ns.WatchLevelColor -- TargetPlateFlat.lua

-- Blizzards Atlas-Namen und Masse (aus dem Aufbau der Plakette im Client gelesen)
local BAR_ATLAS = "UI-HUD-CoolDownManager-Bar"
local BAR_BG_ATLAS = "UI-HUD-CoolDownManager-Bar-BG"         -- 8 breiter, 9 hoeher als der Balken
local SELECTED_ATLAS = "UI-HUD-CoolDownManager-Selected-yellow" -- 11 breiter, 9 hoeher
local LEVEL_ATLAS = "UI-HUD-Nameplates-LevelIndicator"         -- Kaestchen 22x15
local SKULL_ATLAS = "UI-HUD-Nameplates-LevelIndicator-Skull"   -- 13x13
local LEVEL_FONT = { "Fonts\\FRIZQT__.TTF", 8, "OUTLINE" }
local NAME_FONT = { "Fonts\\FRIZQT__.TTF", 11.2, "OUTLINE" }
local SPELL_FONT = { "Fonts\\FRIZQT__.TTF", 8, "OUTLINE" } -- wie Blizzards Zauberbalken-Text
local FLAT_NAME_FONT = { "Fonts\\FRIZQT__.TTF", 10, "OUTLINE" } -- schlichter Stil (Skizze hatte 8: zu klein)
local FLAT_LEVEL_FONT = { "Fonts\\FRIZQT__.TTF", 8, "OUTLINE" }
-- schlichter Stil: Balken mit Verlauf links 35 % -> rechts volle Farbe (wie Blizzards Atlas)
local GRADIENT = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Verlauf"
local PP_H = 3 -- Hoehe meiner Ressource unter dem Lebensbalken
local ME_H = 3 -- Hoehe meines eigenen Lebens (zwischen Ziel-Leben und Ressource)
local SEP_H = 1 -- schwarze Trennlinie zwischen Ziel-Leben und meinem
local BELOW = PP_H + ME_H + SEP_H -- so viel tiefer reicht der Rahmen als Blizzards
-- Striche in der Ressource je Art: Wut bei 35, Energie bei 35 und 40
local POWER_MARKS = { RAGE = { 35 }, ENERGY = { 35, 40 } }
local MAX_MARKS = 2
-- Combo-Dreiecke (wie die Skizze): 10 breit, 6 hoch, 3 Abstand, 4 unter dem gelben Rahmen
local TRI_W, TRI_H, TRI_GAP, TRI_Y, COMBO_MAX = 10, 6, 3, 4, 5
local TRI_RIM = 1 -- schwarzer Rand ragt 1 ueber das Dreieck hinaus
local TRI_FULL = { 0.88, 0.25, 0.19 }  -- gefuellt: rot
-- schlichter Stil: dunkler, passend zum roten Lebensbalken; Verlauf oben dunkel -> unten hell
local TRI_TOP_FLAT, TRI_BOTTOM_FLAT = CreateColor(0.42, 0.04, 0.04, 1), CreateColor(0.85, 0.12, 0.10, 1)
local TRI_EMPTY = { 0.165, 0.165, 0.165 } -- leer: dunkel
local TRIANGLE = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Dreieck" -- Alpha-Maske, Spitze unten
local GLINT_LEN = 40 -- Laenge des Zauber-Schweifs (Player-Frame: 60, die Plakette ist schmaler)

-- P: unsere Plakette; P.hp, P.pp (meine Ressource), P.art (Ebene des Auswahlrahmens ueber beiden), P.name, P.level (.box, .text, .skull), P.plate, P.hb (Blizzards
-- Lebensbalken), P.hidden (unsichtbar gemachte Blizzard-Teile)
local P
local castF = { unit = "target" } -- fuer UpdateCast (Bars.lua): .cast, .unit

------------------------------------------------------------------------
-- Bauen
------------------------------------------------------------------------
-- Dreiecks-Maske ueber genau die Flaeche von region
local function Triangle(owner, tex, region)
    local m = owner:CreateMaskTexture()
    m:SetTexture(TRIANGLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(region)
    tex:AddMaskTexture(m)
end

-- Ein Combo-Dreieck: schwarzer Rand, dunkles Inneres, rote Fuellung (StatusBar, ganz oder gar nicht)
local function ComboTriangle(c, i)
    local s = CreateFrame("StatusBar", nil, c)
    s:SetSize(TRI_W, TRI_H)
    s:SetPoint("TOPLEFT", c, "TOPLEFT", (i - 1) * (TRI_W + TRI_GAP), 0)
    local rim = s:CreateTexture(nil, "BACKGROUND", nil, -1)
    rim:SetPoint("TOPLEFT", -1, 1)
    rim:SetPoint("BOTTOMRIGHT", 1, -2) -- an der Spitze etwas mehr, damit der Rand rundum gleich wirkt
    rim:SetColorTexture(0, 0, 0, 1)
    Triangle(s, rim, rim)
    local bg = s:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(TRI_EMPTY[1], TRI_EMPTY[2], TRI_EMPTY[3], 1)
    Triangle(s, bg, s)
    s:SetStatusBarTexture(FLAT)
    s:SetStatusBarColor(TRI_FULL[1], TRI_FULL[2], TRI_FULL[3])
    Triangle(s, s:GetStatusBarTexture(), s)
    s:SetMinMaxValues(i - 1, i) -- wie ComboPoints.lua: alle Dreiecke bekommen denselben Wert
    s:SetValue(0)
    return s
end

-- Atlas in drei Streifen: obere Haelfte, schmaler Mittelstreifen, untere Haelfte. Beim Verlaengern
-- (Ressource unter dem Leben) wird nur der Mittelstreifen gestreckt, die Raender bleiben so dick
-- wie bei Blizzard (in der Mitte sind die Zeilen alle gleich: Rand | Innenraum | Rand)
local function SlicedAtlas(owner, layer, atlas)
    local parts = {}
    for i = 1, 3 do
        parts[i] = owner:CreateTexture(nil, layer)
        parts[i]:SetAtlas(atlas)
    end
    local l, t, _, b, r = parts[1]:GetTexCoord() -- ULx, ULy, LLx, LLy, URx
    local mid, eps = (t + b) / 2, (b - t) * 0.01
    parts[1]:SetTexCoord(l, r, t, mid)
    parts[2]:SetTexCoord(l, r, mid - eps, mid + eps)
    parts[3]:SetTexCoord(l, r, mid, b)
    return parts
end

-- Streifen legen: ref TOPLEFT + (x1, y1) bis ref BOTTOMRIGHT + (x2, y2), um down nach unten verlaengert
local function PlaceSliced(parts, ref, x1, y1, x2, y2, down)
    for _, t in ipairs(parts) do t:ClearAllPoints() end
    parts[1]:SetPoint("TOPLEFT", ref, "TOPLEFT", x1, y1)
    parts[1]:SetPoint("BOTTOMRIGHT", ref, "RIGHT", x2, 0)
    parts[2]:SetPoint("TOPLEFT", ref, "LEFT", x1, 0)
    parts[2]:SetPoint("BOTTOMRIGHT", ref, "RIGHT", x2, -down)
    parts[3]:SetPoint("TOPLEFT", ref, "LEFT", x1, -down)
    parts[3]:SetPoint("BOTTOMRIGHT", ref, "BOTTOMRIGHT", x2, y2 - down)
end

-- Schrift wie Blizzards (deren Flag SLUG kennen wir nicht sicher: erst mit, sonst ohne)
local function SetFontLike(fs, font)
    if not pcall(fs.SetFont, fs, font[1], font[2], font[3] .. ", SLUG") then
        fs:SetFont(font[1], font[2], font[3])
    end
end

local function Build()
    P = CreateFrame("Frame", nil, UIParent)
    P:Hide()
    P.hidden = {}
    -- Lebensbalken (Lage: Attach, auf Blizzards)
    local hp = CreateFrame("StatusBar", nil, P)
    if not pcall(hp.SetStatusBarTexture, hp, BAR_ATLAS) then hp:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8") end
    hp:SetMinMaxValues(0, 1)
    hp:SetValue(1)
    -- Hintergrund hinter beiden Balken (an P, liegt unter allen Kind-Rahmen); der Auswahlrahmen auf
    -- eigener Ebene ueber beiden, sonst deckt die Ressource seinen unteren Teil zu
    hp.bg = SlicedAtlas(P, "BACKGROUND", BAR_BG_ATLAS)
    P.art = CreateFrame("Frame", nil, P)
    P.art:SetAllPoints(P)
    -- (der gelbe Rahmen ungeteilt: geteilt sah seine obere Kante falsch aus; gestreckt passt er)
    hp.selected = P.art:CreateTexture(nil, "OVERLAY") -- Ziel ist immer ausgewaehlt
    hp.selected:SetAtlas(SELECTED_ATLAS)
    P.hp = hp
    -- meine Ressource direkt darunter (Lage: Attach)
    local pp = CreateFrame("StatusBar", nil, P)
    if not pcall(pp.SetStatusBarTexture, pp, BAR_ATLAS) then pp:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8") end
    pp:SetPoint("TOPLEFT", hp, "BOTTOMLEFT")
    pp:SetPoint("TOPRIGHT", hp, "BOTTOMRIGHT")
    pp:SetHeight(PP_H)
    P.pp = pp
    -- mein eigenes Leben zwischen Leben des Ziels und meiner Ressource (Ressource haengt darunter)
    local me = CreateFrame("StatusBar", nil, P)
    me:SetPoint("TOPLEFT", hp, "BOTTOMLEFT", 0, -SEP_H)
    me:SetPoint("TOPRIGHT", hp, "BOTTOMRIGHT", 0, -SEP_H)
    me:SetHeight(ME_H)
    me.sep = me:CreateTexture(nil, "BACKGROUND") -- schwarze Linie darueber
    me.sep:SetColorTexture(0, 0, 0, 1)
    me.sep:SetPoint("BOTTOMLEFT", me, "TOPLEFT")
    me.sep:SetPoint("BOTTOMRIGHT", me, "TOPRIGHT")
    me.sep:SetHeight(SEP_H)
    pp:ClearAllPoints()
    pp:SetPoint("TOPLEFT", me, "BOTTOMLEFT")
    pp:SetPoint("TOPRIGHT", me, "BOTTOMRIGHT")
    me:SetStatusBarTexture(FLAT)
    P.me = me
    -- Striche (POWER_MARKS): je ein unsichtbarer Balken mit Min/Max wie die Ressource und dem Wert
    -- des Strichs; der Strich haengt am Ende seiner Fuellung (nichts verrechnet)
    P.ppMarks = {}
    for i = 1, MAX_MARKS do
        local markBar = CreateFrame("StatusBar", nil, pp)
        markBar:SetAllPoints(pp)
        markBar:SetStatusBarTexture(FLAT)
        markBar:SetStatusBarColor(0, 0, 0, 0)
        -- weisser Strich mit schwarzem Rand links daneben, je 1 Bildschirmpixel breit (SizeMarks)
        markBar.lines = {}
        for i, c in ipairs({ 1, 0 }) do
            local line = markBar:CreateTexture(nil, "OVERLAY")
            line:SetTexture(FLAT)
            line:SetVertexColor(c, c, c, 1)
            markBar.lines[i] = line
        end
        markBar:Hide()
        P.ppMarks[i] = markBar
    end
    P.art:SetFrameLevel(pp:GetFrameLevel() + 2) -- Rahmen ueber Leben und Ressource
    -- Zauber-Reflex innen an den Kanten des Lebensbalkens; der Clip-Rahmen schneidet den Schweif
    -- am Balkenende ab (Cast-Beginn)
    local clip = CreateFrame("Frame", nil, P)
    clip:SetAllPoints(hp)
    clip:SetClipsChildren(true)
    clip:SetFrameLevel(pp:GetFrameLevel() + 1) -- ueber den Balken, unter dem Rahmen
    local cast = CreateFrame("StatusBar", nil, clip)
    cast:SetAllPoints(clip)
    cast:SetStatusBarTexture(FLAT)
    cast:SetStatusBarColor(1, 1, 1, 0) -- Fuellung unsichtbar, nur Anker fuer die Schweife
    local clear, white = CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 1)
    local fill = cast:GetStatusBarTexture()
    for _, v in ipairs({ "TOP", "BOTTOM" }) do
        local g = cast:CreateTexture(nil, "OVERLAY")
        g:SetTexture(FLAT)
        g:SetSize(GLINT_LEN, 1)
        g:SetPoint(v .. "RIGHT", fill, v .. "RIGHT")
        g:SetGradient("HORIZONTAL", clear, white)
    end
    -- an der Spitze jedes Schweifs ein kurzer Haken 1 nach innen (oben nach unten, unten nach oben)
    for _, v in ipairs({ "TOP", "BOTTOM" }) do
        local hook = cast:CreateTexture(nil, "OVERLAY")
        hook:SetTexture(FLAT)
        hook:SetSize(1, 1 + 1) -- Schweif-Zeile + 1 nach innen
        hook:SetPoint(v .. "RIGHT", fill, v .. "RIGHT")
    end
    -- Wichtiger Zauber (Blizzard-Option "Wichtige Zauber", ImportantCastIndicator): Schweife 2 dick,
    -- Haken entsprechend 1 laenger. Eigener Rahmen, ein-/ausgeblendet von SyncImportant
    local imp = CreateFrame("Frame", nil, cast)
    imp:SetAllPoints(cast)
    for _, v in ipairs({ "TOP", "BOTTOM" }) do
        local g = imp:CreateTexture(nil, "OVERLAY")
        g:SetTexture(FLAT)
        g:SetSize(GLINT_LEN, 2)
        g:SetPoint(v .. "RIGHT", fill, v .. "RIGHT")
        g:SetGradient("HORIZONTAL", clear, white)
        local hook = imp:CreateTexture(nil, "OVERLAY")
        hook:SetTexture(FLAT)
        hook:SetSize(1, 2 + 1)
        hook:SetPoint(v .. "RIGHT", fill, v .. "RIGHT")
    end
    imp:Hide()
    -- Zaubername mittig im Lebensbalken (am Timer-Balken: verschwindet mit dem Zauber)
    cast.spell = cast:CreateFontString(nil, "OVERLAY")
    SetFontLike(cast.spell, SPELL_FONT)
    cast.spell:SetPoint("TOPLEFT", 2, 0)
    cast.spell:SetPoint("BOTTOMRIGHT", -2, 0)
    cast.spell:SetJustifyH("CENTER")
    cast.spell:SetWordWrap(false)
    cast.spell:SetShadowOffset(0, 0)
    cast:Hide()
    P.cast, P.castClip, P.important = cast, clip, imp
    castF.cast = cast
    -- Name ueber dem Balken
    P.name = P:CreateFontString(nil, "OVERLAY")
    SetFontLike(P.name, NAME_FONT)
    P.name:SetJustifyH("CENTER")
    P.name:SetWordWrap(false)
    P.name:SetTextColor(1, 1, 1)
    P.name:SetShadowOffset(0, 0)
    -- Stufe im Kaestchen rechts; Totenkopf statt Zahl
    local lv = CreateFrame("Frame", nil, P)
    lv.box = lv:CreateTexture(nil, "BACKGROUND")
    lv.box:SetAtlas(LEVEL_ATLAS)
    lv.box:SetAllPoints()
    lv.text = lv:CreateFontString(nil, "OVERLAY")
    SetFontLike(lv.text, LEVEL_FONT)
    lv.text:SetPoint("CENTER")
    lv.text:SetShadowOffset(0, 0)
    lv.skull = lv:CreateTexture(nil, "OVERLAY")
    lv.skull:SetAtlas(SKULL_ATLAS)
    lv.skull:SetSize(13, 13)
    lv.skull:SetPoint("CENTER")
    P.level = lv
    -- Combo-Dreiecke mittig unter dem gelben Rahmen (Lage: Attach)
    if HasCombo() then
        local c = CreateFrame("Frame", nil, P)
        c:SetSize(COMBO_MAX * TRI_W + (COMBO_MAX - 1) * TRI_GAP, TRI_H)
        c.segs = {}
        for i = 1, COMBO_MAX do c.segs[i] = ComboTriangle(c, i) end
        c:Hide()
        P.combo = c
    end
    -- voruebergehend: "!" rechts neben der Stufe bei wichtigem Zauber (zum Pruefen der Erkennung)
    local mark = CreateFrame("Frame", nil, P)
    mark:SetSize(8, 15)
    mark:SetPoint("LEFT", lv, "RIGHT", 2, 0)
    mark.text = mark:CreateFontString(nil, "OVERLAY")
    SetFontLike(mark.text, NAME_FONT)
    mark.text:SetPoint("CENTER")
    mark.text:SetTextColor(1, 0.55, 0.1)
    mark.text:SetText("!")
    mark:Hide()
    P.importantMark = mark
    BuildFlat(P) -- schlichter Stil (TargetPlateFlat.lua)
end

------------------------------------------------------------------------
-- Werte
------------------------------------------------------------------------
local function RefreshHealth()
    local hp = P.hp
    pcall(function()
        hp:SetMinMaxValues(0, UnitHealthMax("target"))
        hp:SetValue(UnitHealth("target"))
    end)
end

-- Striche genau 1 Bildschirmpixel breit (1 Einheit waere bei Plakettenskalierung kein ganzes Pixel
-- und wird verschmiert breiter): weiss ab Fuellungsende, schwarz links daneben
local function SizeMarks()
    local px = 1
    pcall(function() px = PixelUtil.GetPixelToUIUnitFactor() / P.pp:GetEffectiveScale() end)
    for _, mark in ipairs(P.ppMarks) do
        local fill = mark:GetStatusBarTexture()
        for i, line in ipairs(mark.lines) do
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", fill, "TOPRIGHT", (1 - i) * px, 0)
            line:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", (2 - i) * px, 0)
        end
    end
end

local function RefreshMyHealth()
    local me = P.me
    local r, g, b = HealthColor("player")
    me:SetStatusBarColor(r, g, b)
    if P.style then FlatMyHealthColor(P, r, g, b) end
    pcall(function()
        me:SetMinMaxValues(0, UnitHealthMax("player"))
        me:SetValue(UnitHealth("player"))
    end)
end

local function RefreshPower()
    local pp = P.pp
    local r, g, b = PowerColor("player")
    pp:SetStatusBarColor(r, g, b)
    if P.style then FlatPowerColor(P, r, g, b) end
    if not pcall(function()
        pp:SetMinMaxValues(0, UnitPowerMax("player"))
        pp:SetValue(UnitPower("player"))
    end) then pp:SetValue(0) end
    -- Striche je Ressourcen-Art (POWER_MARKS)
    local ok = pcall(function()
        local _, token = UnitPowerType("player")
        local values = POWER_MARKS[token] or {}
        for i, mark in ipairs(P.ppMarks) do
            local v = values[i]
            if v then
                mark:SetMinMaxValues(0, UnitPowerMax("player"))
                mark:SetValue(v)
            end
            mark:SetShown(v ~= nil)
        end
    end)
    if not ok then for _, mark in ipairs(P.ppMarks) do mark:Hide() end end
end

-- Combo-Dreiecke: nur mit Option, Schurke bzw. Druide in Katze
local function RefreshComboPoints()
    local c = P.combo
    if not c then return end
    local show = DB.comboPlate == true and ComboWanted()
    c:SetShown(show)
    if show then SetLiveCombo(c) end
end

-- Farbe wie Blizzard sie setzt (feindlich rot, neutral gelb): von deren Balken uebernommen
local function CopyColor()
    local hb = P.hb
    if not hb then return end
    if P.style then
        pcall(function() FlatHealthColor(P, hb:GetStatusBarColor()) end)
    else
        pcall(function() P.hp:SetStatusBarColor(hb:GetStatusBarColor()) end)
    end
end

local function RefreshName()
    if not pcall(P.name.SetText, P.name, UnitName("target")) then P.name:SetText("") end
end

-- Stufe in Blizzards Schwierigkeitsfarbe; Totenkopf bei "??"
local function SetLevelRaw(fs)
    local level = UnitEffectiveLevel and UnitEffectiveLevel("target") or UnitLevel("target")
    fs:SetFormattedText("%d", level)
    local c = GetCreatureDifficultyColor and GetCreatureDifficultyColor(level) or GetQuestDifficultyColor(level)
    fs:SetTextColor(c.r, c.g, c.b)
end

local function RefreshLevel()
    local lv = P.level
    local skull = IsSkull("target")
    lv.skull:SetShown(skull)
    lv.text:SetShown(not skull)
    if not skull and not pcall(SetLevelRaw, lv.text) then lv.text:SetText("") end
    if P.plate then CopyLevelColor(lv.text, P.plate.UnitFrame) end -- Blizzards Farbe, wenn vorhanden
end

-- Name und Stufe nur mit Option (DB.targetPlateText)
local function ShowText()
    local on = DB.targetPlateText ~= false
    P.name:SetShown(on)
    P.level:SetShown(on)
end

------------------------------------------------------------------------
-- Blizzard-Teile unsichtbar machen (Alpha 0; Blizzard setzt Alpha selbst wieder hoch -> Haken)
------------------------------------------------------------------------
local function KeepHidden(self)
    if not self.slimHidden or self.slimSetting then return end
    self.slimSetting = true
    pcall(self.SetAlpha, self, 0)
    self.slimSetting = nil
end

local function HideBlizzard(region)
    if not region then return end
    region.slimHidden = true
    pcall(region.SetAlpha, region, 0)
    if not region.slimHooked then
        region.slimHooked = true
        pcall(hooksecurefunc, region, "SetAlpha", KeepHidden)
        if region.HookScript then pcall(region.HookScript, region, "OnShow", KeepHidden) end
    end
    P.hidden[#P.hidden + 1] = region
end

local function RestoreBlizzard()
    for i, region in ipairs(P.hidden) do
        region.slimHidden = nil
        pcall(region.SetAlpha, region, 1)
        P.hidden[i] = nil
    end
end

------------------------------------------------------------------------
-- An die Plakette des Ziels haengen
------------------------------------------------------------------------
-- Eine Textur auf Blizzards Gegenstueck legen, gleichmaessig um down nach unten gestreckt;
-- fehlt es, mittig um region (w/h groesser)
local function Stretch(tex, blizzard, region, w, h, down)
    tex:ClearAllPoints()
    if blizzard then
        tex:SetPoint("TOPLEFT", blizzard, "TOPLEFT")
        tex:SetPoint("BOTTOMRIGHT", blizzard, "BOTTOMRIGHT", 0, -down)
    else
        tex:SetPoint("TOPLEFT", region, "TOPLEFT", -w / 2, h / 2)
        tex:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", w / 2, -h / 2 - down)
    end
end

-- Streifen genau auf Blizzards Gegenstueck legen, unten um down laenger (Platz fuer die
-- Ressource); fehlt es, mittig um region (w/h groesser)
local function Overlay(parts, blizzard, region, w, h, down)
    if blizzard then
        PlaceSliced(parts, blizzard, 0, 0, 0, 0, down)
    else
        PlaceSliced(parts, region, -w / 2, h / 2, w / 2, -h / 2, down)
    end
end

local function CanAttackTarget()
    local ok, can = pcall(function() return UnitCanAttack("player", "target") == true end)
    return ok and can
end

local function TargetPlateFrame()
    if not C_NamePlate or not UnitExists("target") or UnitIsUnit("target", "player") then return nil end
    if not CanAttackTarget() then return nil end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, "target")
    if not ok or not plate or (plate.IsForbidden and plate:IsForbidden()) then return nil end
    local uf = plate.UnitFrame
    if not uf or not uf.HealthBarsContainer or not uf.HealthBarsContainer.healthBar then return nil end
    return plate
end

-- Blizzard faerbt den Balken neu (Reaktion aendert sich): Farbe mitnehmen. Einmal je Balken
local function OnBlizzardColor(self)
    if P and P.hb == self then CopyColor() end
end

------------------------------------------------------------------------
-- Wichtige Zauber: Blizzard zeigt am (bei uns unsichtbaren) Zauberbalken ImportantCastIndicator;
-- wir folgen dessen Sichtbarkeit. Der Wert koennte secret sein: dann ueber SetAlphaFromBoolean
------------------------------------------------------------------------
-- region (dicke Schweife bzw. "!") ein-/ausblenden wie Blizzards Hinweis
local function FollowIndicator(region, ind)
    if pcall(function() region:SetShown(ind:IsShown() == true) end) then
        region:SetAlpha(1)
        return
    end
    region:Show()
    if not pcall(function() region:SetAlphaFromBoolean(ind:IsShown(), 1, 0) end) then region:Hide() end
end

local function SyncImportant()
    local cb = P.blizzCast
    local ind = cb and cb.ImportantCastIndicator
    if not ind or not P.cast:IsShown() then -- kein Hinweis bzw. kein Zauber
        P.important:Hide()
        P.importantMark:Hide()
        return
    end
    FollowIndicator(P.important, ind)
    FollowIndicator(P.importantMark, ind)
end

-- Blizzard blendet den Hinweis ein/aus: gleich mitziehen. Haken einmal je Hinweis (Plaketten werden
-- wiederverwendet), wirkt nur fuer den Zauberbalken unserer Plakette
local function OnImportantChanged(self)
    if P and P.blizzCast and P.blizzCast.ImportantCastIndicator == self then SyncImportant() end
end

local function HookImportant(cb)
    local ind = cb and cb.ImportantCastIndicator
    if not ind or ind.slimHooked then return end
    ind.slimHooked = true
    for _, m in ipairs({ "Show", "Hide", "SetShown" }) do pcall(hooksecurefunc, ind, m, OnImportantChanged) end
end

-- Zaubername (koennte secret sein: nur an SetText gereicht); Dauer-Objekt sagt, ob Cast oder Kanal
local function SetSpellNameRaw(fs)
    if UnitCastingDuration and UnitCastingDuration("target") then
        fs:SetText((UnitCastingInfo("target")))
    else
        fs:SetText((UnitChannelInfo("target")))
    end
end

local function RefreshSpellName()
    local fs = P.cast.spell
    if not pcall(SetSpellNameRaw, fs) then fs:SetText("") end
end

-- Zauber neu: Blizzard setzt den Hinweis evtl. erst nach uns -> auch einen Frame spaeter abgleichen
local function RefreshCast()
    UpdateCast(castF)
    RefreshSpellName()
    SyncImportant()
    C_Timer.After(0, function() if P.plate then SyncImportant() end end)
end

------------------------------------------------------------------------
-- Stil: Blizzards Grafiken oder schlicht (DB.plateFlat); P.style = true fuer schlicht
------------------------------------------------------------------------
-- Gegen Flimmern beim Bewegen (die Plakette steht auf Pixel-Bruchteilen, die duennen Linien des
-- schlichten Stils springen zwischen Pixeln): Rahmen als eine Ebene zeichnen und das Layout auf
-- ganze Pixel runden - wie in der alten Fassung (Platynator macht es auch so). Blizzards Stil
-- flimmert nicht (dicke, weiche Grafiken), dort bleibt die Rundung aus.
local function PixelSnap(on)
    if P.SetFlattensRenderLayers then pcall(P.SetFlattensRenderLayers, P, on) end
    if PixelUtil and PixelUtil.SetRoundLayoutToNearestPixelRecursively then
        pcall(PixelUtil.SetRoundLayoutToNearestPixelRecursively, P, on)
    end
end

local function ApplyStyle(flat)
    P.style = flat
    PixelSnap(flat)
    local tex = flat and GRADIENT or BAR_ATLAS
    for _, bar in ipairs({ P.hp, P.pp, P.me }) do
        if not pcall(bar.SetStatusBarTexture, bar, tex) then bar:SetStatusBarTexture(FLAT) end
    end
    for _, t in ipairs(P.hp.bg) do t:SetShown(not flat) end
    P.hp.selected:SetShown(not flat)
    P.level.box:SetShown(not flat)
    ShowFlat(P, flat)
    if P.combo then
        for _, seg in ipairs(P.combo.segs) do
            seg:SetStatusBarColor(TRI_FULL[1], TRI_FULL[2], TRI_FULL[3])
            if flat then seg:GetStatusBarTexture():SetGradient("VERTICAL", TRI_BOTTOM_FLAT, TRI_TOP_FLAT) end
        end
    end
    SetFontLike(P.name, flat and FLAT_NAME_FONT or NAME_FONT)
    SetFontLike(P.level.text, flat and FLAT_LEVEL_FONT or LEVEL_FONT)
end

local function Detach()
    RestoreBlizzard()
    P:Hide()
    P:SetParent(UIParent)
    P:ClearAllPoints()
    P.plate, P.hb, P.blizzCast = nil, nil, nil
end

local function Attach(plate)
    RestoreBlizzard() -- vorige Plakette wieder wie Blizzard sie zeichnet
    local uf = plate.UnitFrame
    local hb = uf.HealthBarsContainer.healthBar
    local ok = pcall(function()
        P:SetParent(uf)
        P:ClearAllPoints()
        P:SetAllPoints(uf)
        P:SetFrameLevel(uf:GetFrameLevel() + 60) -- ueber Blizzards Stufe (Level 52)
        P.castClip:SetFrameLevel(P.pp:GetFrameLevel() + 1) -- Zauber-Reflex ueber den Balken
        P.art:SetFrameLevel(P.pp:GetFrameLevel() + 2) -- Rahmen ueber Leben und Ressource
        ApplyStyle(DB.plateFlat == true)
        if P.style then
            PlaceFlat(P, hb, BELOW) -- schlichter Stil: Rahmen um alle Balken
        else
            P.hp:ClearAllPoints()
            P.hp:SetAllPoints(hb)
            -- Hintergrund und Auswahlrahmen auf Blizzards (deren Lage ist nicht auslesbar), um die
            -- Ressource darunter verlaengert
            Overlay(P.hp.bg, hb.bgTexture, P.hp, 8, 9, BELOW)
            Stretch(P.hp.selected, hb.selectedBorder, P.hp, 11, 9, BELOW)
            P.name:ClearAllPoints()
            P.name:SetAllPoints(uf.name)
            P.level:ClearAllPoints()
            if uf.PlayerLevelDiffFrame then
                P.level:SetAllPoints(uf.PlayerLevelDiffFrame)
            else
                P.level:SetSize(22, 15)
                P.level:SetPoint("LEFT", hb, "RIGHT", 4, 0)
            end
        end
        if P.combo then
            P.combo:ClearAllPoints()
            if P.style then -- schlicht: schwarzer Rand der Dreiecke direkt am gelben Rand
                P.combo:SetPoint("TOP", P.flat, "BOTTOM", 0, -TRI_RIM)
            else             -- Blizzard: 4 unter dem gelben Rand
                P.combo:SetPoint("TOP", P.hp.selected, "BOTTOM", 0, -TRI_Y)
            end
        end
    end)
    if not ok then return false end
    P.plate, P.hb = plate, hb
    if not hb.slimColorHooked then
        hb.slimColorHooked = true
        pcall(hooksecurefunc, hb, "SetStatusBarColor", OnBlizzardColor)
    end
    HideBlizzard(hb)
    HideBlizzard(uf.name)
    HideBlizzard(uf.PlayerLevelDiffFrame)
    HideBlizzard(uf.LevelFrame)
    WatchLevelColor(uf, function() if P.plate == plate then RefreshLevel() end end)
    P.blizzCast = uf.CastBarsContainer and uf.CastBarsContainer.castBar
    HookImportant(P.blizzCast)
    HideBlizzard(P.blizzCast) -- Zauber: unser Reflex
    return true
end

local function ShowPlate()
    CopyColor()
    RefreshHealth()
    SizeMarks()
    RefreshPower()
    RefreshMyHealth()
    RefreshComboPoints()
    RefreshName()
    RefreshLevel()
    RefreshCast()
    ShowText()
    P:Show()
end

local function RefreshOwnPlate()
    local plate = DB.targetPlate ~= false and TargetPlateFrame()
    if not plate then Detach() return end
    -- neue Plakette oder Stil umgeschaltet: neu anhaengen
    if (plate ~= P.plate or (P.style == true) ~= (DB.plateFlat == true)) and not Attach(plate) then Detach() return end
    ShowPlate()
end

-- Die anderen Plaketten (PlatesFlat.lua) teilen sich Blizzards Teile mit uns: erst die dort
-- abnehmen, die nicht mehr passen (v. a. die des neuen Ziels), dann unsere, dann dort anhaengen
-- (auch an die Plakette des vorigen Ziels)
local function RefreshTargetPlate()
    if not P then return end
    ns.RefreshOtherPlates(P.plate, false)
    RefreshOwnPlate()
    ns.RefreshOtherPlates(P.plate, true)
end

------------------------------------------------------------------------
-- Events (pcall: Events, die der Client nicht kennt, auslassen)
------------------------------------------------------------------------
local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED",
                     "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_COMBO_POINTS",
                     "UPDATE_SHAPESHIFT_FORM" }) do
    pcall(events.RegisterEvent, events, e)
end
for _, e in ipairs({ "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_CLASSIFICATION_CHANGED", "UNIT_FACTION" }) do
    pcall(events.RegisterUnitEvent, events, e, "target")
end
for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH" }) do -- Ziel und ich
    pcall(events.RegisterUnitEvent, events, e, "target", "player")
end
local CAST_EVENT = {}
for _, e in ipairs(CAST_EVENTS) do
    CAST_EVENT[e] = true
    pcall(events.RegisterUnitEvent, events, e, "target")
end
local POWER_EVENTS = { UNIT_POWER_FREQUENT = true, UNIT_POWER_UPDATE = true, UNIT_MAXPOWER = true, UNIT_DISPLAYPOWER = true }
for e in pairs(POWER_EVENTS) do pcall(events.RegisterUnitEvent, events, e, "player") end

events:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_LOGIN" then
        DB.plateDump = nil -- Mitschnitt von Blizzards Plakette (Vorlage) wieder weg
        Build()
    end
    if not P then return end
    if CAST_EVENT[event] then
        if P.plate then RefreshCast() end
    elseif POWER_EVENTS[event] or event == "PLAYER_COMBO_POINTS" or event == "UPDATE_SHAPESHIFT_FORM" then
        if P.plate then -- Combopunkte zaehlen auch als Ressource (UNIT_POWER_UPDATE)
            RefreshPower()
            RefreshComboPoints()
        end
    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        if P.plate then
            if unit == "player" then RefreshMyHealth() else RefreshHealth() end
        end
    elseif event == "UNIT_NAME_UPDATE" then
        if P.plate then RefreshName() end
    elseif event == "UNIT_LEVEL" or event == "UNIT_CLASSIFICATION_CHANGED" then
        if P.plate then RefreshLevel() end
    else
        -- Zielwechsel, Plakette kommt/geht, Fraktion (angreifbar geworden): neu anhaengen bzw. abnehmen
        RefreshTargetPlate()
    end
end)

------------------------------------------------------------------------
-- Restzeit-Zahlen auf den Debuff-Icons aller Plaketten aus (die Aktionsleisten behalten ihre).
-- Blizzard legt die Icons bei Bedarf an: nach neuer Plakette bzw. geaenderten Auren einen Frame
-- spaeter alle Cooldowns im AurasFrame suchen
------------------------------------------------------------------------
local function HideNumbers(obj, depth)
    if obj.IsForbidden and obj:IsForbidden() then return end
    if obj:GetObjectType() == "Cooldown" then
        pcall(obj.SetHideCountdownNumbers, obj, true) -- jedes Mal: Blizzard koennte es zuruecksetzen
    end
    if depth > 0 then
        for _, c in ipairs({ obj:GetChildren() }) do HideNumbers(c, depth - 1) end
    end
end

local pendingPlates = {}
local function ScanPlates()
    for unit in pairs(pendingPlates) do
        pendingPlates[unit] = nil
        local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
        local auras = ok and plate and not (plate.IsForbidden and plate:IsForbidden())
            and plate.UnitFrame and plate.UnitFrame.AurasFrame
        if auras then pcall(HideNumbers, auras, 4) end
    end
end

local auraEvents = CreateFrame("Frame")
pcall(auraEvents.RegisterEvent, auraEvents, "NAME_PLATE_UNIT_ADDED")
pcall(auraEvents.RegisterEvent, auraEvents, "UNIT_AURA")
auraEvents:SetScript("OnEvent", function(_, _, unit)
    if not C_NamePlate or type(unit) ~= "string" or unit:sub(1, 9) ~= "nameplate" then return end
    if not next(pendingPlates) then C_Timer.After(0, ScanPlates) end
    pendingPlates[unit] = true
end)

-- fuer die anderen Dateien
ns.RefreshTargetPlate = RefreshTargetPlate
