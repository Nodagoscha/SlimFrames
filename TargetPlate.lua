-- SlimFrames: eigene Plakette fuer das Ziel, ueber Blizzards Namensplakette gelegt
--   Von oben nach unten: eigene Debuffs als Balken (wie die My-DoTs am Target-Frame), im Rahmen
--   oben die Feenfeuer-Leiste (obere Schneide, lila, ohne Icon, laeuft ab; leer und dunkel ohne
--   Feenfeuer - wie die Dornen-Leiste im Player-Frame), Lebensbalken
--   (auf Blizzards Lebensbalken, etwas hoeher, mit unserer Textur, mittig Name, rechts Stufe in
--   Schwierigkeitsfarbe, "+" fuer Elite, "??" wie Blizzards Totenkopf), eigene Ressource (Energie,
--   Mana, Wut ... in der Farbe des Player-Frames), direkt darunter die Combopunkte als Dreiecke mit
--   der Spitze nach unten (nur Schurke bzw. Druide in Katze, wie ComboPoints.lua), ganz unten der
--   Zauberbalken (rutscht hoch ohne Dreiecke).
--   Links neben dem Lebensbalken das Raidsymbol (Totenkopf, Kreuz ...; Markers.lua zeichnet es).
--   Blizzards Lebens- und Zauberbalken, Name, Stufe, Raidsymbol und Debuff-Icons (BuffFrame) werden unsichtbar
--   (Alpha 0), solange wir an der Plakette haengen; die Zielmarkierung bleibt Blizzards.
--   Nur angreifbare Ziele; verbotene Plaketten (IsForbidden) werden ausgelassen.
--
--   Haengt als Kind an Blizzards Plakette (blendet und skaliert mit ihr) und wandert beim Zielwechsel
--   an die neue Plakette. Gegen Flimmern (die Plakette bewegt sich in Pixel-Bruchteilen, jedes Teil
--   und die Schrift rasteten einzeln ein) wie Platynator: SetFlattensRenderLayers(true) zeichnet den
--   Rahmen mit allen Teilen als eine Ebene, alles bewegt sich gemeinsam; dazu wird das Layout auf
--   Pixel gerundet (RoundToPixels), sonst flimmern die feinen Schneiden der Klingen-Texturen. Groessen in Plaketten-
--   Einheiten, auf ganze Einheiten gerundet (Layout).
--
--   Werte koennten secret sein: nur an StatusBars gereicht, Aufrufe in pcall. Die Dreiecke sind
--   StatusBars mit Dreiecks-Maske (Media\Dreieck.tga) und Min/Max i-1..i: gefuellt = ganzes
--   Dreieck, sonst leer.
--   Die Debuff-Balken zeichnet Blizzards AuraContainer (Dots.lua); er wird beim ersten Anhaengen
--   gebaut, weil erst dann die Breite der Plakette bekannt ist (gilt danach bis /reload).
--   Ein/Aus: DB.targetPlate, Name und Stufe: DB.targetPlateText (Config.lua). RefreshTargetPlate() (Config.lua, UnitFrame.lua)
--   Testmodus: frei ueber der Bildschirmmitte mit den Beispielwerten aus TEST.target (Name, Leben,
--   Totenkopf, Zauber, Combopunkte, Debuffs als eigene Testbalken statt des AuraContainers).

local ADDON, ns = ...
local S = ns.state
local BarColor, CAST_EVENTS, DB, HealthColor, PP_H, PowerColor, TEST = ns.BarColor, ns.CAST_EVENTS, ns.DB, ns.HealthColor, ns.PP_H, ns.PowerColor, ns.TEST -- Core.lua
local AddBarBg, FontPath, RolePath, ShadeBarBg = ns.AddBarBg, ns.FontPath, ns.RolePath, ns.ShadeBarBg -- Media.lua
local ShowRaidIcon, UpdateRaidIcon = ns.ShowRaidIcon, ns.UpdateRaidIcon -- Markers.lua
local IsElite, IsSkull, UpdateCast = ns.IsElite, ns.IsSkull, ns.UpdateCast -- Bars.lua
local CreateNativeDots, DOT_COLOR, DOT_EXCLUDE, RefreshNativeDots = ns.CreateNativeDots, ns.DOT_COLOR, ns.DOT_EXCLUDE, ns.RefreshNativeDots -- Dots.lua
local COMBO_COLOR, ComboWanted, HasCombo, SetLiveCombo = ns.COMBO_COLOR, ns.ComboWanted, ns.HasCombo, ns.SetLiveCombo -- ComboPoints.lua

local BAR_H = PP_H - 1 -- Hoehe der Ressourcenleiste (die Plakette ist klein)
local CAST_H = 6
local HP_EXTRA = 6 -- so viel hoeher als Blizzards Lebensbalken (waechst nach oben)
local NAME_SIZE = 9
local RAID_ICON = 16 -- Groesse des Raidsymbols links neben dem Lebensbalken
local LEVEL_W = 20 -- Platz fuer die Stufe rechts; links bleibt gleich viel frei, damit der Name mittig steht
local CAST_COLOR = { 0.95, 0.75, 0.2 } -- wie der Zauberbalken am Target-Frame
local COMBO_MAX = 5
local TRI_W, TRI_H, TRI_GAP = 8, 5, 3 -- Breite, Hoehe und Abstand der Combo-Dreiecke
local DEBUFF_MAX, DEBUFF_H, DEBUFF_GAP = 3, 4, 1 -- Debuff-Balken: hoechstens 3, Balken und Icon 4 hoch, 1 Abstand
-- Feenfeuer (auch Tiergestalt): eigene Linie ohne Icon direkt ueber dem Rahmen, lila wie das Icon;
-- die uebrigen Debuffs stapeln sich darueber. Alle Raenge und Varianten.
local FF_COLOR = { 0.85, 0.40, 1.00 }
local FF_IDS = {
    [770] = true, [778] = true, [9749] = true, [9907] = true, [26993] = true, [48475] = true, -- Feenfeuer
    [16857] = true, [17390] = true, [17391] = true, [17392] = true, [27011] = true, [48476] = true, -- (Tiergestalt)
    [91565] = true, [102355] = true, -- Debuff ab Cataclysm, Feenschwarm
}
local DEFAULT_W = 110 -- Breite, falls die Plakette (noch) keine meldet
local TEST_HB_H, TEST_Y = 8, 140 -- Testmodus: Hoehe von Blizzards Lebensbalken, Abstand ueber der Bildschirmmitte
local WHITE = "Interface\\Buttons\\WHITE8X8"
local TRIANGLE = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Dreieck" -- Alpha-Maske, Spitze unten

-- bar: Rahmen um Leben + Ressource; bar.unit ("target", fuer Markers.lua), bar.raidIcon, bar.hp, bar.name, bar.level, bar.pp, bar.cast, bar.combo (nur Schurke/Druide),
-- bar.debuffs (Halter der Debuff-Balken), bar.plate (aktuelle Plakette), bar.hidden (Blizzard-Teile),
-- bar.testDots (Debuff-Testbalken, beim ersten Testmodus gebaut)
local bar
local castF = { unit = "target" } -- fuer UpdateCast (Bars.lua): .cast, .unit

------------------------------------------------------------------------
-- Bauen
------------------------------------------------------------------------
local floor = math.floor
local function Round(v) return floor(v + 0.5) end

-- Rahmen samt Kindern als eine Ebene zeichnen (wie Platynator); aeltere Clients kennen es nicht
local function Flatten(frame)
    if frame.SetFlattensRenderLayers then pcall(frame.SetFlattensRenderLayers, frame, true) end
end

-- Ganzes Layout auf Pixel runden (gegen flimmernde Klingen-Schneiden); zusammen mit Flatten soll
-- die Schrift mit der Ebene springen statt gegen den Balken. Auch spaeter dazugekommene Teile
local function RoundToPixels(frame)
    if PixelUtil and PixelUtil.SetRoundLayoutToNearestPixelRecursively then
        pcall(PixelUtil.SetRoundLayoutToNearestPixelRecursively, frame, true)
    end
end

local function NewBar(parent, role)
    local s = CreateFrame("StatusBar", nil, parent)
    s:SetStatusBarTexture((RolePath(role)))
    AddBarBg(s, role)
    return s
end

-- Dreiecks-Maske ueber genau die Flaeche von region
local function Triangle(owner, tex, region)
    local m = owner:CreateMaskTexture()
    m:SetTexture(TRIANGLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:SetAllPoints(region)
    tex:AddMaskTexture(m)
end

-- Ein Combo-Dreieck: schwarzer Rand, dunkles Inneres, rote Fuellung (StatusBar, ganz oder gar nicht)
local function ComboTriangle(c, i)
    local s = CreateFrame("StatusBar", nil, c) -- Groesse und Lage: Layout
    local rim = s:CreateTexture(nil, "BACKGROUND", nil, -1)
    rim:SetPoint("TOPLEFT", -1, 1)
    rim:SetPoint("BOTTOMRIGHT", 1, -2) -- an der Spitze etwas mehr, damit der Rand rundum gleich wirkt
    rim:SetColorTexture(0, 0, 0, 0.85)
    Triangle(s, rim, rim)
    local bg = s:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.12, 0.12, 0.12, 0.9)
    Triangle(s, bg, s)
    s:SetStatusBarTexture(WHITE)
    s:SetStatusBarColor(COMBO_COLOR[1], COMBO_COLOR[2], COMBO_COLOR[3])
    Triangle(s, s:GetStatusBarTexture(), s)
    s:SetMinMaxValues(i - 1, i) -- wie ComboPoints.lua: alle Dreiecke bekommen denselben Wert
    s:SetValue(0)
    return s
end

local function Build()
    bar = CreateFrame("Frame", nil, UIParent)
    bar:Hide()
    bar.hidden = {}
    Flatten(bar)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints()
    bar.bg:SetColorTexture(0, 0, 0, 0.65) -- 1-px-Rand und Fuge wie an den Frames
    -- Ressource unten (untere Schneide), Leben darueber bis zum oberen Rand - wie am Target-Frame
    bar.pp = NewBar(bar, "pp")
    bar.pp:SetPoint("BOTTOMLEFT", 1, 1)
    bar.pp:SetPoint("BOTTOMRIGHT", -1, 1) -- Hoehe: Layout
    -- Feenfeuer-Leiste oben im Rahmen: leerer dunkler Balken (obere Schneide), den Balken darin
    -- zeichnet der AuraContainer (bar.ff, BuildDebuffs); Hoehe wie die Ressource (Layout)
    bar.ffBg = bar:CreateTexture(nil, "BORDER")
    bar.ffBg:SetPoint("TOPLEFT", 1, -1)
    bar.ffBg:SetPoint("TOPRIGHT", -1, -1)
    bar.ffBg.slimRole = "top"
    ShadeBarBg(bar.ffBg)
    -- Leben dazwischen (Kehle wie im Player-Frame mit oberem Balken)
    bar.hp = NewBar(bar, "hp")
    bar.hp:SetPoint("TOPLEFT", bar.ffBg, "BOTTOMLEFT")
    bar.hp:SetPoint("BOTTOMRIGHT", bar.pp, "TOPRIGHT", 0, 1)
    -- Stufe im Lebensbalken rechts, Name mittig (links und rechts LEVEL_W frei); zu lang wird abgeschnitten
    -- (Lage und Schriftgroesse: Layout)
    bar.level = bar.hp:CreateFontString(nil, "OVERLAY")
    bar.level:SetJustifyH("RIGHT")
    bar.level:SetJustifyV("MIDDLE")
    bar.name = bar.hp:CreateFontString(nil, "OVERLAY")
    bar.name:SetJustifyH("CENTER")
    bar.name:SetJustifyV("MIDDLE")
    bar.name:SetWordWrap(false)
    -- Raidsymbol links neben dem Lebensbalken, mittig zu ihm (Update-/ShowRaidIcon: Markers.lua)
    bar.unit = "target"
    bar.raidIcon = bar:CreateTexture(nil, "OVERLAY")
    bar.raidIcon:SetSize(RAID_ICON, RAID_ICON)
    bar.raidIcon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    bar.raidIcon:SetPoint("RIGHT", bar.hp, "LEFT", -3, 0)
    bar.raidIcon:Hide()
    -- Zauberbalken ganz unten (Lage: PlaceCast)
    bar.cast = NewBar(bar)
    bar.cast:SetStatusBarColor(CAST_COLOR[1], CAST_COLOR[2], CAST_COLOR[3])
    bar.cast:Hide()
    castF.cast = bar.cast
    -- Halter der Debuff-Balken ueber dem Rahmen (Inhalt beim ersten Anhaengen)
    bar.debuffs = CreateFrame("Frame", nil, bar)
    bar.debuffs:SetHeight(1)
    bar.debuffs:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 1, 0)
    Flatten(bar.debuffs)
    if not HasCombo() then return end
    -- Combo-Dreiecke mittig direkt unter dem Rahmen (unter der Ressource; Lage: Layout)
    local c = CreateFrame("Frame", nil, bar)
    c.segs = {}
    for i = 1, COMBO_MAX do c.segs[i] = ComboTriangle(c, i) end
    c:Hide()
    bar.combo = c
end

-- Debuff-Balken bauen, sobald die Breite der Plakette bekannt ist (Icon + Balken = Lebensbalken),
-- dazu die Feenfeuer-Leiste im Rahmen (eigener Halter, inline wie die Dornen im Player-Frame)
local function BuildDebuffs(w, h, ffH)
    local d = bar.debuffs
    if d.dotContainers then return end
    if not w or w <= 0 then w = DEFAULT_W end
    d:SetWidth(w)
    d.unit, d.dotW, d.dotInset, d.dotMax, d.dotH = "target", w, 0, DEBUFF_MAX, h
    d.dotMirrored, d.dotGap = false, DEBUFF_GAP
    local others = {}
    for id in pairs(DOT_EXCLUDE) do others[id] = true end
    for id in pairs(FF_IDS) do others[id] = true end
    d.dotCandidates = { excludeSpellIDs = others } -- Farbe: My-DoTs gruen
    CreateNativeDots(d)
    local ff = CreateFrame("Frame", nil, bar)
    ff:SetAllPoints(bar)
    ff.unit, ff.dotW, ff.dotH, ff.dotMax = "target", w, ffH, 1
    ff.dotInline, ff.dotNoIcon, ff.dotMirrored = true, true, false
    ff.dotColor, ff.dotCandidates = FF_COLOR, { includeSpellIDs = FF_IDS }
    CreateNativeDots(ff)
    bar.ff = ff
end

------------------------------------------------------------------------
-- Werte
------------------------------------------------------------------------
local function RefreshPower()
    local pp = bar.pp
    pp:SetStatusBarColor(PowerColor("player"))
    if not pcall(function()
        pp:SetMinMaxValues(0, UnitPowerMax("player"))
        pp:SetValue(UnitPower("player"))
    end) then pp:SetValue(0) end
end

local function RefreshName()
    if not pcall(bar.name.SetText, bar.name, UnitName("target")) then bar.name:SetText("") end
end

-- Stufe in Blizzards Schwierigkeitsfarbe (grau ... rot), "+" fuer Elite; "??" rot wie der Totenkopf
local function SetLevelRaw(fs)
    local level = UnitEffectiveLevel and UnitEffectiveLevel("target") or UnitLevel("target")
    fs:SetFormattedText(IsElite("target") and "%d+" or "%d", level)
    local c = GetCreatureDifficultyColor and GetCreatureDifficultyColor(level) or GetQuestDifficultyColor(level)
    fs:SetTextColor(c.r, c.g, c.b)
end

local function RefreshLevel()
    local fs = bar.level
    if IsSkull("target") then
        fs:SetText("??")
        fs:SetTextColor(1, 0.1, 0.1)
    elseif not pcall(SetLevelRaw, fs) then
        fs:SetText("")
    end
end

local function RefreshHealth()
    local hp = bar.hp
    hp:SetStatusBarColor(HealthColor("target"))
    pcall(function()
        hp:SetMinMaxValues(0, UnitHealthMax("target"))
        hp:SetValue(UnitHealth("target"))
    end)
end

------------------------------------------------------------------------
-- Zauberbalken unter den Combo-Dreiecken, ohne Dreiecke direkt unter dem Rahmen
------------------------------------------------------------------------
local function PlaceCast()
    local c = bar.combo
    local below = (c and c:IsShown()) and (c:GetHeight() + 3) or 0 -- Dreieck + Rand an der Spitze
    bar.cast:ClearAllPoints()
    bar.cast:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 1, -(below + 2))
    bar.cast:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", -1, -(below + 2))
end

------------------------------------------------------------------------
-- Layout in ganzen Plaketten-Einheiten. w: Breite von Blizzards Lebensbalken; k: Faktor (1)
------------------------------------------------------------------------
local function Layout(w, k)
    local ppH = math.max(2, Round(BAR_H * k))
    local barW = w + 2
    bar.pp:SetHeight(ppH)
    bar.ffBg:SetHeight(ppH)
    bar.cast:SetHeight(math.max(2, Round(CAST_H * k)))
    -- Schrift: Rahmen an den Balkenkanten, Name mittig, Stufe rechts
    local size, lw = math.max(6, Round(NAME_SIZE * k)), Round(LEVEL_W * k)
    for _, fs in ipairs({ bar.name, bar.level }) do fs:SetFont(FontPath(DB.font), size, "OUTLINE") end
    bar.level:ClearAllPoints()
    bar.level:SetPoint("TOPLEFT", bar.hp, "TOPRIGHT", -lw, 0)
    bar.level:SetPoint("BOTTOMRIGHT", bar.hp, "BOTTOMRIGHT", -2, 0)
    bar.name:ClearAllPoints()
    bar.name:SetPoint("TOPLEFT", bar.hp, "TOPLEFT", lw, 0)
    bar.name:SetPoint("BOTTOMRIGHT", bar.hp, "BOTTOMRIGHT", -lw, 0)
    -- Dreiecke: Reihe mittig auf ganzen Einheiten
    local c = bar.combo
    if c then
        local tw, th, gap = Round(TRI_W * k), Round(TRI_H * k), math.max(1, Round(TRI_GAP * k))
        local cw = COMBO_MAX * tw + (COMBO_MAX - 1) * gap
        c:SetSize(cw, th)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", floor((barW - cw) / 2), -1)
        for i, s in ipairs(c.segs) do
            s:SetSize(tw, th)
            s:ClearAllPoints()
            s:SetPoint("TOPLEFT", c, "TOPLEFT", (i - 1) * (tw + gap), 0)
        end
    end
    PlaceCast()
end

-- Combo-Dreiecke zeigen/verstecken und fuellen; der Zauberbalken rutscht mit
local function RefreshComboPoints()
    local c = bar.combo
    if not c then return end
    local show = ComboWanted()
    if show ~= c:IsShown() then
        c:SetShown(show)
        PlaceCast() -- Zauberbalken unter die Dreiecke bzw. wieder hoch
    end
    if show then SetLiveCombo(c) end
end

------------------------------------------------------------------------
-- An die Plakette des Ziels haengen
------------------------------------------------------------------------
-- Nur angreifbare Ziele bekommen unsere Plakette; Freunde behalten Blizzards
local function CanAttackTarget()
    local ok, can = pcall(function() return UnitCanAttack("player", "target") == true end)
    return ok and can
end

local function TargetPlateFrame()
    if not C_NamePlate or not UnitExists("target") or UnitIsUnit("target", "player") then return nil end
    if not CanAttackTarget() then return nil end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, "target")
    if not ok or not plate then return nil end
    if plate.IsForbidden and plate:IsForbidden() then return nil end
    return plate
end

-- Lebens-, Zauberbalken und Debuff-Icons der Blizzard-Plakette (den Namen: UnitFrame.name) (Classic: UnitFrame.healthBar/castBar,
-- Retail: im HealthBarsContainer bzw. CastBarsContainer)
local function HealthBarOf(plate)
    local uf = plate.UnitFrame
    if not uf then return nil end
    return uf.healthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar)
end

local function CastBarOf(plate)
    local uf = plate.UnitFrame
    if not uf then return nil end
    return uf.castBar or (uf.CastBarsContainer and uf.CastBarsContainer.castBar)
end

-- Blizzards Debuff-Icons ueber dem Namen (Restzeit, Stapel); unsere Balken ersetzen sie
local function AurasOf(plate)
    local uf = plate.UnitFrame
    if not uf then return nil end
    return uf.BuffFrame or uf.AurasFrame
end

-- Blizzard setzt Alpha selbst wieder hoch (Zauberbalken beim Start, Einblenden): solange der Teil
-- versteckt sein soll, gleich wieder auf 0. slimSetting verhindert, dass der Haken sich selbst ruft.
local function KeepHidden(self)
    if not self.slimHidden or self.slimSetting then return end
    self.slimSetting = true
    pcall(self.SetAlpha, self, 0)
    self.slimSetting = nil
end

-- Blizzard-Teil unsichtbar machen; Haken einmal je Balken (Plaketten werden wiederverwendet)
local function HideBlizzard(region)
    if not region then return end
    region.slimHidden = true
    pcall(region.SetAlpha, region, 0)
    if not region.slimHooked then
        region.slimHooked = true
        pcall(hooksecurefunc, region, "SetAlpha", KeepHidden)
        if region.HookScript then pcall(region.HookScript, region, "OnShow", KeepHidden) end
    end
    bar.hidden[#bar.hidden + 1] = region
end

local function RestoreBlizzard()
    for i, region in ipairs(bar.hidden) do
        region.slimHidden = nil
        pcall(region.SetAlpha, region, 1)
        bar.hidden[i] = nil
    end
end

-- Blizzards Stufe: Feldname je nach Client verschieden -> alle Teile, deren Name "level" enthaelt.
-- Nichts gefunden: einmal die Feldnamen der Plakette in den Chat (zum Nachtragen)
local levelReported
local function HideLevel(uf)
    local found, keys = false, {}
    for k, v in pairs(uf) do
        if type(k) == "string" and type(v) == "table" and v.SetAlpha then
            keys[#keys + 1] = k
            if k:lower():find("level") then
                HideBlizzard(v)
                found = true
            end
        end
    end
    if not found and not levelReported then
        levelReported = true
        table.sort(keys)
        print("|cffffd200SlimFrames:|r Stufe der Plakette nicht gefunden, Felder: " .. table.concat(keys, ", "))
    end
end

-- Name und Stufe nur mit Option (DB.targetPlateText)
local function ShowText()
    local on = DB.targetPlateText ~= false
    bar.name:SetShown(on)
    bar.level:SetShown(on)
end

-- Werte auf Stand bringen und zeigen
local function ShowBar()
    ShowText()
    RefreshPower()
    RefreshHealth()
    RefreshName()
    RefreshLevel()
    RefreshComboPoints()
    UpdateRaidIcon(bar)
    UpdateCast(castF)
    RefreshNativeDots(bar.debuffs)
    if bar.ff then RefreshNativeDots(bar.ff) end
    RoundToPixels(bar)
    bar:Show()
end

local function Detach()
    RestoreBlizzard()
    bar:Hide()
    bar:SetParent(UIParent)
    bar:ClearAllPoints()
    bar.plate = nil
end

local function Attach(plate)
    RestoreBlizzard() -- vorige Plakette wieder wie Blizzard sie zeichnet
    local hb = HealthBarOf(plate)
    local anchor = hb or plate
    local w = Round(anchor:GetWidth() or 0)
    if w <= 0 then w = DEFAULT_W end
    local ppH = math.max(2, Round(BAR_H))
    local ok = pcall(function()
        bar:SetParent(plate)
        bar:ClearAllPoints()
        -- Leben auf Blizzards Lebensbalken (unten buendig, oben HP_EXTRA hoeher), Rand darum,
        -- Ressource darunter
        bar:SetPoint("TOPLEFT", anchor, "TOPLEFT", -1, 1 + Round(HP_EXTRA) + ppH) -- + Feenfeuer-Leiste
        bar:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 1, -(ppH + 2))
    end)
    if not ok then return false end
    bar.plate = plate
    bar:SetFrameLevel(anchor:GetFrameLevel() + 5)
    HideBlizzard(hb)
    HideBlizzard(CastBarOf(plate))
    HideBlizzard(AurasOf(plate))
    -- Name und Stufe stehen bei uns im Lebensbalken
    local uf = plate.UnitFrame
    if uf then
        HideBlizzard(uf.name)
        HideLevel(uf)
        HideBlizzard(uf.RaidTargetFrame) -- unser Symbol sitzt links am eigenen Balken
    end
    Layout(w, 1)
    BuildDebuffs(w, math.max(3, Round(DEBUFF_H)), ppH)
    return true
end

------------------------------------------------------------------------
-- Testmodus: Plakette frei ueber der Bildschirmmitte mit Beispielwerten (eigene Zahlen, nicht secret)
------------------------------------------------------------------------
-- Ein Debuff-Testbalken wie die echten (Dots.lua): Icon links, Balken rechts, Stapel im Balken
local function TestDebuff(holder, h, col, icon, y)
    local b = NewBar(holder)
    b:SetStatusBarColor(col[1], col[2], col[3])
    b:SetHeight(h)
    local iw = 0
    if icon then
        b.icon = holder:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(h, h)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icon:SetTexture(icon)
        b.icon:SetPoint("BOTTOMLEFT", holder, "TOPLEFT", 0, y)
        iw = h + DEBUFF_GAP
    end
    b:SetPoint("BOTTOMLEFT", holder, "TOPLEFT", iw, y)
    b:SetPoint("BOTTOMRIGHT", holder, "TOPRIGHT", 0, y)
    b:SetMinMaxValues(0, 1)
    return b
end

-- Testbalken bauen: Feenfeuer-Leiste, ueber dem Rahmen die Beispiel-DoTs aus TEST.target.dots
local function BuildTestDots(w)
    local d, h = bar.debuffs, math.max(3, Round(DEBUFF_H))
    if not d.dotContainers then d:SetWidth(w) end -- Breite sonst schon von der echten Plakette
    local ff = NewBar(bar, "top") -- Feenfeuer-Leiste im Rahmen, ueber ffBg
    ff:SetStatusBarColor(FF_COLOR[1], FF_COLOR[2], FF_COLOR[3])
    ff:SetAllPoints(bar.ffBg)
    ff:SetMinMaxValues(0, 1)
    ff:SetValue(0.5)
    local list = { ff }
    local y = DEBUFF_GAP
    for i, t in ipairs(TEST.target.dots or {}) do
        if i > DEBUFF_MAX then break end
        local b = TestDebuff(d, h, DOT_COLOR, t[1], y)
        b:SetValue(t[2])
        if t[3] then
            local fs = b:CreateFontString(nil, "OVERLAY")
            fs:SetFont(FontPath(DB.font), h + 3, "OUTLINE")
            fs:SetPoint("LEFT", 1, 0)
            fs:SetText(t[3])
        end
        list[#list + 1] = b
        y = y + h + DEBUFF_GAP
    end
    bar.testDots = list
end

-- Testbalken zeigen und die echten Container verstecken (bzw. umgekehrt)
local function ShowTestDots(on)
    for _, c in ipairs(bar.debuffs.dotContainers or {}) do c:SetShown(not on) end
    for _, c in ipairs(bar.ff and bar.ff.dotContainers or {}) do c:SetShown(not on) end
    for _, b in ipairs(bar.testDots or {}) do
        b:SetShown(on)
        if b.icon then b.icon:SetShown(on) end
    end
end

local function ShowTest()
    RestoreBlizzard()
    bar.plate = nil
    local w, ppH = DEFAULT_W, math.max(2, Round(BAR_H))
    bar:SetParent(UIParent)
    bar:ClearAllPoints()
    bar:SetSize(w + 2, TEST_HB_H + 1 + Round(HP_EXTRA) + 2 * ppH + 2) -- wie Attach um Blizzards Lebensbalken
    bar:SetPoint("CENTER", UIParent, "CENTER", 0, TEST_Y)
    Layout(w, 1)
    ShowText()
    if not bar.testDots then BuildTestDots(w) end
    ShowTestDots(true)
    local t = TEST.target
    bar.hp:SetStatusBarColor(BarColor(nil, t.reaction))
    bar.hp:SetMinMaxValues(0, 1)
    bar.hp:SetValue(t.hp)
    bar.pp:SetStatusBarColor(PowerColor("player"))
    bar.pp:SetMinMaxValues(0, 1)
    bar.pp:SetValue(TEST.player.pp)
    bar.name:SetText(t.name)
    ShowRaidIcon(bar, t.raidIcon)
    if t.skull then
        bar.level:SetText("??")
        bar.level:SetTextColor(1, 0.1, 0.1)
    else
        bar.level:SetText(t.elite and "60+" or "60")
        bar.level:SetTextColor(1, 0.82, 0)
    end
    local c = bar.combo
    if c then
        c:Show()
        for _, s in ipairs(c.segs) do s:SetValue(t.combo or 3) end
    end
    PlaceCast()
    bar.cast:SetMinMaxValues(0, 1)
    bar.cast:SetValue(t.cast)
    bar.cast:Show()
    RoundToPixels(bar)
    bar:Show()
end

local function RefreshTargetPlate()
    if not bar then return end
    if S.testMode and DB.targetPlate ~= false then ShowTest() return end
    if bar.testDots then ShowTestDots(false) end
    local plate = DB.targetPlate ~= false and TargetPlateFrame()
    if not plate then Detach() return end
    if plate ~= bar.plate and not Attach(plate) then Detach() return end
    ShowBar()
end

------------------------------------------------------------------------
-- Events (eigener Frame; pcall: Events, die der Client nicht kennt, auslassen)
------------------------------------------------------------------------
local events = CreateFrame("Frame")
local POWER_EVENTS = { UNIT_POWER_FREQUENT = true, UNIT_MAXPOWER = true, UNIT_DISPLAYPOWER = true }
local HEALTH_EVENTS = { UNIT_HEALTH = true, UNIT_MAXHEALTH = true }
local NAME_EVENT = "UNIT_NAME_UPDATE"
local CAST_EVENT = {}
for _, e in ipairs(CAST_EVENTS) do CAST_EVENT[e] = true end

for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED",
                     "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_COMBO_POINTS",
                     "UPDATE_SHAPESHIFT_FORM", "RAID_TARGET_UPDATE" }) do
    pcall(events.RegisterEvent, events, e)
end
for _, e in ipairs({ "UNIT_POWER_FREQUENT", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
    pcall(events.RegisterUnitEvent, events, e, "player")
end
for e in pairs(HEALTH_EVENTS) do pcall(events.RegisterUnitEvent, events, e, "target") end
for e in pairs(CAST_EVENT) do pcall(events.RegisterUnitEvent, events, e, "target") end
pcall(events.RegisterUnitEvent, events, NAME_EVENT, "target")
pcall(events.RegisterUnitEvent, events, "UNIT_LEVEL", "target")
pcall(events.RegisterUnitEvent, events, "UNIT_CLASSIFICATION_CHANGED", "target")
pcall(events.RegisterUnitEvent, events, "UNIT_FACTION", "target") -- angreifbar geworden (Duell, PvP)

events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then Build() end
    if not bar then return end
    if POWER_EVENTS[event] then
        if bar.plate then RefreshPower() end
    elseif HEALTH_EVENTS[event] then
        if bar.plate then RefreshHealth() end
    elseif event == NAME_EVENT then
        if bar.plate then RefreshName() end
    elseif event == "UNIT_LEVEL" or event == "UNIT_CLASSIFICATION_CHANGED" then
        if bar.plate then RefreshLevel() end
    elseif event == "RAID_TARGET_UPDATE" then
        if bar.plate then UpdateRaidIcon(bar) end
    elseif CAST_EVENT[event] then
        if bar.plate then UpdateCast(castF) end
    elseif event == "UNIT_POWER_UPDATE" or event == "PLAYER_COMBO_POINTS" then
        if bar.plate then RefreshComboPoints() end
    else
        -- Zielwechsel, Plakette kommt/geht, Formwechsel, Fraktion: neu anhaengen bzw. abnehmen
        RefreshTargetPlate()
    end
end)

-- fuer die anderen Dateien
ns.RefreshTargetPlate = RefreshTargetPlate
