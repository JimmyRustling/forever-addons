if EUI_CLIENT_BLOCKED then return end
-- Forever Refinements owns its namespace. Other addons configure it only through its saved settings
-- and its public functions; nothing here reads another addon's namespace.
local addon, namespace = ...
_G.FHKEllesmereNS = namespace
_G.FHKEllesmereNS.RefinementsVersion = '1.9.5'
_G.FHKEllesmereNS.RefinementsMediaRoot = _G.FHKEllesmereNS.RefinementsMediaRoot or
    ('Interface\\AddOns\\' .. addon .. '\\media\\')
-- Semantic gameplay colours (audit F19). One meaning per token; modules read
-- these instead of their own literals. Precedence: ELLESMERE_STYLE_GUIDE.md.
_G.FHKEllesmereNS.Colours = _G.FHKEllesmereNS.Colours or {
    text = {.96, .945, .925},        -- calm health/value text
    resourceText = {.87, .91, .96},  -- calm resource text
    -- Warning family taken from WoW itself (QuestDifficultyColors, NORMAL_FONT_COLOR),
    -- so it reads like the game's own yellow/orange/red. Text and lines use these
    -- bright values; bar fills use the deeper health* values below.
    caution = {1, .82, 0},           -- WoW gold: health 40 %, approaching the deadzone, low ammo
    worry = {1, .5, .25},            -- WoW orange: health 25 %
    danger = {1, .3, .25},           -- WoW red, lifted for dark backgrounds: critical health, deadzone
    -- Fills: the same three as saturated icon-art tones, deep enough for white
    -- text (3.1, 4.3 and 6.0 : 1). Lightness also steps down (L* 57, 48, 39), so
    -- the ramp still reads for red-green colour blindness. The gold is Forever's bronze.
    healthMid = {.878, .647, .149},  -- sunflower #E0A526 at 50 % (one gold: also neutral; player, 2026-10-08)
    healthLow = {.717, .338, .086},  -- burnt orange #B75616 at 25 %
    healthCritical = {.695, .137, .097}, -- crimson #B12319 at 0 %
    alert = {1, .27, .27},           -- urgent warnings (critical ammo, combat aspects)
    damage = {.86, .18, .16},        -- health just lost (damage flash)
    -- Attack identities. Bright values for icons, rings and lines over the world;
    -- *Fill values for bars that carry outlined white labels (3 : 1, L* 58).
    -- Ranged jade and melee violet stay distinct from health and warning hues.
    shoot = {.25, .84, .66},         -- in ranged range, Auto Shot (bright jade #40D6A8)
    shootFill = {.183, .615, .483},  -- Auto Shot bar fill #2F9D7B
    -- Bright state set shares one perceived lightness (OKLCH L ~0.74-0.88) so no
    -- state reads heavier than another; violet lifted from #C45CFF (L 0.67) to
    -- match jade and stay clear on dark forest ground (7.6 : 1 on the track).
    melee = {199/255, 135/255, 1},   -- violet #C787FF: melee range, swing and ready
    meleeFill = {.762, .358, .991},   -- violet fill #C25BFD under outlined labels
    -- Your casts are rose (player: "we can change the colour of the cast bar"):
    -- the blue matched mana 8 units away. Measured: at least 13.8 dE OKLab from
    -- every neighbour, and still distinct for protan/deutan vision.
    cast = {1, .435, .694},          -- rose #FF6FB1: cast ring, world cues (7.4 : 1 on the track)
    castFill = {254/255, 81/255, 164/255}, -- rose fill #FE51A4 at the 3 : 1 white-label cap
    -- Retry has its own colour (player, 2026-10-03): acid lime. Measured at least
    -- 14 dE OKLab from every token (20 from jade beside it), also for protan and
    -- deutan vision. Its bar keeps white outlined labels (player: dark text read badly).
    retry = {198/255, 1, 61/255},      -- acid lime #C6FF3D: ring, icon, cue text
    retryFill = {184/255, 235/255, 46/255}, -- lime fill #B8EB2E under white outlined labels
    -- Coloured preset reaction fills: deep WoW red / gold / green for white text.
    reactionHostile = {.784, .188, .165}, -- #C8302A, lifted to sit with the 3 : 1 fills
    reactionNeutral = {.878, .647, .149}, -- sunflower #E0A526 (player, 2026-10-08; was olive #C5A100), as the 50 % stop
    reactionFriendly = {.20, .55, .22},  -- #338C38
    reactionTapped = {.42, .42, .42},
    neutral = {.62, .66, .70},       -- no action available: out of range (35+), unknown range
    quiet = {.25, .26, .29},         -- present but not actionable now (melee ready while shooting)
    mergedSwing = {.25, .26, .29},   -- Combined Bar fill while melee and Auto Shot both cool (G-NEW-6; quiet's value)
    -- Show Plant Time (H-NEW-9): the Auto Shot ring's stand-still arc. Still: pale jade, clear on the jade sweep;
    -- Moving: caution gold, the hue of Ellesmere's own STILL zone (never red: red means danger only).
    plantStill = {.85, 1, .95},
    plantMoving = {1, .82, 0},
    plantPhase = {1, .82, 0},        -- Show Plant Phase (H-NEW-9 Amendment A): the Ranged bar's plant phase; caution gold, never red
    questXP = {1, .82, 0},           -- pending quest XP
    xpFill = {118/255,45/255,178/255}, -- earned XP: deep electric violet
    xpAccent = {196/255,92/255,1},
    xpRestedFill = {20/255,110/255,134/255}, -- rested bonus: deep Mage cyan-blue
    xpRestedAccent = {63/255,199/255,235/255},
    quest = {1, .82, 0},             -- quest objective count on nameplates
    happy = {.30, .85, .30}, content = {1, .82, 0}, unhappy = {1, .3, .25}, -- pet mood, WoW green/gold/red
    -- Player-selectable element colours (each has a swatch in its own options section).
    rarityElite = {1, 215/255, 154/255},  -- elite / boss level text and level box
    rarityRare = {197/255, 204/255, 214/255}, -- rare / rare elite
    aggroYou = {1, .82, 0},          -- nameplate edge: the mob is attacking you
    aggroPet = {.30, .85, .30},      -- nameplate edge: the mob is attacking your pet
    mirrorBreath = {.25, .6, 1},     -- breath bar
    mirrorFatigue = {1, .82, 0},     -- fatigue bar
    mirrorFeign = {.7, .62, .85},    -- Feign Death bar
    petStance = {.96, .945, .925},   -- the pet's stance letter on the Pet XP bar (D17; Passive uses danger)
    petLowCue = {1, .82, 0},         -- Pet Health Cue: pet at or below the Mend Pet threshold (H-57; caution's value)
    petFarCue = {.62, .66, .70},     -- Pet Health Cue: pet beyond Mend Pet range (H-57; neutral's value)
    ccHeld = {127/255, 212/255, 1},  -- Stop Attacking Mark: your crowd control holds the target (H-RET-1A; ice blue #7FD4FF, never red)
    -- Loot Left Behind Window rows (G-NEW-8): the Forever Essentials Loot Feed row default (LootFeed.lua:32)
    -- and a black border.
    lootWindowBackground = {.05, .05, .05},
    lootWindowBorder = {0, 0, 0},
    -- The Loot Toast style and the icon frames (G-NEW-8 revision 4, G8R3-3): fixed tokens (no swatch), our own
    -- values at fixed fractions of healthMid {.878, .647, .149}; never Ellesmere's literals.
    lootWindowToastTop = {.18, .13, .03},     -- plate gradient, top (healthMid x 0.20)
    lootWindowToastBottom = {.05, .04, .01},  -- plate gradient, bottom (healthMid x 0.06)
    lootWindowToastFrame = {.66, .49, .11},   -- the gold inner frame while Border Size is above 0 (x 0.75)
    lootWindowToastStud = {.88, .65, .15},    -- the diamond stud at each end (healthMid)
    lootWindowToastEdge = {.35, .26, .06},    -- the 2 px icon frame when the quality color is unknown (x 0.40)
    lootWindowOutline = {0, 0, 0},            -- Loot Toast outer frame and stud backing; Accent Bar icon frame
    -- Loot Highlights tags (G-NEW-38 s5.2): four hues no decision uses on or near a loot icon (not a quality hue, not
    -- red, lime or rose, not on a bar), each with its own swatch; the outline is fixed black (no swatch).
    lootTagBag = {.30, .82, .92},             -- cyan, hue about 187
    lootTagRecipe = {.88, .40, .88},          -- magenta, hue about 300
    lootTagConsumable = {.62, .34, .16},      -- copper brown, hue about 25
    lootTagTrade = {.50, .50, .95},           -- indigo, hue about 245
    lootTagOutline = {0, 0, 0},
    -- Resurrection countdowns, Release and Revive (G-NEW-3): seeded from caution (WoW gold).
    resurrectCue = {1, .82, 0},
    -- Target Quest Mark on the target frame (G-NEW-10): WoW quest yellow, its own swatch (apart from quest).
    targetQuest = {1, .82, 0},
    -- Hostile Player Alert (G-NEW-24): the danger red (a hostile player is danger), its own swatch.
    hostileAlert = {1, .3, .25},
    -- Danger Mob Alert (G-NEW-39): the danger red (a mob that can kill you is danger), its own swatch.
    dangerAlert = {1, .3, .25},
    -- Quest Tracker Objective Colors (G-NEW-28): white not started, pale gold in progress (#F2D27A, not
    -- Blizzard's yellow: QT28R-1, lead 2026-10-13), white 53 % done. Each has its own swatch.
    questObjPending = {1, 1, 1},
    questObjProgress = {242/255, 210/255, 122/255},
    questObjDone = {.55, .55, .55},
    -- Quest Log Text Polish (G-NEW-29): quest names white, Ready to Turn In #FFE878 (the tracker's Completed gold
    -- in a completed-quest style), zone and details headers white 53 % (quiet: not the next action). Own swatches.
    questLogTitle = {1, 1, 1},
    questLogTurnIn = {1, 232/255, 120/255},
    questLogZone = {.55, .55, .55},
    questLogSection = {.55, .55, .55},
    -- Profession Cap Cue (G-NEW-11): seeded from caution (WoW gold), never the danger red.
    professionCue = {1, .82, 0},
    -- Weapon Skill Cue (G-NEW-21): seeded from caution (WoW gold), never the danger red.
    weaponSkillCue = {1, .82, 0},
    -- Totems Left Behind (SHA-NEW-1, shaman): seeded from caution (WoW gold), never the danger red.
    totemsBehind = {1, .82, 0},
    -- Drain Soul Mark (WLK-NEW-3, warlock): WoW's warlock class color (#8788EE), apart from the gold Execute Mark.
    drainSoulMark = {.53, .53, .93},
    -- Shared Cooldown Split divider (G-NEW-17): black, as Ellesmere's default Cooldown Manager border (own swatch).
    splitDivider = {0, 0, 0},
    -- Behind indicator (rogue, druid): two colours, as the player asked.
    behind = {254/255, 243/255, 103/255}, -- behind the target: the rogue/energy lemon #FEF367
    front = {1, .3, .25},            -- in front of the target (same red as danger, set separately)
    -- Hunter procs (parity agent Q, 2026-10-07; coverage audit top item 8). The Deadly Aspects token
    -- (aspectProc) retired with its edge (H-RET-1, F4.H3r); a saved hunterColors.aspectProc stays, unread.
    sniperShot = {.25, .84, .66},    -- Sniper Shot shots left above the range indicator (today's jade)
    -- Execute Mark on the target health bar (parity agent R, 2026-10-07; coverage audit item 10).
    executeMark = {1, .82, 0},       -- WoW gold, apart from the white Flee Mark
    -- Range bracket colors (agent S, 2026-10-07): range readouts only (range indicator, its page
    -- header, the unit frame range bar, nameplate range text, names and marks). Each follows its
    -- shared token (melee, danger, shoot, neutral) until the player sets it (Companion
    -- ApplyHunterColours), so the values below only matter before the first login pass.
    rangeMelee = {199/255, 135/255, 1}, -- Melee: the melee violet
    rangeDeadZone = {1, .3, .25},    -- Dead Zone: the danger red
    rangeShoot = {.25, .84, .66},    -- Shooting / In Range: the Auto Shot jade
    rangeFar = {.62, .66, .70},      -- Too Far: neutral grey
    rangeOut = {.62, .66, .70},      -- Out Of Range: neutral grey
    rangeUnknown = {.62, .66, .70},  -- Unknown: neutral grey
    rangeCharge = {.25, .84, .66},   -- Charge (warrior band, WAR-NEW-1): the in-range jade; its own swatch
    rangeTooClose = {1, .82, 0},     -- Too Close (warrior band): caution gold, never red (WAR1R-1); its own swatch
}
-- One "away" rule for every cue (SCENARIO_REVIEW S2): reminders stay quiet while the player
-- cannot act on them. kind: 'buff' (missing self-buff), 'made' (stone or conjure low),
-- 'bought' (reagent, ammo or food low), 'act' (act-now: out of ammo, dead pet). Returns the
-- reason ('dead', 'taxi', 'vehicle', 'mounted', 'travel' for 'buff' in a travel form) or nil. An unreadable state is not a reason,
-- so a client fault never silences a cue. Swimming never silences; resting is each module's
-- own toggle (S32), read with IsResting.
do
    local function Yes(fn, ...)
        if type(fn) ~= 'function' then return false end
        local ok, v = pcall(fn, ...)
        return ok and not (issecretvalue and issecretvalue(v)) and v == true
    end
    local MOUNTED = {buff = true, made = true, act = true}
    -- Form kinds (F8, CLASS_NEEDS_SHAMAN_DRUID SD-05 and DRU-NEW-2): one place for the form IDs.
    -- 'travel': Ghost Wolf (2645), Travel Form (783), Aquatic Form (1066): no self-buff or weapon
    -- imbue is cast there, so 'buff' reminders wait, like mounted. 'feral': Cat (768), Bear (5487),
    -- Dire Bear (9634): a weapon's stone or oil does nothing there.
    -- Moonkin is neither (a caster form). The form comes from GetShapeshiftForm and
    -- GetShapeshiftFormInfo's spell ID (both used by Forever's FrameXML), matched by ID or by those
    -- spells' names (other ranks). Unreadable: nil, so a client fault never silences a cue.
    local FORM_KIND, formNames = {[2645] = 'travel', [783] = 'travel', [1066] = 'travel',
        [768] = 'feral', [5487] = 'feral', [9634] = 'feral'}, nil
    local function FormKind()
        if type(GetShapeshiftForm) ~= 'function' or type(GetShapeshiftFormInfo) ~= 'function' then return nil end
        local ok, i = pcall(GetShapeshiftForm)
        if not ok or (issecretvalue and issecretvalue(i)) or type(i) ~= 'number' or i < 1 then return nil end
        local ok2, _, _, _, spell = pcall(GetShapeshiftFormInfo, i)
        if not ok2 or (issecretvalue and issecretvalue(spell)) or type(spell) ~= 'number' then return nil end
        if FORM_KIND[spell] then return FORM_KIND[spell] end
        local nameOf = C_Spell and C_Spell.GetSpellName
        if type(nameOf) ~= 'function' then return nil end
        if not formNames then
            formNames = {}
            for id, kind in pairs(FORM_KIND) do
                local okN, n = pcall(nameOf, id)
                if okN and type(n) == 'string' and not (issecretvalue and issecretvalue(n)) then formNames[n] = kind end
            end
        end
        local okS, n = pcall(nameOf, spell)
        if not okS or type(n) ~= 'string' or (issecretvalue and issecretvalue(n)) then return nil end
        return formNames[n]
    end
    _G.FHKEllesmereNS.EllesmereFormKind = FormKind
    function _G.FHKEllesmereNS.EllesmereAway(kind)
        if Yes(UnitIsDeadOrGhost, 'player') then return 'dead' end
        if Yes(UnitOnTaxi, 'player') then return 'taxi' end
        if Yes(UnitInVehicle, 'player') or Yes(UnitHasVehicleUI, 'player') then return 'vehicle' end
        if MOUNTED[kind] and Yes(IsMounted) then return 'mounted' end
        if kind == 'buff' and FormKind() == 'travel' then return 'travel' end
        return nil
    end
end
-- Dark mode follows Ellesmere's own unit-frame switch (the Dark preset turns it on).
-- In it, companion bars and rings go black and colour appears only as a thin
-- state accent: colour has to mean something there (player principle).
_G.FHKEllesmereNS.darkFill = {0x1C/255, 0x1D/255, 0x21/255} -- a dark shade of black
function _G.FHKEllesmereNS.EllesmereDarkMode()
    local M = _G.FHKEllesmereNS.EUIModule -- the kit accessor (below), read at the call
    local uf = M and M('EllesmereUIUnitFrames')
    local p = uf and type(uf.db) == 'table' and uf.db.profile
    return type(p) == 'table' and p.darkTheme == true
end
-- Earlier vivid class colours. Classes now use WoW's own class colours; this
-- table only lets the Coloured preset recognise and remove its earlier writes.
local NS=_G.FHKEllesmereNS
NS.EllesmereVividClassPalette={
    WARRIOR={accent='FF5A68',fill='F15562'}, PALADIN={accent='FF70B7',fill='DC619E'},
    HUNTER={accent='A7F05A',fill='71970F',oldFill='6A9939'}, ROGUE={accent='FEF367',fill='AFA847'},
    PRIEST={accent='FFC04D',fill='CF9C3F'}, SHAMAN={accent='3FA7FF',fill='3791DD'},
    MAGE={accent='3FC7EB',fill='3097B3'}, WARLOCK={accent='C45CFF',fill='C25BFD'},
    DRUID={accent='FE7B0D',fill='DE6B0B'},
}
NS.EllesmereVividPowerPalette={
    MANA={accent='3FA7FF',fill='3791DD'}, RAGE={accent='FF5A68',fill='F15562'},
    ENERGY={accent='FEF367',fill='AFA847'}, FOCUS={accent='FE7B0D',fill='DE6B0B'},
}
local cueFonts=setmetatable({},{__mode='k'})
local iconEdges=setmetatable({},{__mode='k'})
local Edge -- the icon edge painter (below); hooks and theme syncs call it directly
local function Public(v) return not (issecretvalue and issecretvalue(v)) end
function NS.EllesmereVividThemeEnabled()
    return NS.GetEllesmereThemePreset and NS.GetEllesmereThemePreset()~='current'
end
function NS.EllesmereVividTextEnabled()
    return not (FHKEllesmereDB and FHKEllesmereDB.vividCueText==false) and NS.EllesmereVividThemeEnabled()
end
-- Preserve native font paths/sizes; only the outline and black shadow change.
function NS.ApplyEllesmereCueText(fs,role,native)
    if not fs or not fs.GetFont or not fs.SetFont then return end
    local path,size,flags=fs:GetFont()
    if not Public(path) or not Public(size) or not Public(flags) or
        type(path)~='string' or type(size)~='number' then return end
    flags=flags or ''
    local state=cueFonts[fs]
    if state and state.painting then return end
    local on=NS.EllesmereVividTextEnabled()
    if not state and not on then return end
    if not state then state={};cueFonts[fs]=state end
    -- Flags we did not set mean the owner (Ellesmere) re-applied its font: its shadow is the new baseline.
    if not native and state.applied~=nil and flags~=state.applied then native='module' end
    if native or state.applied==nil or flags~=state.applied then
        state.flags=flags
        if fs.GetShadowColor then
            local r,g,b,a=fs:GetShadowColor()
            if Public(r) and Public(g) and Public(b) and Public(a) and
                (native=='module' or state.applied==nil or r~=0 or g~=0 or b~=0 or a~=1) then state.shadow={r,g,b,a} end
        end
        if fs.GetShadowOffset then
            local x,y=fs:GetShadowOffset()
            if Public(x) and Public(y) and (native=='module' or state.applied==nil or x~=1 or y~=-1) then state.offset={x,y} end
        end
    end
    state.role=role or state.role or 'bar'
    local wanted=state.flags
    -- Text on a filled bar keeps the native font flags (the player's Ellesmere
    -- setting is shadow): a solid fill at 3 : 1 needs only the soft black shadow,
    -- the modern treatment. Outlines stay for text over the 3D world.
    if on and state.role~='bar' then
        local mono=flags:find('MONOCHROME',1,true) and ',MONOCHROME' or ''
        local slug=flags:find('SLUG',1,true) and ',SLUG' or ''
        -- Stroke weight follows type size (player review, "modern"): the heavy
        -- outline is about 2 px, which clogs letters and eats the colour of red or
        -- jade text below 16 px. Large warnings keep it; names and numbers go thin.
        local thick=(state.role=='world' or state.role=='cue') and size>=16
        wanted=(thick and 'THICKOUTLINE' or 'OUTLINE')..mono..slug
    end
    state.painting=true
    if flags~=wanted then fs:SetFont(path,size,wanted) end
    if fs.SetShadowColor and (native or state.on~=on) then
        if on then fs:SetShadowColor(0,0,0,1)
        elseif state.shadow then fs:SetShadowColor(unpack(state.shadow)) end
    end
    if fs.SetShadowOffset and (native or state.on~=on) then
        if on then fs:SetShadowOffset(1,-1)
        elseif state.offset then fs:SetShadowOffset(unpack(state.offset)) end
    end
    state.applied=on and wanted or nil
    state.on=on;state.painting=nil
end
function NS.SyncEllesmereCueText()
    if NS.SyncEllesmereNativeWarningOutline then NS.SyncEllesmereNativeWarningOutline() end
    if NS.SyncEllesmereRangeOutline then NS.SyncEllesmereRangeOutline() end
    if NS.SyncEllesmereXPBarEdges then NS.SyncEllesmereXPBarEdges() end
    for fs,state in pairs(cueFonts) do NS.ApplyEllesmereCueText(fs,state.role) end
    for icon,state in pairs(iconEdges) do Edge(icon,state.solid) end
end
-- Indicator framing (player: the range block, combat and happiness squares and
-- attack squares all use the racial icons' framing). Ellesmere's Cooldown
-- Manager frames its icons with PP.CreateBorder: a one-pixel black border drawn
-- inside the frame. Every indicator gets that same border from here.
function NS.AddEllesmereFrameBorder(frame)
    if not frame or not frame.CreateTexture then return end
    if frame._fhkFrameBorder then return frame._fhkFrameBorder end
    local pp=_G.EllesmereUI and _G.EllesmereUI.PP
    local border=pp and pp.CreateBorder and pp.CreateBorder(frame,0,0,0,1,1,'OVERLAY',7)
    if not border then
        border=CreateFrame('Frame',nil,frame);border:SetAllPoints(frame);border:EnableMouse(false)
        border:SetFrameLevel(frame:GetFrameLevel()+1)
        local px=1/(frame.GetEffectiveScale and frame:GetEffectiveScale() or 1)
        for i,side in ipairs({'TOP','BOTTOM','LEFT','RIGHT'}) do
            local t=border:CreateTexture(nil,'OVERLAY',nil,7);t:SetColorTexture(0,0,0,1)
            if i<=2 then t:SetPoint(side..'LEFT',border,side..'LEFT',0,0);t:SetPoint(side..'RIGHT',border,side..'RIGHT',0,0);t:SetHeight(px)
            else t:SetPoint('TOP'..side,border,'TOP'..side,0,0);t:SetPoint('BOTTOM'..side,border,'BOTTOM'..side,0,0);t:SetWidth(px) end
        end
    end
    frame._fhkFrameBorder=border
    return border
end
-- A framed block: a flat fill inside that border (range block grammar).
function NS.CreateEllesmereFramedBlock(parent)
    local f=CreateFrame('Frame',nil,parent);f:EnableMouse(false)
    f.fill=f:CreateTexture(nil,'ARTWORK');f.fill:SetAllPoints(f);f.fill:SetTexture('Interface\\Buttons\\WHITE8X8')
    NS.AddEllesmereFrameBorder(f)
    return f
end
-- Solid icon artwork gets a square pixel border. Transparent glyphs get a
-- black one-pixel silhouette, so swords/paws/bags stay recognisable shapes.
local EDGE_OFFSETS={{-1,-1},{0,-1},{1,-1},{-1,0},{1,0},{-1,1},{0,1},{1,1}}
local EDGE_SIDES={'TOP','BOTTOM','LEFT','RIGHT'}
-- Public entry (performance review S8): once an icon carries its edge, hooks on its texture,
-- tint, alpha and visibility keep the edge current, and theme changes repaint it through
-- SyncEllesmereCueText. A caller's sweep then only needs the pixel size checked, so a
-- SetShown followed by this call no longer paints twice.
function NS.ApplyEllesmereIconEdge(icon,solid)
    local state=icon and iconEdges[icon]
    if state and state.solid==solid and state.px then
        local owner=icon:GetParent()
        local scale=owner and owner.GetEffectiveScale and owner:GetEffectiveScale()
        local pp=_G.EllesmereUI and _G.EllesmereUI.PP
        if Public(scale) and type(scale)=='number' and scale>0 and (pp and pp.perfect or 1)/scale==state.px then return end
    end
    return Edge(icon,solid)
end
Edge=function(icon,solid)
    if not icon or not icon.GetParent or not icon.GetTexture then return end
    local owner=icon:GetParent()
    if not owner or not owner.CreateTexture then return end
    local on=NS.EllesmereVividThemeEnabled() and not (FHKEllesmereDB and FHKEllesmereDB.pixelIconEdges==false)
    local state=iconEdges[icon]
    if not state and not on then return end
    local source=icon:GetTexture()
    local atlas=icon.GetAtlas and icon:GetAtlas()
    if not Public(source) or not Public(atlas) then return end
    if not state then
        if InCombatLockdown and InCombatLockdown() then return end
        local layer,level='ARTWORK',0
        if icon.GetDrawLayer then layer,level=icon:GetDrawLayer() end
        if not Public(layer) or not Public(level) then return end
        state={solid=solid};iconEdges[icon]=state
        layer=type(layer)=='string' and layer or 'ARTWORK'
        level=type(level)=='number' and math.max(-8,level-1) or -1
        if solid then
            state.holder=CreateFrame('Frame',nil,owner);state.holder:EnableMouse(false)
            state.holder:SetFrameLevel(owner:GetFrameLevel()+1)
            local pp=_G.EllesmereUI and _G.EllesmereUI.PP
            if pp and pp.CreateBorder then state.border=pp.CreateBorder(state.holder,0,0,0,1,1,'OVERLAY',0) end
            if not state.border then
                state.strips={}
                for i=1,4 do
                    local t=state.holder:CreateTexture(nil,'OVERLAY');t:SetColorTexture(0,0,0,1);state.strips[i]=t
                end
            end
        else
            state.copies={}
            for i=1,8 do state.copies[i]=owner:CreateTexture(nil,layer,nil,level) end
        end
        local function Update() Edge(icon,state.solid) end
        for _,method in ipairs({'SetTexture','SetAtlas','SetTexCoord','SetAlpha','SetVertexColor','Show','Hide','SetShown'}) do
            if type(icon[method])=='function' and hooksecurefunc then hooksecurefunc(icon,method,Update) end
        end
    end
    local shown=not icon.IsShown or icon:IsShown()
    if not Public(shown) then return end
    local alpha=icon.GetAlpha and icon:GetAlpha() or 1
    local tint=icon.GetVertexColor and select(4,icon:GetVertexColor()) or 1
    if not Public(alpha) or not Public(tint) then return end
    alpha=alpha*(type(tint)=='number' and tint or 1)
    local visible=on and shown and (source~=nil or atlas~=nil)
    if state.holder then state.holder:SetShown(visible);state.holder:SetAlpha(alpha) end
    if not visible then
        for _,t in ipairs(state.copies or {}) do t:Hide() end
        state.visible=false
        return
    end
    local scale=owner.GetEffectiveScale and owner:GetEffectiveScale() or 1
    if not Public(scale) or type(scale)~='number' or scale<=0 then return end
    local pp=_G.EllesmereUI and _G.EllesmereUI.PP
    local px=(pp and pp.perfect or 1)/scale
    if state.solid then
        if state.px~=px then
            local h=state.holder
            h:ClearAllPoints();h:SetPoint('TOPLEFT',icon,'TOPLEFT',-px,px);h:SetPoint('BOTTOMRIGHT',icon,'BOTTOMRIGHT',px,-px)
            if state.strips then
                for i,t in ipairs(state.strips) do
                    local side=EDGE_SIDES[i]
                    if i<=2 then
                        t:SetPoint(side..'LEFT',h,side..'LEFT',0,0)
                        t:SetPoint(side..'RIGHT',h,side..'RIGHT',0,0);t:SetHeight(px)
                    else
                        t:ClearAllPoints();t:SetPoint('TOP'..side,h,'TOP'..side,0,0)
                        t:SetPoint('BOTTOM'..side,h,'BOTTOM'..side,0,0);t:SetWidth(px)
                    end
                end
            end
            state.px=px
        end
        return
    end
    -- These hooks fire on every tint and show (review C5): compare in locals, allocate only on change.
    local c1,c2,c3,c4,c5,c6,c7,c8=0,1,0,1
    if icon.GetTexCoord then c1,c2,c3,c4,c5,c6,c7,c8=icon:GetTexCoord() end
    if not (Public(c1) and Public(c2) and Public(c3) and Public(c4) and Public(c5) and Public(c6) and Public(c7) and Public(c8)) then return end
    local old=state.coords
    local same=old and old[1]==c1 and old[2]==c2 and old[3]==c3 and old[4]==c4 and old[5]==c5 and old[6]==c6 and old[7]==c7 and old[8]==c8
    if same and state.px==px and state.source==source and state.atlas==atlas and state.alpha==alpha and state.visible then return end
    local coords=same and old or {c1,c2,c3,c4,c5,c6,c7,c8}
    local offsets=EDGE_OFFSETS
    for i,t in ipairs(state.copies) do
        if state.source~=source or state.atlas~=atlas then
            if atlas then t:SetAtlas(atlas) else t:SetTexture(source) end
        end
        t:SetTexCoord(unpack(coords))
        if state.px~=px then
            local x,y=offsets[i][1]*px,offsets[i][2]*px
            t:SetPoint('TOPLEFT',icon,'TOPLEFT',x,y);t:SetPoint('BOTTOMRIGHT',icon,'BOTTOMRIGHT',x,y)
        end
        t:SetVertexColor(0,0,0,alpha);t:Show()
    end
    state.source,state.atlas,state.px=source,atlas,px
    state.coords,state.alpha,state.visible=coords,alpha,true
end
-- Plugin rules (compliance review 3 M1): no hook on Ellesmere's ApplyModuleFont. The text we
-- style is re-applied on our own triggers and Ellesmere's public callbacks instead: the options
-- panel closing (where fonts change), a Dark Mode / profile refresh and an accent change. Text
-- Ellesmere draws for itself keeps Ellesmere's own font settings.
local fontCallbacks
function NS.InstallEllesmereCueFontHook()
    local eui=_G.EllesmereUI
    if fontCallbacks or not eui then return end
    fontCallbacks=true
    local function Again() if NS.SyncEllesmereCueText then pcall(NS.SyncEllesmereCueText) end end
    if type(eui.RegisterOnHide)=='function' then eui:RegisterOnHide(Again) end
    if type(eui.RegisterDarkModeRefresh)=='function' then eui.RegisterDarkModeRefresh(Again) end
    if type(eui.RegAccent)=='function' then eui.RegAccent({type='callback',fn=Again}) end
end
NS.InstallEllesmereCueTextCallbacks=NS.InstallEllesmereCueFontHook
-- All calculations below use public palette channels, never unit values.
-- Labelled fills stop at 3 : 1 against the white values (player review): every
-- bar label carries a black outline, which does the separating, as on WoW's
-- own bright bars. The earlier 4.75 : 1 pressed yellows and greens to olive
-- while red and blue stayed vivid, so the frames read as two palettes.
NS.ReadableFillContrast=3
-- Golds and yellows (hue 35-65) stop at 2.2 : 1 instead (player: "the gold we use
-- for neutrals seems out of place"). Below about L* 65 every yellow turns olive or
-- mustard, whatever its hue, while red, blue and jade stay vivid at L* 58. The
-- black shadow or outline on every label carries the edge contrast, as on WoW's
-- own bright yellow bars.
-- Amber read as orange (player), so the gold is WoW's own hue, fully saturated:
-- muted yellow is what turns olive.
NS.ReadableGoldContrast=2.2
local function GoldHue(r,g,b)
    local mx,mn=math.max(r,g,b),math.min(r,g,b)
    if mx<=0 or mx==mn or mx~=r and mx~=g then return false end
    local h=mx==r and ((g-b)/(mx-mn))%6 or (b-r)/(mx-mn)+2
    h=h*60
    return h>=35 and h<=65
end
local fillCache,fillCount={},0
function NS.EllesmereReadableBarFill(r,g,b)
    if not Public(r) or not Public(g) or not Public(b) or type(r)~='number' or
        type(g)~='number' or type(b)~='number' or r~=r or g~=g or b~=b or
        r<0 or g<0 or b<0 or r>1 or g>1 or b>1 then return end
    -- Quantised to 1/255 and bounded (review C8): gradient colour modes feed every RGB they draw.
    local id=math.floor(r*255+.5)*65536+math.floor(g*255+.5)*256+math.floor(b*255+.5)
    local hit=fillCache[id];if hit then return unpack(hit) end
    fillCount=fillCount+1
    if fillCount>512 then fillCache,fillCount={},1 end
    local function L(v) return v<=.04045 and v/12.92 or ((v+.055)/1.055)^2.4 end
    local function Light(k) return .2126*L(r*k)+.7152*L(g*k)+.0722*L(b*k) end
    local text=NS.Colours.text
    local ratio=GoldHue(r,g,b) and NS.ReadableGoldContrast or NS.ReadableFillContrast
    local maxLum=(.2126*L(text[1])+.7152*L(text[2])+.0722*L(text[3])+.05)/ratio-.05
    local k=1
    if Light(k)>maxLum then
        local lo,hi=0,1
        for _=1,16 do local mid=(lo+hi)/2;if Light(mid)>maxLum then hi=mid else lo=mid end end
        k=lo
    end
    hit={r*k,g*k,b*k};fillCache[id]=hit;return unpack(hit)
end
-- Icon style kit (UI review 2026-10-06, player: "we don't have the customisability such as aspect
-- edge width ... align the 2"): the controls Ellesmere gives its own icons, read from an
-- element's settings table. Border Size 0 hides the border; Edge Size is the colored state
-- edge; Icon Zoom crops the icon edge. Defaults are today's look (1 px, 1 px, 8%).
-- Kit v2 (agent O, 2026-10-07, Cooldown Manager ICON DISPLAY / EXTRAS): Border Style (Ellesmere's
-- border textures), Border Color (swatch on Border Size), Opacity, Frame Strata and Show Tooltip
-- On Hover. Keys: borderStyle ('solid' when unset), borderColor {r,g,b,a}, iconAlpha (0.1-1),
-- iconStrata ('default' keeps the element's own), iconTooltip (false hides the element's tooltip).
-- Unset keys change nothing, so every caller keeps today's look; a partial style table
-- ({border=px}) still applies only the border size, as before.
local function StyleNumber(v,lo,hi,def) if type(v)=='number' and v==v and v>=lo and v<=hi then return v end return def end
NS.ICON_STYLE_LIMITS={borderSize={0,4},edgeSize={1,6},iconZoom={0,.3},iconAlpha={.1,1}}
local function KitEUI() return _G.EllesmereUI end
-- A colour from {r,g,b[,a]} or {r=,g=,b=[,a=]}; d when it is not one.
local function KitColour(c,d)
    if type(c)=='table' then
        local r,g,b,a=c.r or c[1],c.g or c[2],c.b or c[3],c.a or c[4]
        if type(r)=='number' and type(g)=='number' and type(b)=='number' and Public(r) and Public(g) and Public(b)
            and r==r and g==g and b==b then
            return {r=r,g=g,b=b,a=type(a)=='number' and Public(a) and a==a and a or 1}
        end
    end
    return d
end
NS.EllesmereKitColour=KitColour
-- Ellesmere's border styles (public EllesmereUI.GetBorderTextureDropdown); 'solid' is the pixel border.
function NS.EllesmereBorderStyles()
    local E=KitEUI()
    if E and type(E.GetBorderTextureDropdown)=='function' then
        local ok,v,o=pcall(E.GetBorderTextureDropdown)
        if ok and type(v)=='table' and type(o)=='table' and #o>0 then
            local values,order={solid=v.solid or 'Solid'},{'solid'}
            for _,k in ipairs(o) do if k~='solid' and v[k]~=nil then values[k]=v[k];order[#order+1]=k end end
            return values,order
        end
    end
    return {solid='Solid'},{'solid'}
end
local function StyleKey(k) return type(k)=='string' and Public(k) and k~='' and k or 'solid' end
-- The colour a border style draws with: the saved one, else the style's own select default
-- (Ellesmere's GetBorderStyleSelectDefaults: black for Solid and Shadow, the texture's colour or
-- white otherwise). Returns the colour and whether the player chose it.
function NS.EllesmereBorderColour(saved,key)
    local c=KitColour(saved)
    if c then return c,true end
    key=StyleKey(key)
    local E=KitEUI()
    if key~='solid' and E and type(E.GetBorderStyleSelectDefaults)=='function' then
        local ok,d=pcall(E.GetBorderStyleSelectDefaults,key)
        d=ok and KitColour(d)
        if d then return d,false end
    end
    return {r=0,g=0,b=0,a=1},false
end
-- Frame strata choices from Ellesmere's own labels (EllesmereUI.FRAME_STRATA_LABELS / _ORDER_FULL),
-- led by Default (the element's own strata).
local STRATA={default='Default',BACKGROUND='Background',LOW='Low',MEDIUM='Medium',HIGH='High',DIALOG='Dialog',
    FULLSCREEN='Fullscreen',FULLSCREEN_DIALOG='Fullscreen Dialog',TOOLTIP='Tooltip'}
local STRATA_ORDER={'default','BACKGROUND','LOW','MEDIUM','HIGH','DIALOG','FULLSCREEN','FULLSCREEN_DIALOG','TOOLTIP'}
function NS.EllesmereStrataChoices()
    local E=KitEUI()
    local labels,order=E and E.FRAME_STRATA_LABELS,E and E.FRAME_STRATA_ORDER_FULL
    if type(labels)=='table' and type(order)=='table' then
        local v,o={default='Default'},{'default'}
        for _,k in ipairs(order) do if STRATA[k] and type(labels[k])=='string' then v[k]=labels[k];o[#o+1]=k end end
        if #o>1 then return v,o end
    end
    return STRATA,STRATA_ORDER
end
function NS.EllesmereIconStyle(s)
    s=type(s)=='table' and s or {}
    local L=NS.ICON_STYLE_LIMITS
    local key=StyleKey(s.borderStyle)
    local colour,chosen=NS.EllesmereBorderColour(s.borderColor,key)
    return {border=StyleNumber(s.borderSize,L.borderSize[1],L.borderSize[2],1),edge=StyleNumber(s.edgeSize,L.edgeSize[1],L.edgeSize[2],1),
        zoom=StyleNumber(s.iconZoom,L.iconZoom[1],L.iconZoom[2],.08),
        borderStyle=key,borderColor=colour,borderColorSet=chosen,
        alpha=StyleNumber(s.iconAlpha,L.iconAlpha[1],L.iconAlpha[2],1),
        strata=type(s.iconStrata)=='string' and STRATA[s.iconStrata] and s.iconStrata or 'default',
        tooltip=s.iconTooltip~=false}
end
-- Opacity multiplies whatever alpha the element itself sets (state dimming, mouseover): one
-- post-hook on our own button's SetAlpha, installed the first time an opacity below 100 is set.
local function AlphaScale(button,m)
    if button.fhkAlphaScale==m or type(button.SetAlpha)~='function' then return end
    if m==1 and not button.fhkAlphaHooked then return end
    if not button.fhkAlphaHooked then
        if not hooksecurefunc then button:SetAlpha(m);return end
        button.fhkAlphaHooked=true
        local a=button.GetAlpha and button:GetAlpha()
        button.fhkAlphaBase=type(a)=='number' and Public(a) and a or 1
        hooksecurefunc(button,'SetAlpha',function(self,v)
            if self.fhkAlphaPainting or type(v)~='number' then return end
            self.fhkAlphaBase=v
            local k=self.fhkAlphaScale
            if k and k~=1 then self.fhkAlphaPainting=true;self:SetAlpha(v*k);self.fhkAlphaPainting=nil end
        end)
    end
    button.fhkAlphaScale=m
    button.fhkAlphaPainting=true;button:SetAlpha((button.fhkAlphaBase or 1)*m);button.fhkAlphaPainting=nil
end
-- Show Tooltip On Hover off: the element's own OnEnter still runs, then the tooltip it opened on
-- this button closes (a post-hook on our button's script, installed the first time it is off).
local function TooltipGate(button,show)
    button.fhkNoTooltip=not show or nil
    if show or button.fhkTipGate or type(button.HookScript)~='function' then return end
    button.fhkTipGate=true
    button:HookScript('OnEnter',function(self)
        local tip=_G.GameTooltip
        if not self.fhkNoTooltip or not tip then return end
        local owned=(tip.IsOwned and tip:IsOwned(self)) or (tip.GetOwner and tip:GetOwner()==self)
        if owned then tip:Hide() end
    end)
end
local function Strata(button,want)
    if button.fhkStrata==want or type(button.SetFrameStrata)~='function' then return end
    if want=='default' and button.fhkStrata==nil then button.fhkStrata=want;return end
    local ok,combat=pcall(InCombatLockdown)
    if ok and combat==true and button.IsProtected and button:IsProtected() then return end
    if button.fhkBaseStrata==nil then
        local s=button.GetFrameStrata and button:GetFrameStrata()
        button.fhkBaseStrata=type(s)=='string' and s or 'MEDIUM'
    end
    button:SetFrameStrata(want=='default' and button.fhkBaseStrata or want)
    button.fhkStrata=want
end
function NS.ApplyEllesmereIconStyle(button,style)
    if type(button)~='table' or type(style)~='table' then return end
    local E=KitEUI()
    local PP=E and E.PP
    local function Size(border,px,styled)
        local f=NS.EUIField(border,'_frame')
        if not f then return end
        local key=styled and style.borderStyle or nil
        -- Ellesmere's own border styling (public ApplyBorderStyle) for a texture, and once more
        -- on the way back to Solid so its textured backdrop hides again.
        if key and (key~='solid' or border.fhkTextured) and E and type(E.ApplyBorderStyle)=='function' then
            local c=style.borderColor or {r=0,g=0,b=0,a=1}
            border.fhkTextured=key~='solid' or nil
            if pcall(E.ApplyBorderStyle,f,px,c.r,c.g,c.b,c.a,key) then return end
        end
        if px<=0 then f:Hide();return end
        f:Show()
        if PP and type(PP.SetBorderSize)=='function' then pcall(PP.SetBorderSize,f,px) end
        -- A chosen colour; elements that color the border by state repaint it on their next paint.
        if styled and style.borderColorSet and type(border.SetColor)=='function' then
            local c=style.borderColor;pcall(border.SetColor,border,c.r,c.g,c.b,c.a)
        end
    end
    local styled=style.borderStyle~=nil
    local sig=styled and (tostring(style.border)..'|'..style.borderStyle..'|'..(style.borderColorSet and
        ('%.3f,%.3f,%.3f,%.3f'):format(style.borderColor.r,style.borderColor.g,style.borderColor.b,style.borderColor.a) or '-')) or style.border
    if style.border~=nil and button.styleBorder~=sig then button.styleBorder=sig;Size(button.border,style.border,styled) end
    if style.edge~=nil and button.styleEdge~=style.edge then button.styleEdge=style.edge;Size(button.edgeBorder,style.edge) end
    if button.icon and style.zoom~=nil and button.styleZoom~=style.zoom then
        button.styleZoom=style.zoom;local z=style.zoom;button.icon:SetTexCoord(z,1-z,z,1-z)
    end
    if type(style.alpha)=='number' then AlphaScale(button,style.alpha) end
    if type(style.strata)=='string' then Strata(button,style.strata) end
    if style.tooltip~=nil then TooltipGate(button,style.tooltip) end
end
-- Page rows for the kit, Ellesmere's way: sliders on the page. settings() returns the element's
-- table; sync() repaints. opts.edge adds Edge Size; opts.disabled/why grey them with the element.
-- Kit v2 rows (each can be left out): opts.style=false (Border Style), opts.color=false (the
-- Border Color swatch), opts.opacity=false, opts.strata=false; opts.tooltip=true adds Show Tooltip
-- On Hover (only for elements that show a tooltip). An element whose table already has its own
-- alpha / strata / tooltip setting (Hunter Auras) keeps its rows and gets no second one.
function NS.EllesmereIconStyleRows(Row,name,settings,sync,opts)
    opts=opts or {}
    local function S() local s=settings();return type(s)=='table' and s or nil end
    local function Put(k,v) local s=S();if not s then return end;s[k]=v;if sync then sync() end end
    local function Slider(text,key,min,max,step,scale,tip)
        local L=NS.ICON_STYLE_LIMITS[key]
        return {type='slider',text=text,min=min,max=max,step=step,tooltip=tip,disabled=opts.disabled,disabledTooltip=opts.why,
            getValue=function() local st=NS.EllesmereIconStyle(settings());local v=({borderSize=st.border,edgeSize=st.edge,iconZoom=st.zoom})[key];return scale and math.floor(v*scale+.5) or v end,
            setValue=function(v)
                if type(v)~='number' or v~=v then return end
                if scale then v=v/scale end
                if v<L[1] or v>L[2] then return end
                local s=settings();if type(s)~='table' then return end
                s[key]=v;if sync then sync() end
            end}
    end
    local border=Slider(name..' Border Size','borderSize',0,4,1,nil,'Border thickness in pixels. 0 hides the border.')
    if opts.color~=false then
        border.swatches={{tooltip=name..' Border Color',hasAlpha=true,
            getValue=function() local c=NS.EllesmereIconStyle(S()).borderColor;return c.r,c.g,c.b,c.a end,
            setValue=function(r,g,b,a)
                if type(r)~='number' or type(g)~='number' or type(b)~='number' then return end
                Put('borderColor',{r,g,b,type(a)=='number' and a or 1})
            end}}
    end
    local zoom=Slider(name..' Icon Zoom','iconZoom',0,30,1,100,'Crops the icon edge, in percent.')
    Row(border,zoom)
    local blank=_G.EllesmereUI and _G.EllesmereUI.BlankRowCfg and _G.EllesmereUI.BlankRowCfg() or {type='label',text=''}
    if opts.edge then Row(Slider(name..' Edge Size','edgeSize',1,6,1,nil,'Thickness of the colored state edge, in pixels.'),blank) end
    local own=S() or {}
    local styleRow,alphaRow,strataRow,tipRow
    if opts.style~=false then
        local values,order=NS.EllesmereBorderStyles()
        styleRow={type='dropdown',text=name..' Border Style',values=values,order=order,disabled=opts.disabled,disabledTooltip=opts.why,
            tooltip='The border texture, from Ellesmere\'s border styles. Solid is the pixel border; a textured style takes its own color until you pick one.',
            getValue=function() local k=NS.EllesmereIconStyle(S()).borderStyle;return values[k]~=nil and k or 'solid' end,
            setValue=function(k) if values[k]~=nil then Put('borderStyle',k~='solid' and k or nil) end end}
    end
    if opts.opacity~=false and own.alpha==nil then
        alphaRow={type='slider',text=name..' Opacity %',min=10,max=100,step=5,disabled=opts.disabled,disabledTooltip=opts.why,
            tooltip='How opaque the icons are. 100 is fully solid; the element\'s own dimming still applies on top.',
            getValue=function() return math.floor(NS.EllesmereIconStyle(S()).alpha*100+.5) end,
            setValue=function(v) if type(v)=='number' and v==v and v>=10 and v<=100 then Put('iconAlpha',v<100 and v/100 or nil) end end}
    end
    if opts.strata~=false and own.strata==nil then
        local values,order=NS.EllesmereStrataChoices()
        strataRow={type='dropdown',text=name..' Frame Strata',values=values,order=order,disabled=opts.disabled,disabledTooltip=opts.why,
            tooltip='Which layer the icons draw on, above or below other frames. Default keeps the element\'s own. Applies out of combat.',
            getValue=function() local k=NS.EllesmereIconStyle(S()).strata;return values[k]~=nil and k or 'default' end,
            setValue=function(k) if values[k]~=nil then Put('iconStrata',k~='default' and k or nil) end end}
    end
    if opts.tooltip==true and own.tooltip==nil then
        tipRow={type='toggle',text='Show '..name..' Tooltip On Hover',disabled=opts.disabled,disabledTooltip=opts.why,
            tooltip='Hovering an icon shows its tooltip. Off keeps the icons quiet; clicks still work.',
            getValue=function() return NS.EllesmereIconStyle(S()).tooltip end,
            -- ('(not v) and false or nil' is always nil in Lua: off is stored as false explicitly.)
            setValue=function(v) if v then Put('iconTooltip',nil) else Put('iconTooltip',false) end end}
    end
    if styleRow or alphaRow then Row(styleRow or blank,alphaRow or blank) end
    if strataRow or tipRow then Row(strataRow or blank,tipRow or blank) end
end
-------------------------------------------------------------------------------
-- Shared kit, part 2 (UI polish 2026-10-06, "full control standard"): one call per standard
-- Ellesmere control set, so every owner offers the same rows the same way. Defaults equal
-- today's look; nothing here touches Ellesmere's own functions or settings.
-------------------------------------------------------------------------------
-- Public first: a secret number raises on any comparison, v==v included (F2.FDK16-1).
local function Num(v) return type(v)=='number' and Public(v) and v==v end
local function Str(v) return type(v)=='string' and Public(v) end
local function Blank() local E=_G.EllesmereUI;return E and E.BlankRowCfg and E.BlankRowCfg() or {type='label',text=''} end
NS.EllesmereKitBlank=Blank
-- ToppedOff Forever (third-party; CHARTER s3 step 3) reminds out of combat about ammo, pet food, a missing pet and more.
-- F4.CUT-1 (cut list H11, K11; F8.TOF-4): our out-of-combat lines for the same things stand down while it is loaded (a plain
-- presence check on a third-party addon, never on our own); the combat-lane warnings stay. Read at a check, not cached.
function NS.EllesmereToppedOffLoaded()
    local api=_G.C_AddOns
    if type(api)~='table' or type(api.IsAddOnLoaded)~='function' then return false end
    local ok,loaded=pcall(api.IsAddOnLoaded,'ToppedOffForever')
    return ok and loaded==true
end
-- A row tooltip with the stand-down sentence added while ToppedOff Forever is loaded.
function NS.EllesmereToppedOffTip(tip)
    if NS.EllesmereToppedOffLoaded() then return tip..' ToppedOff Forever is loaded and reminds you out of combat, so this line stays quiet then; the combat warnings stay.' end
    return tip
end
-- A link row to the Ellesmere page, tab and section that owns a setting (audit 2026-10-07, Batch 1:
-- a retired overlap leaves one of these where its rows were). Ellesmere's own BuildLinkRow draws it
-- (label and Open Settings); highlight names the row Ellesmere pulses. Nil while that Ellesmere
-- module is not loaded, so no button opens an empty page (suite review SC-4).
--   Row(NS.EllesmereNativeLink(text, folder, page, section, highlight, tip), NS.EllesmereKitBlank())
function NS.EllesmereNativeLink(text,module,page,section,highlight,tip)
    local A=_G.C_AddOns
    if A and type(A.IsAddOnLoaded)=='function' and type(module)=='string' then
        local ok,loaded=pcall(A.IsAddOnLoaded,module)
        if ok and loaded==false then return nil end
    end
    return {type='link',text=text,module=module,page=page,section=section,highlight=highlight,tooltip=tip,solo=true}
end
-- Live settings (ELLESMERE_UI_SYSTEMS D3b/D9): option rows read the CURRENT table on every get and
-- set, because a profile switch, import or reset replaces it. One proxy for every builder:
--   local s=NS.EllesmereLiveSettings(NS.EllesmereWarningSettings)   -- s.x reads Settings().x
function NS.EllesmereLiveSettings(get,...)
    local args={...}
    local function T() local t=get((unpack or table.unpack)(args));return type(t)=='table' and t or {} end
    return setmetatable({},{__index=function(_,k) return T()[k] end,__newindex=function(_,k,v) T()[k]=v end,
        __call=function() return T() end})
end
-- Button width (patch 2 A8, D7): measured in Ellesmere's button font (Expressway, 13 for page
-- buttons, 11 for inline and cog buttons) with one hidden font string, plus padding, within half
-- a row. NS.EllesmereButtonWidth(cfg) sets cfg.width on a button row that has none;
-- NS.EllesmereButtonWidth(text[, size]) returns the width. Gear may call it too.
local measure
local function TextWidth(text,size)
    if type(text)~='string' or text=='' then return 0 end
    local E=_G.EllesmereUI
    if E and type(E.L)=='function' then local ok,t=pcall(E.L,text);if ok and type(t)=='string' then text=t end end
    if not measure and UIParent and UIParent.CreateFontString then
        local ok,fs=pcall(UIParent.CreateFontString,UIParent,nil,'OVERLAY')
        if ok and fs then measure=fs;if fs.Hide then fs:Hide() end end
    end
    local w
    if measure and measure.SetFont and measure.GetStringWidth then
        pcall(measure.SetFont,measure,(E and E.EXPRESSWAY) or 'Fonts\\FRIZQT__.TTF',size or 13,'')
        pcall(measure.SetText,measure,text)
        local ok,sw=pcall(measure.GetStringWidth,measure)
        if ok and Num(sw) and sw>0 then w=sw end
    end
    return w or #text*(size or 13)*.55
end
NS.EllesmereTextWidth=TextWidth
function NS.EllesmereButtonWidth(cfg,size)
    if type(cfg)=='string' then return math.ceil(TextWidth(cfg,size))+32 end
    if type(cfg)~='table' or cfg.width~=nil then return end
    local text=cfg.type=='button' and cfg.text or cfg.type=='labeledButton' and (cfg.buttonText or cfg.text)
    if type(text)~='string' then return end
    local w=math.ceil(TextWidth(text,size or 13))+32
    -- A labeled button sits beside its own label: keep room for it.
    local cap=cfg.type=='labeledButton' and 220 or 340
    if w>180 then cfg.width=math.min(w,cap) end
end
-- Rows that hide while their master is off, Ellesmere's way (D6): wrap the master's setValue,
-- and skip the dependent rows in the builder while it is off. Falls back to a plain refresh.
function NS.EllesmereSectionToggle(fn)
    local E=_G.EllesmereUI
    if E and type(E.SectionToggleSetValue)=='function' then return E.SectionToggleSetValue(fn) end
    return function(...) fn(...);if E and E.RefreshPage then pcall(E.RefreshPage,E,true) end end
end
function NS.EllesmereDependent(pred,fn)
    local E=_G.EllesmereUI
    if E and type(E.DependentSetValue)=='function' then return E.DependentSetValue(pred,fn) end
    return function(...)
        local before=pred() and true or false
        fn(...)
        if (pred() and true or false)~=before and E and E.RefreshPage then pcall(E.RefreshPage,E,true) end
    end
end
-- Dependants from disabled reasons (Kit v2 dependsOn, agent M): wraps a builder's Row so a row half
-- that greys with a master (its disabledTooltip names the master's label) also gets
-- dependsOn = that label and hides while the master is off. An unknown name never hides a row,
-- and the disabled state stays for older cores.
function NS.EllesmereAutoDependsOn(Row)
    local function Mark(c)
        if type(c)=='table' and c.dependsOn==nil and c.disabled~=nil and c.type~='label' and type(c.disabledTooltip)=='string'
            and c.disabledTooltip~='' and c.disabledTooltip~=c.text then c.dependsOn=c.disabledTooltip end
    end
    return function(a,b,...) Mark(a);Mark(b);return Row(a,b,...) end
end

-- Settings accessors (performance review S2): validate once per profile revision instead of on
-- every read, and read defaults through the table instead of writing them into the profile.
--   local Settings=NS.EllesmereSettingsAccessor('myKey',{enabled=false,size=24},function(t,d) ... end)
--   local s=Settings() -- s.size reads 24 until the player sets it; nothing is written.
-- validate(t,defaults) runs after a profile switch, an import or a reset (Profiles.Resync bumps
-- the revision) and whenever the table behind the key was replaced. Values of the wrong type
-- are dropped by default.
local settingsRevision=0
function NS.BumpEllesmereSettingsRevision() settingsRevision=settingsRevision+1 end
-- The table behind key, made ready once: defaults read through the metatable, wrong-typed values
-- dropped, then validate(t,defaults). Shared by the accessor below and NS.Settings (Bootstrap kit).
local function PrepareSettings(key,meta,validate)
    local db=_G.FHKEllesmereDB
    if type(db)~='table' then db={};_G.FHKEllesmereDB=db end
    local t=db[key]
    if type(t)~='table' then t={};db[key]=t end
    if getmetatable(t)==nil then setmetatable(t,meta) end
    for k,d in pairs(meta.__index) do
        local v=rawget(t,k)
        if v~=nil and type(v)~=type(d) then t[k]=nil end
    end
    if validate then pcall(validate,t,meta.__index) end
    return t
end
function NS.EllesmereSettingsAccessor(key,defaults,validate)
    defaults=type(defaults)=='table' and defaults or {}
    local meta={__index=defaults}
    local cached,revision
    return function()
        local db=_G.FHKEllesmereDB
        local t=type(db)=='table' and db[key] or nil
        if t~=nil and t==cached and revision==settingsRevision then return t end
        t=PrepareSettings(key,meta,validate)
        cached,revision=t,settingsRevision
        return t
    end
end

-------------------------------------------------------------------------------
-- Bootstrap kit (audit 2026-10-07, Batch 2a P1: C6, C10, C11, C28, C30, C31, C32, C55; FIX_LIST
-- decision 1). One place for every reach into Ellesmere's runtime and for the shared events,
-- timers, combat queue and safe reads, so an Ellesmere rename breaks here only and an idle
-- feature costs nothing. Exact API and examples: FHK-Ellesmere-Patch/DEVELOPMENT.md,
-- "Bootstrap kit (2026-10-07)". Nothing here runs until a caller uses it.
-------------------------------------------------------------------------------
-- Frames for the kit are born here, in the main chunk, so the engine bills their scripts to
-- this addon (EllesmereUI_Ticker.lua, ATTRIBUTION). They carry no script and no event until used.
local function KitFrame()
    if type(CreateFrame)~='function' then return nil end
    local ok,f=pcall(CreateFrame,'Frame')
    return ok and type(f)=='table' and f or nil
end
local kitHubFrame,kitDriverFrame,kitTickerFrame,kitQueueFrame=KitFrame(),KitFrame(),KitFrame(),KitFrame()
-- Event -> fn the hub runs before its subscribers and when the event's last subscriber leaves (the SpellKnown memo
-- forgets on a spellbook change, F1.B12-RP-3).
local kitBeforeEvent={}
local function KitReport(err)
    local h=type(geterrorhandler)=='function' and geterrorhandler()
    if type(h)=='function' then pcall(h,err) end
end
-- The profiler seam (F4.RF-CORESVC; RF-KIT-13, refactor/lanes/KIT.md 4.3): nil unless a provider set it with
-- NS.SetProbe(fn). The hub, the driver, NS.After, NS.Soon and the hook lists test this one upvalue once per dispatch,
-- so it costs nothing while absent (no event, no job, no allocation). Generic and documented: any addon may set it,
-- nothing checks who did, and behaviour is the same for every player (B2, B3).
local kitProbe
-- fn(stage, kind, key, detail): stage 1 before the call, 2 after it; kind 'ev' (detail: the event), 'job', 'after',
-- 'soon' or 'hook'; key is the registration key. A provider that raises is reported once and taken off.
local function Probe(stage,kind,key,detail)
    local p=kitProbe
    if not p then return end
    local ok,err=pcall(p,stage,kind,key,detail)
    if not ok then kitProbe=nil;KitReport(err) end
end

-- 1. Safe reads (C55): one set with one meaning, replacing the local Read / Plain / Num / Yes /
-- InCombat copies. A secret value is never compared or returned; an error is never raised.
do
    local function IsSecret(v) local f=issecretvalue;return f~=nil and f(v)==true end
    local function P(v) if IsSecret(v) then return nil end return v end
    NS.IsSecret=IsSecret
    NS.Plain=P
    -- A plain number (not secret, not NaN), else default.
    function NS.SafeNumber(v,default)
        if type(v)~='number' or IsSecret(v) or v~=v then return default end
        return v
    end
    function NS.SafeString(v,default)
        if type(v)~='string' or IsSecret(v) then return default end
        return v
    end
    -- An API read that may raise or return secrets: up to four results, each secret one as nil,
    -- nothing at all on an error. pcall costs a frame: keep it out of per-aura and per-plate loops.
    function NS.SafeRead(fn,...)
        if type(fn)~='function' then return nil end
        local ok,a,b,c,d=pcall(fn,...)
        if not ok then return nil end
        return P(a),P(b),P(c),P(d)
    end
    -- True only for a readable true.
    function NS.SafeTrue(fn,...)
        if type(fn)~='function' then return false end
        local ok,v=pcall(fn,...)
        return ok and not IsSecret(v) and v==true
    end
    function NS.InCombat()
        local f=InCombatLockdown
        return type(f)=='function' and f()==true
    end
    -- The player's class token ('HUNTER'), kept from the first plain read (F4.RF-CORESVC; RF-FEAT-22, DEF-06): a class
    -- never changes in a session. nil while UnitClass is absent, raises or reads secret; that is not kept, so a later
    -- call asks again. NS.ResetPlayerClass() forgets it (tests that switch the mocked class inside one world).
    local playerClass
    function NS.PlayerClass()
        if playerClass then return playerClass end
        local f=UnitClass
        if type(f)~='function' then return nil end
        local ok,_,c=pcall(f,'player')
        if ok and not IsSecret(c) and type(c)=='string' and c~='' then playerClass=c end
        return playerClass
    end
    function NS.ResetPlayerClass() playerClass=nil end
    -- Spell known (F4.SC-09, SC-09): one answer for every module, in place of the local Known copies. One reader's
    -- answer: true or false, or nil when it is absent, raised, was secret or was not a boolean.
    local function Ask(fn,id)
        if type(fn)~='function' then return nil end
        local ok,v=pcall(fn,id)
        if not ok or IsSecret(v) or type(v)~='boolean' then return nil end
        return v
    end
    -- This spell id, one rank: true when C_SpellBook.IsSpellKnown or the IsPlayerSpell global (seen in game, in the API
    -- allow-list; passive talents, review AP5) reads true; false when one reads false; nil when none can tell
    -- (unknown, never guessed). For callers that walk ranks for the highest one known, or need unknown.
    function NS.SpellRankKnown(id)
        if type(id)~='number' or id~=id or IsSecret(id) then return false end
        local book=C_SpellBook
        local a=Ask(book and book.IsSpellKnown,id)
        if a==true then return true end
        local b=Ask(_G.IsPlayerSpell,id)
        if b==true then return true end
        if a==false or b==false then return false end
        return nil
    end
    -- Any rank (Forever has ranks): the id, else the rank its name resolves to (C_Spell.GetSpellInfo(name) gives the
    -- highest learned rank). true or false (unknown is false). F1.B12-RP-3: a sure answer (a reader's true; a reader's
    -- false and a name lookup that plainly found no other learned rank) is kept until the next spellbook or talent
    -- change, on the events the hub already hears: kept only while a feature subscribes SPELLS_CHANGED, forgotten
    -- before the hub's subscribers run on SPELLS_CHANGED, LEARNED_SPELL_IN_SKILL_LINE or TRAIT_CONFIG_UPDATED, and when
    -- the last subscriber of one leaves. No event of its own. Unknown and secret answers are never kept.
    local memo={}
    local function Forget()
        if next(memo)==nil then return end
        for k in pairs(memo) do memo[k]=nil end
    end
    kitBeforeEvent.SPELLS_CHANGED=Forget;kitBeforeEvent.LEARNED_SPELL_IN_SKILL_LINE=Forget;kitBeforeEvent.TRAIT_CONFIG_UPDATED=Forget
    local function Remember(id,v)
        local n=NS.EventSubscribers
        if type(n)=='function' and n('SPELLS_CHANGED')>0 then memo[id]=v end
        return v
    end
    function NS.SpellKnown(id)
        if type(id)~='number' or id~=id or IsSecret(id) then return false end
        local m=memo[id]
        if m~=nil then return m end
        local r=NS.SpellRankKnown(id)
        if r==true then return Remember(id,true) end
        local S=C_Spell
        local name=NS.SafeRead(S and S.GetSpellName,id)
        if type(name)~='string' or name=='' then return false end
        local get=S and S.GetSpellInfo
        if type(get)~='function' then return false end
        local ok,info=pcall(get,name)
        if not ok or IsSecret(info) then return false end
        local other=type(info)=='table' and P(info.spellID) or nil
        if info==nil or other==id then
            if r==false then return Remember(id,false) end
            return false
        end
        if type(other)~='number' then return false end
        local o=NS.SpellRankKnown(other)
        if o==true then return Remember(id,true) end
        if o==false and r==false then return Remember(id,false) end
        return false
    end
end

-- 2. Settings (C27, C29): NS.Settings(key, defaults[, validate]) prepares the table once and then
-- returns it with one table read, until a profile switch, an import or a reset (Profiles.Resync
-- and Ellesmere's profile refresh bump the revision) or NS.InvalidateSettings(key). Defaults read
-- through the metatable; nothing is written into the profile. The first call's defaults are kept.
do
    local recs={}
    local hooked,settled
    function NS.Settings(key,defaults,validate)
        local rec=recs[key]
        if settled and rec and rec.rev==settingsRevision then return rec.t end
        if key==nil then return nil end
        -- Before login Profiles.lua still moves settings onto the Ellesmere profile (ADDON_LOADED):
        -- nothing is cached until IsLoggedIn().
        if not settled then
            local f=IsLoggedIn
            if type(f)~='function' or f()==true then settled=true end
        end
        if not rec then
            rec={meta={__index=type(defaults)=='table' and defaults or {}},validate=validate}
            recs[key]=rec
            if not hooked then
                hooked=true
                -- A profile switch in combat resyncs only after combat: re-read at once anyway.
                local E=_G.EllesmereUI
                if type(E)=='table' and type(E.RegisterDarkModeRefresh)=='function' then
                    pcall(E.RegisterDarkModeRefresh,function() NS.BumpEllesmereSettingsRevision() end)
                end
            end
        end
        rec.t=PrepareSettings(key,rec.meta,rec.validate)
        rec.rev=settled and settingsRevision or nil
        return rec.t
    end
    -- After a setter replaced or bulk-changed a key's table (nil: every key).
    function NS.InvalidateSettings(key)
        if key==nil then NS.BumpEllesmereSettingsRevision();return end
        local rec=recs[key]
        if rec then rec.rev=nil end
    end
end

-- 2b. Migrations (F4.RF-MIG; ENGINEERING_STANDARD SET-04; ADR-0001 Settings). One runner for every one-time change to
-- saved data, on the pattern of Ellesmere's RegisterMigration (EllesmereUI_Migration.lua; the pattern, not its code):
--   NS.RegisterMigration{id='feature.change', scope='profile'|'char'|'account', run=function(data) ... end[, login=true]}
-- id: unique and permanent, never renamed or reused (MigrationTests.lua keeps the shipped list). scope: whose data runs:
-- profile = the active Ellesmere profile's Companion store (copy, rename, export and import carry its stamps with it),
-- char = FHKEllesmereDB itself, account = ForeverCompanionAccountDB. run(data) is safe to run twice and returns false
-- while it cannot decide yet (no stamp; tried again at the next run point), a table to keep as its record (a restore
-- point), anything else when done. Stamped only on success, in data._migrations[id] (account: data.migrations[id]); a
-- raising body is reported once, not stamped, and tried again next session. login=true: the body reads live game or
-- Ellesmere state, so it waits for IsLoggedIn() (raw data only at ADDON_LOADED).
-- NS.RunMigrations([scope[, host]]): the pending ones of scope (nil: char, profile, account, in that order), in
-- registration (TOC) order, on host (nil: NS.MigrationHosts[scope](); Profiles.lua and AccountStore.lua set those, and
-- until then the profile and char keys sit raw on FHKEllesmereDB). Run points: Profiles.lua (ADDON_LOADED after Attach,
-- PLAYER_LOGIN, every new active store: a switch, an import, Reset ALL, a first visit), AccountStore.lua (its Init),
-- and the features whose data can arrive later (SwingIntegration.lua HS.Migrate, WeaveTiming.lua Load). No Reset list
-- names _migrations, so no Reset clears a stamp (lead ruling, 2026-10-17). Nothing runs per frame or per event.
do
    local STAMPS={profile='_migrations',char='_migrations',account='migrations'}
    local list,byId,failed={},{},{}
    local function Raw() local db=_G.FHKEllesmereDB;return type(db)=='table' and db or nil end
    -- scope -> function returning its host table (Profiles.lua and AccountStore.lua replace these).
    NS.MigrationHosts={profile=Raw,char=Raw}
    -- Registers one migration {id, scope, run[, login]}; false (and one report) for a bad or repeated id.
    function NS.RegisterMigration(m)
        local id=type(m)=='table' and m.id
        if type(id)~='string' or id=='' or STAMPS[m.scope]==nil or type(m.run)~='function' or byId[id] then
            KitReport('Forever Refinements: migration not registered (bad or repeated id): '..tostring(id));return false
        end
        byId[id]=m;list[#list+1]=m
        return true
    end
    local function LoggedIn() local f=IsLoggedIn;return type(f)~='function' or f()==true end
    local function Pass(scope,host)
        if host==nil then local get=NS.MigrationHosts[scope];host=type(get)=='function' and get() or nil end
        if type(host)~='table' then return end
        local key=STAMPS[scope]
        local login
        for i=1,#list do
            local m=list[i]
            local stamps=host[key]
            if m.scope==scope and not failed[m.id] and not (type(stamps)=='table' and stamps[m.id]) then
                if m.login and login==nil then login=LoggedIn() end
                if login or not m.login then
                    local ok,r=pcall(m.run,host)
                    if not ok then
                        failed[m.id]=true
                        KitReport('Forever Refinements: migration '..m.id..' failed: '..tostring(r))
                    elseif r~=false then
                        stamps=host[key]
                        if type(stamps)~='table' then stamps={};host[key]=stamps end
                        stamps[m.id]=type(r)=='table' and r or true
                    end
                end
            end
        end
    end
    -- Runs the pending migrations of scope (nil: char, profile, account) on host (nil: the scope's own).
    function NS.RunMigrations(scope,host)
        if scope then return Pass(scope,host) end
        Pass('char');Pass('profile');Pass('account')
    end
    -- The registered ids in order, with their scopes (tests, the dev kit).
    function NS.Migrations()
        local out={}
        for i=1,#list do out[i]={id=list[i].id,scope=list[i].scope,login=list[i].login==true} end
        return out
    end
end

-- 3. Ellesmere internals (C6, C10, C11): the ONE guarded accessor for Ellesmere's module namespaces,
-- and one funnel for its private ('_') fields and globals. Public globals win where Ellesmere
-- publishes them. Missing means nil, never an error: the feature degrades.
do
    local PUBLIC_NS={
        EllesmereUINameplates='EllesmereNameplates_NS', -- 9.3.9, 9.4 and 9.4.1: EllesmereUINameplates.lua:32
    }
    local cache,cacheReg={},nil
    function NS.EUIModule(name)
        if type(name)~='string' then return nil end
        local pub=PUBLIC_NS[name]
        if pub then local t=_G[pub];if type(t)=='table' then return t end end
        local E=_G.EllesmereUI
        -- The accessor itself: every other read of _ModuleNS in the addon goes through NS.EUIModule
        -- (F1.11, L7-01; the RunIntegration accessor check enforces it).
        local reg=type(E)=='table' and E._ModuleNS or nil
        if type(reg)~='table' then return nil end
        if reg~=cacheReg then for k in pairs(cache) do cache[k]=nil end;cacheReg=reg end
        local t=cache[name]
        if t then return t end
        t=reg[name]
        if type(t)~='table' then return nil end -- not loaded yet: not cached, so a later call finds it
        cache[name]=t
        return t
    end
    NS.EllesmereModule=NS.EUIModule
    -- Private fields we read and the Ellesmere versions each was verified on: 9.3.9, 9.4 (52e68688), '9.4.1' = both upstream commits that report it,
    -- @c2a6f460 (2026-10-12) and @8badaf1e (2026-10-13, UR-1), '9.5.4' = @3a3b059f only (2026-10-14, UR2-10), '9.5.5' = @588483b9 only (2026-10-15, UR3-6; TIER_C.md).
    -- After an Ellesmere update re-check these names first. A name not listed still reads; record, not a gate.
    NS.EUI_FIELDS={
        -- unit frames (frames and the module namespace)
        _euiUnit='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_euiBaseUnit='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_ppFS='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_applyPowerPercentText='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',
        _ppTextOvr='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_euiTextZones='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_combatIndicator='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_btb='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',
        _petHappy='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_health='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',
        -- nameplates
        _threatNameOn='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_threatBdOn='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_castDrop='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_classicLevel='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',
        _fvLevelBox='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',
        -- action bars, data bars, resource bars, unlock mode
        _allButtons='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_flatButtons='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_PF='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_eabApplyAll='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',
        _DesatSettingChanged='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_restedBar='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_bar='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_text='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',
        _applySavedPositions='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_anchorLinksStamp='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',
        -- the slot each Resource Bars swing row carries (EUI_ResourceBars_SwingTimer.lua 9.3.9 :186), read to
        -- find the Main Hand and Ranged rows (SwingCursor.lua; wishlist #9)
        _def='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',
        -- the border object EllesmereUI.MakeBorder returns (9.3.9 EllesmereUI.lua:1118): its frame
        _frame='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',
        -- options rows (Ellesmere's DualRow and row addons): where inline swatches, eyes and sync icons attach
        _leftRegion='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_rightRegion='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_lastInline='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_control='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',
        -- core
        _dbRegistry='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5 (EllesmereUI.Lite)',
        -- absent in all of them (dead reads, remove the caller): _fvDivHost, _euiRarityBadge, _ntNoTarget, _csForever
    }
    NS.EUI_GLOBALS={
        _EUI_ResolvedPowerType='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_EUI_AbbrevDecimalCfg='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_ERB_ResolveHealthCfg='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',
        _ERB_ResolvePowerCfg='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_ERB_ResolveThresholdSpecEntry='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_ECL_AceDB='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',
        _ECL_ApplyCastCircle='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_EAB_UpdateKeybinds='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',
        -- Resource Bars' texture list (EllesmereUIResourceBars.lua:7447-7449 9.3.9/9.4, :7486-7488 @c2a6f460, :7542-7544 @8badaf1e, :7532-7534 @3a3b059f, :7550-7552 @588483b9)
        _ERB_BarTextures='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_ERB_BarTextureOrder='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',_ERB_BarTextureNames='9.3.9, 9.4, 9.4.1, 9.5.4, 9.5.5',
    }
    -- obj._x through one place; nil for a missing object or field, or a secret value.
    function NS.EUIField(obj,key)
        if type(obj)~='table' or key==nil then return nil end
        local v=obj[key]
        if v==nil or NS.IsSecret(v) then return nil end
        return v
    end
    -- _G._X (an Ellesmere private global), optionally of one type ('function', 'table').
    function NS.EUIGlobal(name,kind)
        if type(name)~='string' then return nil end
        local v=_G[name]
        if v==nil or (kind and type(v)~=kind) then return nil end
        return v
    end
end

-- 4. Event hub (C31): one frame per unit set, an event registered only while it has a subscriber,
-- one dispatch per event, no allocation per event. fn(event, ...) as an OnEvent body without self.
-- A handler error is reported once per key and the other handlers still run.
--   NS.On('PLAYER_TARGET_CHANGED', 'myFeature', fn)          NS.Off('PLAYER_TARGET_CHANGED', 'myFeature')
--   NS.On('UNIT_AURA', 'myFeature', fn, 'player', 'pet')      (RegisterUnitEvent with that unit set)
do
    local hubs={}  -- unit-set key ('' = no filter) -> {frame, lists = {event -> list}, units}
    local homes={} -- event -> {key -> hub}
    local function Compact(list)
        local j=0
        for i=1,list.n do
            local fn=list.fns[i]
            if fn then
                j=j+1
                if j~=i then
                    local k=list.keys[i]
                    list.fns[j],list.keys[j]=fn,k;list.index[k]=j
                end
            end
        end
        for i=j+1,list.n do list.fns[i],list.keys[i]=nil,nil end
        list.n,list.dirty=j,nil
    end
    -- CODEC-10 / PERF-5 (F1.HUB-ONCE): a handler that raises is reported once per key, as driver jobs are
    -- (one broken UNIT_AURA handler flooded errors in combat, B7R-01). It stays subscribed (a stand-down is the
    -- lead's behaviour call). F1.B13-RP-3: the failures are counted per key, so a handler that keeps raising silently
    -- is visible: NS.HubFailedKeys() (key -> count) is what /fdk verify and /fdk perf read.
    local failed={}
    function NS.HubFailedKeys() local o={};for k,n in pairs(failed) do o[k]=n end;return o end
    local function Dispatch(self,event,...)
        local hub=self.fhkHub
        local list=hub and hub.lists[event]
        if not list then return end
        local pre=kitBeforeEvent[event]
        if pre then pre() end
        list.depth=list.depth+1
        local fns,keys=list.fns,list.keys
        local probe=kitProbe
        for i=1,list.n do
            local fn=fns[i]
            if fn then
                if probe then Probe(1,'ev',keys[i],event) end
                local ok,err=pcall(fn,event,...)
                if probe then Probe(2,'ev',keys[i],event) end
                if not ok then local k=keys[i];local n=failed[k];failed[k]=(n or 0)+1;if not n then KitReport(err) end end
            end
        end
        list.depth=list.depth-1
        if list.dirty and list.depth==0 then Compact(list) end
    end
    local function Hub(u1,u2)
        local id=u1 and (u2 and (u1..'\1'..u2) or u1) or ''
        local hub=hubs[id]
        if hub then return hub end
        local f
        if id=='' and kitHubFrame then f=kitHubFrame;kitHubFrame=nil else f=KitFrame() end
        if not f or type(f.SetScript)~='function' then return nil end
        hub={frame=f,lists={},u1=u1,u2=u2}
        f.fhkHub=hub
        f:SetScript('OnEvent',Dispatch)
        hubs[id]=hub
        return hub
    end
    local function Register(hub,event)
        local f=hub.frame
        if hub.u1 then
            if type(f.RegisterUnitEvent)~='function' then return false end
            if hub.u2 then return (pcall(f.RegisterUnitEvent,f,event,hub.u1,hub.u2)) end
            return (pcall(f.RegisterUnitEvent,f,event,hub.u1))
        end
        return (pcall(f.RegisterEvent,f,event))
    end
    function NS.Off(event,key)
        local home=homes[event]
        local hub=home and home[key]
        if not hub then return false end
        home[key]=nil
        local list=hub.lists[event]
        local i=list and list.index[key]
        if not i then return false end
        list.fns[i]=false;list.index[key]=nil;list.live=list.live-1
        if list.depth>0 then list.dirty=true else Compact(list) end
        if list.live<=0 then
            list.live=0
            pcall(hub.frame.UnregisterEvent,hub.frame,event)
            local pre=kitBeforeEvent[event]
            if pre then pre() end
        end
        return true
    end
    function NS.On(event,key,fn,u1,u2)
        if type(event)~='string' or key==nil or type(fn)~='function' then return false end
        if type(u1)~='string' then u1,u2=nil,nil elseif type(u2)~='string' then u2=nil end
        local home=homes[event]
        if not home then home={};homes[event]=home end
        local hub=Hub(u1,u2)
        if not hub then return false end
        if home[key] and home[key]~=hub then NS.Off(event,key) end
        local list=hub.lists[event]
        if not list then list={n=0,live=0,depth=0,fns={},keys={},index={}};hub.lists[event]=list end
        local i=list.index[key]
        if i then list.fns[i]=fn;return true end
        if list.live==0 and not Register(hub,event) then return false end
        list.n=list.n+1;list.fns[list.n]=fn;list.keys[list.n]=key;list.index[key]=list.n
        list.live=list.live+1
        home[key]=hub
        return true
    end
    -- Every event a key subscribes to (a feature turning off).
    function NS.OffAll(key)
        for event,home in pairs(homes) do if home[key] then NS.Off(event,key) end end
    end
    -- Live subscribers of an event, over every unit set (tests, diagnostics).
    function NS.EventSubscribers(event)
        local n=0
        for _,hub in pairs(hubs) do local list=hub.lists[event];if list then n=n+list.live end end
        return n
    end
end

-- 5. Timers and combat deferral (C30, C32, C50). Ellesmere 9.3.9 and 9.4 both ship
-- EllesmereUI.Tick.NewDriver, Tick.NewAnimTicker and EllesmereUI.NewCombatQueue
-- (EllesmereUI_Ticker.lua, identical in both); the kit runs on them with frames born above, and
-- on its own self-hiding copies of the same contract when an older core lacks them.
--   NS.Driver(key, fn)            per frame, fn(elapsed); remove with NS.Driver(key, nil)
--   NS.Driver(key, fn, interval)  every interval seconds, fn(elapsed); same removal
--   NS.AfterCombat(key, fn)       now when out of combat, else once after combat (coalesced by key)
do
    local drv
    -- One keyed job list, the kit's own design for its fallbacks (the event hub's mark-and-compact lists; AGENTS H6:
    -- written from the contract, not from Ellesmere's source; F4.RF-QW1). Jobs run in the order they were added; a
    -- job added while the list runs waits for the next run; a job dropped while the list runs does not run again.
    -- A drop marks its slot and the list compacts after the run, so no path allocates once the arrays have grown.
    local function JobList()
        local L={n=0,live=0,running=false,dirty=false}
        local keys,fns,slot={}, {}, {}
        local function Compact()
            local j=0
            for i=1,L.n do
                local fn=fns[i]
                if fn then j=j+1;keys[j]=keys[i];fns[j]=fn;slot[keys[j]]=j end
            end
            for i=j+1,L.n do keys[i]=nil;fns[i]=nil end
            L.n=j;L.dirty=false
        end
        -- Adds or replaces; true when the key is new.
        function L.Set(key,fn)
            local i=slot[key]
            if i then fns[i]=fn;return false end
            local n=L.n+1
            L.n=n;keys[n]=key;fns[n]=fn;slot[key]=n;L.live=L.live+1
            return true
        end
        -- true when the key was there.
        function L.Drop(key)
            local i=slot[key]
            if not i then return false end
            slot[key]=nil;fns[i]=false;L.live=L.live-1
            if L.running then L.dirty=true else Compact() end
            return true
        end
        -- Every job once with arg; with report, a job that raises is reported as report(key, err) and the rest run.
        -- kind (with report): the probe kind each job is timed under while a provider is set.
        function L.Run(report,arg,kind)
            L.running=true
            local probe=kind and kitProbe
            for i=1,L.n do
                local fn=fns[i]
                if fn then
                    if report then
                        if probe then Probe(1,kind,keys[i]) end
                        local ok,err=pcall(fn,arg)
                        if probe then Probe(2,kind,keys[i]) end
                        if not ok then report(keys[i],err) end
                    else fn(arg) end
                end
            end
            L.running=false
            if L.dirty then Compact() end
        end
        function L.Clear()
            for i=1,L.n do slot[keys[i]]=nil;keys[i]=nil;fns[i]=nil end
            L.n,L.live,L.dirty=0,0,false
        end
        function L.Has(key) return slot[key]~=nil end
        return L
    end
    -- The per-frame driver when Ellesmere has no Tick.NewDriver: its jobs come wrapped by Guard below, so the
    -- list runs them bare; the frame shows only while a job is live.
    local function OwnDriver(frame)
        frame=frame or KitFrame()
        local jobs=JobList()
        if frame then
            frame:Hide()
            frame:SetScript('OnUpdate',function(self,elapsed)
                jobs.Run(nil,elapsed)
                if jobs.live==0 then self:Hide() end
            end)
        end
        local d={Has=jobs.Has}
        function d.Add(key,fn)
            if key==nil or type(fn)~='function' then return end
            if jobs.Set(key,fn) and jobs.live==1 and frame then frame:Show() end
        end
        function d.Remove(key)
            if jobs.Drop(key) and jobs.live==0 and frame then frame:Hide() end
        end
        function d.Count() return jobs.live end
        return d
    end
    local function Driver()
        if drv then return drv end
        local E=_G.EllesmereUI
        local T=type(E)=='table' and type(E.Tick)=='table' and E.Tick or nil
        local frame=kitDriverFrame;kitDriverFrame=nil
        if T and type(T.NewDriver)=='function' then
            local ok,d=pcall(T.NewDriver,frame or KitFrame())
            if ok and type(d)=='table' and type(d.Add)=='function' then drv=d;return drv end
        end
        drv=OwnDriver(frame)
        return drv
    end
    -- Interval jobs share one ticker per interval (4 Hz pollers wake together, C30). On Ellesmere's
    -- NewAnimTicker the engine sleeps between fires; without it, one per-frame job per interval.
    local groups,homes={},{}
    -- The per-frame job keys we gave Ellesmere's driver (NS.DriverKeys; the driver itself lists none).
    local frameKeys={}
    -- LT-014 (F4.RR-08, RS-09): a job that raises never stops the jobs after it, and its error is reported
    -- once per key (not every tick: a popup storm in combat under scriptErrors). The job keeps its slot.
    local failed={}
    local function Failed(key,err)
        if failed[key] then return end
        failed[key]=true
        KitReport(err)
    end
    -- One wrapper per key, rebuilt only when the key gets another function (bounded by the keys; a job
    -- re-added with the same function on every event allocates nothing).
    local guardFn,guardOf={},{}
    local function Guard(key,fn)
        if guardFn[key]~=fn then
            guardFn[key]=fn
            guardOf[key]=function(elapsed)
                local probe=kitProbe
                if probe then Probe(1,'job',key) end
                local ok,err=pcall(fn,elapsed)
                if probe then Probe(2,'job',key) end
                if not ok then Failed(key,err) end
            end
        end
        return guardOf[key]
    end
    local function NewGroup(interval)
        local g={jobs=JobList(),interval=interval}
        local function Run(dt)
            g.jobs.Run(Failed,dt,'job')
            return g.jobs.live>0
        end
        local E=_G.EllesmereUI
        local T=type(E)=='table' and type(E.Tick)=='table' and E.Tick or nil
        local host=kitTickerFrame or KitFrame()
        if T and type(T.NewAnimTicker)=='function' and host and type(host.CreateAnimationGroup)=='function' then
            local ok,t=pcall(T.NewAnimTicker,host,function()
                local now=type(GetTime)=='function' and GetTime() or nil
                local dt=interval
                if now and g.last then dt=now-g.last end
                g.last=now
                return Run(dt)
            end,interval)
            if ok and type(t)=='table' and type(t.Start)=='function' then
                g.Start=function() g.last=type(GetTime)=='function' and GetTime() or nil;t.Start(interval) end
                g.Stop=t.Stop
                return g
            end
        end
        local acc=0
        local id='fhk.every.'..tostring(interval)
        local function Tick(elapsed)
            acc=acc+elapsed
            if acc<interval then return end
            local dt=acc;acc=0
            if not Run(dt) then g.pump=nil;Driver().Remove(id) end
        end
        g.Start=function() acc=0;g.pump=true;Driver().Add(id,Tick) end
        g.Stop=function() g.pump=nil;Driver().Remove(id) end
        return g
    end
    local function Stop(key)
        local g=homes[key]
        if g then
            homes[key]=nil
            if g.jobs.Drop(key) and g.jobs.live==0 then g.Stop() end
        end
        frameKeys[key]=nil
        if drv then drv.Remove(key) end
    end
    -- One per-frame job (the kit's own plumbing and NS.Driver's per-frame form). Per-frame jobs run on Ellesmere's
    -- Tick.NewDriver, which calls them bare: the guard is the boundary.
    local function FrameJob(key,fn)
        Driver().Add(key,Guard(key,fn))
        frameKeys[key]=true
    end
    function NS.Driver(key,fn,interval)
        if key==nil then return false end
        if type(fn)~='function' then Stop(key);return true end
        if type(interval)=='number' and interval==interval and interval>0 then
            if drv and drv.Has(key) then drv.Remove(key) end
            local g=groups[interval]
            if not g then g=NewGroup(interval);groups[interval]=g end
            local old=homes[key]
            if old and old~=g then Stop(key) end
            if not g.jobs.Set(key,fn) then return true end
            homes[key]=g
            if g.jobs.live==1 then g.Start() end
            return true
        end
        if homes[key] then Stop(key) end
        FrameJob(key,fn)
        return true
    end
    function NS.DriverHas(key) return homes[key]~=nil or (drv~=nil and drv.Has(key)) end
    -- Jobs running now: per-frame jobs plus interval jobs (zero means no timer code runs).
    function NS.DriverCount()
        local n=drv and drv.Count() or 0
        for _,g in pairs(groups) do n=n+g.jobs.live-(g.pump and 1 or 0) end -- the fallback pump is not a job
        return n
    end
    -- F3.FDK16-K1: the keys of the jobs running now, into out (out[key]=true), for the dev kit's per-feature cost
    -- check (its job count drifted while other features' jobs started or ended). Read only; called by the kit alone.
    function NS.DriverKeys(out)
        if type(out)~='table' then return nil end
        for key in pairs(homes) do out[key]=true end
        for key in pairs(frameKeys) do
            if drv and drv.Has(key) then out[key]=true else frameKeys[key]=nil end
        end
        return out
    end

    -- Keyed one-shot timers and the next-frame coalescer (F4.RF-CORESVC; ADR-0001 s3.3, EVT-03, PERF-03). Both run on
    -- one per-frame job each ('fhk.kit.after', 'fhk.kit.soon') that exists only while something is pending, so idle
    -- costs nothing. A key keeps one slot for the session: re-arming writes into that slot and allocates nothing once the
    -- key has been seen. A fn that raises is reported once per key; the other keys still run. Something armed while the
    -- list runs waits for the next frame. Timers count the driver's frame time (no clock read of their own).
    --   NS.After(key, seconds, fn)  fn once after seconds (0: next frame); arming again replaces the pending call
    --   NS.After(key, nil)          cancels it
    --   NS.Soon(key, fn)            fn once next frame, however often it is armed before then; NS.Soon(key, nil) cancels
    --   NS.Repainter(key, fn)       a handler for NS.On that arms NS.Soon(key, fn): a value repaint, coalesced per frame
    local function Slots()
        return {n=0,live=0,gen=0,keys={},fns={},slot={},failed={}}
    end
    local function Slot(T,key)
        local i=T.slot[key]
        if i then return i end
        i=T.n+1;T.n=i;T.keys[i]=key;T.fns[i]=false;T.slot[key]=i
        return i
    end
    local function Fire(T,i,kind)
        local fn,key=T.fns[i],T.keys[i]
        T.fns[i]=false;T.live=T.live-1
        local probe=kitProbe
        if probe then Probe(1,kind,key) end
        local ok,err=pcall(fn)
        if probe then Probe(2,kind,key) end
        if not ok and not T.failed[key] then T.failed[key]=true;KitReport(err) end
    end
    local A,AFTER=Slots(),'fhk.kit.after'
    local due,armedAt,clock,nextDue={}, {}, 0, math.huge
    local function AfterTick(elapsed)
        if type(elapsed)=='number' and elapsed==elapsed and elapsed>0 then clock=clock+elapsed end
        if clock<nextDue then return end
        A.gen=A.gen+1
        local gen=A.gen
        for i=1,A.n do
            if A.fns[i] and armedAt[i]~=gen and due[i]<=clock then Fire(A,i,'after') end
        end
        nextDue=math.huge
        for i=1,A.n do if A.fns[i] and due[i]<nextDue then nextDue=due[i] end end
        if A.live<=0 then A.live=0;Stop(AFTER) end
    end
    function NS.After(key,seconds,fn)
        if key==nil then return false end
        if fn==nil then
            local i=A.slot[key]
            if i and A.fns[i] then A.fns[i]=false;A.live=A.live-1;if A.live<=0 then A.live=0;nextDue=math.huge;Stop(AFTER) end end
            return true
        end
        if type(fn)~='function' or type(seconds)~='number' or seconds~=seconds or seconds<0 then return false end
        local i=Slot(A,key)
        if not A.fns[i] then A.live=A.live+1 end
        A.fns[i]=fn;due[i]=clock+seconds;armedAt[i]=A.gen
        if due[i]<nextDue then nextDue=due[i] end
        if A.live==1 then FrameJob(AFTER,AfterTick) end
        return true
    end
    function NS.AfterPending(key) local i=key~=nil and A.slot[key];return i and A.fns[i] and true or false end
    local B,SOON,soonAt=Slots(),'fhk.kit.soon',{}
    local function SoonFlush()
        B.gen=B.gen+1
        local gen=B.gen
        for i=1,B.n do
            if B.fns[i] and soonAt[i]~=gen then Fire(B,i,'soon') end
        end
        if B.live<=0 then B.live=0;Stop(SOON) end
    end
    local function Arm(i,fn)
        if not B.fns[i] then B.live=B.live+1;soonAt[i]=B.gen;if B.live==1 then FrameJob(SOON,SoonFlush) end end
        B.fns[i]=fn
    end
    function NS.Soon(key,fn)
        if key==nil then return false end
        if fn==nil then
            local i=B.slot[key]
            if i and B.fns[i] then B.fns[i]=false;B.live=B.live-1;if B.live<=0 then B.live=0;Stop(SOON) end end
            return true
        end
        if type(fn)~='function' then return false end
        Arm(Slot(B,key),fn)
        return true
    end
    function NS.SoonPending(key) local i=key~=nil and B.slot[key];return i and B.fns[i] and true or false end
    -- PERF-03: only for idempotent repaints that re-read live state when they run (the event's arguments are not
    -- passed on); never for edge events (a cast start, a target's identity), which must each be handled. One marker per
    -- key, built on the first call (F4.RF-P1 adopts it for the PLAYER_TARGET_CHANGED painters).
    local marks={}
    function NS.Repainter(key,fn)
        if key==nil or type(fn)~='function' then return nil end
        local m=marks[key]
        if m and m.fn==fn then return m.mark end
        local i=Slot(B,key)
        m={fn=fn,mark=function() Arm(i,fn) end}
        marks[key]=m
        return m.mark
    end

    local queue
    local NOOP=function() end
    -- The combat queue when Ellesmere has no NewCombatQueue: two job lists, so a fn deferred while the
    -- finished combat's fns run waits for the next combat end (F4.RF-QW1).
    local function ReportJob(_,err) KitReport(err) end
    local function OwnQueue(frame)
        frame=frame or KitFrame()
        local pending,running=JobList(),JobList()
        if frame then
            frame:SetScript('OnEvent',function(self)
                self:UnregisterEvent('PLAYER_REGEN_ENABLED')
                pending,running=running,pending
                running.Run(ReportJob)
                running.Clear()
            end)
        end
        local q={}
        function q.Defer(key,fn)
            if key==nil or type(fn)~='function' then return end
            if pending.Set(key,fn) and pending.live==1 and frame then frame:RegisterEvent('PLAYER_REGEN_ENABLED') end
        end
        function q.Has(key) return pending.Has(key) end
        return q
    end
    local function Queue()
        if queue then return queue end
        local E=_G.EllesmereUI
        local frame=kitQueueFrame;kitQueueFrame=nil
        if type(E)=='table' and type(E.NewCombatQueue)=='function' then
            local ok,q=pcall(E.NewCombatQueue,frame or KitFrame())
            if ok and type(q)=='table' and type(q.Defer)=='function' then queue=q;return queue end
        end
        queue=OwnQueue(frame)
        return queue
    end
    -- fn runs now when out of combat (returns true), else once when combat ends: a key keeps one
    -- pending fn, the latest. The fn must re-read live state when it runs.
    function NS.AfterCombat(key,fn)
        if key==nil or type(fn)~='function' then return false end
        if not NS.InCombat() then
            if queue and queue.Has(key) then queue.Defer(key,NOOP) end
            fn()
            return true
        end
        Queue().Defer(key,fn)
        return false
    end
    -- Drops a pending fn (Ellesmere's queue has no cancel: the slot keeps a no-op).
    function NS.CancelAfterCombat(key)
        if queue and key~=nil and queue.Has(key) then queue.Defer(key,NOOP) end
    end
    function NS.AfterCombatPending(key) return queue~=nil and key~=nil and queue.Has(key) or false end
end

-- 6. Hooks and wrappers (FIX_LIST decision 1, PLAN rule 6). A feature key is one boolean, kept as an
-- upvalue of every hook and wrapper body for that key: an installed hook early-returns on it while
-- the feature is off, an installed wrapper calls straight through. Nothing installs until the
-- feature is first turned on; hooks cannot be removed, so they stay, idle.
--   NS.EUIFeature('plateDim', on)                         set the flag (installs what waits for it)
--   NS.EUIHook(plate, 'UpdateAlpha', PostAlpha, 'plateDim')  post-hook (hooksecurefunc), lazily
--   NS.EUIWrap('GetLevelColor', function(orig, ...) local r, g, b = orig(...) ... end, 'levelColor')
do
    local features={}
    -- SC6C-4 (F4.SC-06): an error boundary. Our hook body or wrapper runs inside Ellesmere's own call chain (its
    -- plate fade loop, its plate styling), so an error of ours must never unwind Ellesmere's function: it is
    -- caught and reported once per feature key (as the driver's jobs are). A hook body or wrapper that raised stands
    -- down for the session (a wrapper passes Ellesmere's call straight through). An error raised inside Ellesmere's
    -- own function is Ellesmere's: it is never ours to report. No allocation per call: a successful
    -- wrapper's results go through one reused buffer, with their count (nil holes kept).
    local failed={}
    local function Fail(key,err) if not failed[key] then failed[key]=true;KitReport(err) end end
    local buf,nbuf,unpack={},0,unpack or table.unpack
    local function Keep(ok,...)
        if not ok then return false,... end
        nbuf=select('#',...)
        for i=1,nbuf do buf[i]=(select(i,...)) end
        return true
    end
    local function Feature(key)
        local F=features[key]
        if F then return F end
        local on=false
        -- hooks: hooks waiting for the first on, target -> method -> fn (frames held weakly, so
        -- recycled plates are not kept alive); wraps: this feature's wrapper records.
        F={hooks=setmetatable({},{__mode='k'}),wraps={}}
        function F.Set(v) on=v==true end
        function F.Is() return on end
        -- F1.B12-RP-2: a hook body that raised stands down for the session after its one report, as a wrapper does.
        function F.Guard(fn)
            local dead=false
            return function(...)
                if dead or not on then return end
                local ok,err=pcall(fn,...)
                if not ok then dead=true;Fail(key,err) end
            end
        end
        -- F1.B12-RS-1: fn gets a guarded orig. Ellesmere's function runs once per call: when it raises, its own
        -- error goes on to Ellesmere's caller (no report, the wrapper stays); when our body raises after orig
        -- returned, the caller gets orig's kept results; before it, orig runs once, untouched. Only our own error is
        -- reported and stands the wrapper down. Per-wrapper buffers, no allocation per call.
        function F.Through(orig,fn)
            local live,state,oerr=true,0,nil -- state: 0 orig not run, 1 returned, 2 raised
            local ob,nob={},0
            local function Took(ok,...)
                if not ok then state=2;oerr=(...);error(oerr,0) end
                state=1;nob=select('#',...)
                for i=1,nob do ob[i]=(select(i,...)) end
                return ...
            end
            local function O(...) return Took(pcall(orig,...)) end
            return function(...)
                if not (on and live) then return orig(...) end
                state=0
                local ok,err=Keep(pcall(fn,O,...))
                if ok then return unpack(buf,1,nbuf) end
                if state==2 then local e=oerr;oerr=nil;error(e,0) end
                live=false;Fail(key,err)
                if state==1 then return unpack(ob,1,nob) end
                return orig(...)
            end,
                function() live=false end
        end
        features[key]=F
        return F
    end
    local GLOBAL={} -- stands for _G in the hook registry
    local installed=setmetatable({},{__mode='k'}) -- target -> method -> featureKey -> true
    local function Hooked(target,method,key)
        local t=installed[target];local m=t and t[method]
        return m~=nil and m[key]==true
    end
    local function Install(target,method,fn,key)
        if Hooked(target,method,key) then return true end
        if type(hooksecurefunc)~='function' then return false end
        local body=Feature(key).Guard(fn)
        local ok
        if target==GLOBAL then
            if type(_G[method])~='function' then return false end
            ok=pcall(hooksecurefunc,method,body)
        else
            if type(target[method])~='function' then return false end
            ok=pcall(hooksecurefunc,target,method,body)
        end
        if not ok then return false end
        local t=installed[target];if not t then t={};installed[target]=t end
        local m=t[method];if not m then m={};t[method]=m end
        m[key]=true
        return true
    end
    local wraps={} -- name -> featureKey -> rec
    local ours=setmetatable({},{__mode='k'}) -- wrapper -> rec
    local recheckOn
    local function Live(rec)
        local E=_G.EllesmereUI
        local cur=type(E)=='table' and E[rec.name] or nil
        for _=1,16 do
            if cur==nil then return false end
            if cur==rec.wrapper then return true end
            local r=ours[cur]
            if not r then return false end
            cur=r.orig
        end
        return false
    end
    local function Wrap(rec)
        if rec.wrapper and Live(rec) then return true end
        local E=_G.EllesmereUI
        local orig=type(E)=='table' and E[rec.name] or nil
        if type(orig)~='function' then return false end
        if rec.kill then rec.kill() end -- an old wrapper still referenced somewhere passes through
        local w,kill=rec.F.Through(orig,rec.fn)
        rec.orig,rec.wrapper,rec.kill=orig,w,kill
        ours[w]=rec
        E[rec.name]=w
        if not recheckOn then
            recheckOn=true
            -- Ellesmere may assign the function again (a module reload or a late file): re-wrap.
            NS.On('PLAYER_ENTERING_WORLD','fhk.kit.wraps',function() NS.EUIRecheck() end)
        end
        return true
    end
    function NS.EUIFeature(key,on)
        if key==nil then return false end
        local F=Feature(key)
        F.Set(on)
        if not F.Is() then return false end
        for target,methods in pairs(F.hooks) do
            for method,fn in pairs(methods) do Install(target,method,fn,key) end
            F.hooks[target]=nil
        end
        for _,rec in pairs(F.wraps) do Wrap(rec) end
        return true
    end
    function NS.EUIFeatureOn(key) local F=key~=nil and features[key];return F and F.Is() or false end
    -- Post-hook target[method] (target nil or _G: the global function method). True once installed;
    -- false while the feature is off (it installs when the feature turns on) or the target is missing.
    -- One fn per (target, method, featureKey): a second call never installs a second hook.
    function NS.EUIHook(target,method,fn,key)
        if type(method)~='string' or type(fn)~='function' or key==nil then return false end
        if target==nil or target==_G then target=GLOBAL elseif type(target)~='table' then return false end
        if Hooked(target,method,key) then return true end
        local F=Feature(key)
        if F.Is() then return Install(target,method,fn,key) end
        local list=F.hooks[target]
        if not list then list={};F.hooks[target]=list end
        if list[method]==nil then list[method]=fn end
        return false
    end
    function NS.EUIHooked(target,method,key)
        if target==nil or target==_G then target=GLOBAL end
        return Hooked(target,method,key)
    end
    -- Call-through wrapper on a PUBLIC EllesmereUI.<name> function that Ellesmere calls through
    -- the table (Range_SweepBeyond, GetLevelColor). fn(orig, ...) must call orig and return its
    -- results, adjusted. While the feature is off the wrapper returns orig(...) untouched.
    function NS.EUIWrap(name,fn,key)
        if type(name)~='string' or name:sub(1,1)=='_' or type(fn)~='function' or key==nil then return false end
        local byKey=wraps[name]
        if not byKey then byKey={};wraps[name]=byKey end
        local rec=byKey[key]
        local F=Feature(key)
        if not rec then rec={name=name,fn=fn,F=F};byKey[key]=rec;F.wraps[#F.wraps+1]=rec end
        if F.Is() then return Wrap(rec) end
        return false
    end
    -- Re-wraps every wrapper of a feature that is on and no longer in Ellesmere's call chain.
    function NS.EUIRecheck()
        for _,byKey in pairs(wraps) do
            for _,rec in pairs(byKey) do if rec.F.Is() then Wrap(rec) end end
        end
    end
    function NS.EUIWrapped(name,key)
        local rec=wraps[name] and wraps[name][key]
        return rec~=nil and rec.wrapper~=nil and Live(rec)
    end

    -- Blizzard post-hooks and frame script hooks with per-key subscribers (F4.RF-CORESVC; ADR-0001 s3.3, EVT-05,
    -- XCUT-23). One real hook per (target, name), installed on the first subscriber and kept (hooks cannot be removed);
    -- subscribing again replaces that key's fn; fn nil unsubscribes, so off is an empty list and the installed body
    -- returns at once. A subscriber runs as a boundary (EVT-06): one that raises is reported once and stands down (it is
    -- unsubscribed; its feature subscribes again on its next enable). No allocation per call.
    --   NS.SecureHook(target, method, key, fn)  hooksecurefunc on a Blizzard function (Tier A): target nil or _G for the
    --                                           global function method, else target[method]. Never an Ellesmere function
    --                                           (Tier C goes through NS.EUIHook).
    --   NS.FrameScript(frame, script, key, fn)  frame:HookScript(script) (Tier A on our or Blizzard frames, Tier B on
    --                                           Ellesmere's).
    -- Each returns true while key is subscribed; false when the target (function, frame or script) is missing.
    local lists=setmetatable({},{__mode='k'}) -- target -> name -> list
    local function Compact(L)
        local j=0
        for n=1,L.n do
            local fn=L.fns[n]
            if fn then j=j+1;if j~=n then local k=L.keys[n];L.fns[j],L.keys[j]=fn,k;L.index[k]=j end end
        end
        for n=j+1,L.n do L.fns[n],L.keys[n]=nil,nil end
        L.n,L.dirty=j,nil
    end
    -- A drop while the list runs marks the slot; the list compacts after the run.
    local function Drop(L,i)
        local k=L.keys[i]
        L.fns[i]=false;L.index[k]=nil;L.live=L.live-1
        if L.depth>0 then L.dirty=true else Compact(L) end
    end
    local function NewList()
        local L={n=0,live=0,depth=0,fns={},keys={},index={}}
        function L.body(...)
            if L.live<=0 then return end
            L.depth=L.depth+1
            local fns,keys,probe=L.fns,L.keys,kitProbe
            for i=1,L.n do
                local fn=fns[i]
                if fn then
                    if probe then Probe(1,'hook',keys[i]) end
                    local ok,err=pcall(fn,...)
                    if probe then Probe(2,'hook',keys[i]) end
                    if not ok then Fail(keys[i],err);if fns[i]==fn then Drop(L,i) end end
                end
            end
            L.depth=L.depth-1
            if L.dirty and L.depth==0 then Compact(L) end
        end
        return L
    end
    local function Subscribe(target,name,key,fn,install)
        local byName=lists[target]
        local L=byName and byName[name]
        if fn==nil then
            local i=L and L.index[key]
            if i then Drop(L,i) end
            return false
        end
        if not L then
            L=NewList()
            if not install(target,name,L.body) then return false end
            if not byName then byName={};lists[target]=byName end
            byName[name]=L
        end
        local i=L.index[key]
        if i then L.fns[i]=fn;return true end
        i=L.n+1;L.n=i;L.fns[i]=fn;L.keys[i]=key;L.index[key]=i;L.live=L.live+1
        return true
    end
    local function HookFunction(target,method,body)
        if type(hooksecurefunc)~='function' then return false end
        if target==GLOBAL then
            if type(_G[method])~='function' then return false end
            return (pcall(hooksecurefunc,method,body))
        end
        if type(target[method])~='function' then return false end
        return (pcall(hooksecurefunc,target,method,body))
    end
    local function HookFrame(frame,script,body)
        if type(frame.HookScript)~='function' then return false end
        return (pcall(frame.HookScript,frame,script,body))
    end
    function NS.SecureHook(target,method,key,fn)
        if type(method)~='string' or key==nil or (fn~=nil and type(fn)~='function') then return false end
        if target==nil or target==_G then target=GLOBAL
        elseif type(target)~='table' or target==_G.EllesmereUI then return false end
        return Subscribe(target,method,key,fn,HookFunction)
    end
    function NS.FrameScript(frame,script,key,fn)
        if type(frame)~='table' or type(script)~='string' or key==nil or (fn~=nil and type(fn)~='function') then return false end
        return Subscribe(frame,script,key,fn,HookFrame)
    end
    -- Live subscribers of one hook (tests and the off-cost checks; target nil or _G: a global function).
    function NS.HookSubscribers(target,name)
        if target==nil or target==_G then target=GLOBAL end
        local byName=lists[target];local L=byName and byName[name]
        return L and L.live or 0
    end
end

-- 7. Pools, scratch tables, slash commands, tracing and the profiler seam (F4.RF-CORESVC; ADR-0001 s3.3).
--   NS.Pool(kind, create, reset)  one pool per kind (the first call's create and reset are kept): P.Acquire(...) reuses a
--                                 released object or returns create(...); P.Release(obj) runs reset(obj) and keeps it;
--                                 P.ReleaseAll() releases every acquired one; P.Active() counts them. Nothing is ever
--                                 freed: frames are never collected anyway, so a pool bounds them.
--   NS.Scratch(key)               the same table for key on every call, wiped: for per-call working tables (PERF-02).
--   NS.Slash(name, aliases, fn)   SLASH_<NAME>1.. and SlashCmdList.NAME; again with the same name replaces fn (the first
--                                 aliases stay). A name another addon or a raw site already holds is refused.
--   NS.SetTrace(topic, on)        NS.Trace(topic, ...) prints for the topics that are on; NS.Trace is nil while none is,
--                                 so a site costs one test: `if NS.Trace then NS.Trace('topic', ...) end`. NS.TraceInto
--                                 (setter) calls setter(fn or nil) now and on every change, for a file-local upvalue:
--                                 `local Trace; NS.TraceInto(function(t) Trace=t end)`, then `if Trace then ... end`.
--   NS.SetProbe(fn)               the profiler seam above (nil takes it off); false for anything but a function or nil.
do
    local pools={}
    function NS.Pool(kind,create,reset)
        if kind==nil then return nil end
        local P=pools[kind]
        if P then return P end
        if type(create)~='function' or (reset~=nil and type(reset)~='function') then return nil end
        local free,nfree,used,nused={},0,{},0 -- used[obj]: true while acquired, false once released (the slot stays)
        P={}
        function P.Acquire(...)
            local obj
            if nfree>0 then obj=free[nfree];free[nfree]=nil;nfree=nfree-1
            else obj=create(...);if obj==nil then return nil end end
            used[obj]=true;nused=nused+1
            return obj
        end
        function P.Release(obj)
            if obj==nil or used[obj]~=true then return false end
            used[obj]=false;nused=nused-1
            if reset then reset(obj) end
            nfree=nfree+1;free[nfree]=obj
            return true
        end
        function P.ReleaseAll() for obj,on in pairs(used) do if on then P.Release(obj) end end end
        function P.Active() return nused end
        pools[kind]=P
        return P
    end
    local scratch={}
    function NS.Scratch(key)
        if key==nil then return nil end
        local t=scratch[key]
        if not t then t={};scratch[key]=t;return t end
        for k in pairs(t) do t[k]=nil end
        return t
    end
    local slashFns={}
    function NS.Slash(name,aliases,fn)
        if type(name)~='string' or not name:match('^[%w_]+$') or type(aliases)~='table' or type(fn)~='function' then return false end
        local list=SlashCmdList
        if type(list)~='table' then return false end
        local id=name:upper()
        if not slashFns[id] then
            if list[id]~=nil or #aliases==0 then return false end
            for i=1,#aliases do local a=aliases[i];if type(a)~='string' or a:sub(1,1)~='/' then return false end end
            for i=1,#aliases do _G['SLASH_'..id..i]=aliases[i] end
            list[id]=function(msg,box) return slashFns[id](msg,box) end
        end
        slashFns[id]=fn
        return true
    end
    local topics,on,setters={},0,{}
    local function Trace(topic,...)
        if not topics[topic] then return end
        local n=select('#',...)
        local text=tostring(topic)..':'
        for i=1,n do text=text..' '..tostring((select(i,...))) end
        local p=print
        if type(p)=='function' then p('Forever Refinements trace '..text) end
    end
    function NS.SetTrace(topic,want)
        if type(topic)~='string' then return false end
        want=want==true
        if (topics[topic]==true)~=want then topics[topic]=want or nil;on=on+(want and 1 or -1) end
        local t=on>0 and Trace or nil
        if NS.Trace~=t then NS.Trace=t;for i=1,#setters do setters[i](t) end end
        return true
    end
    function NS.TraceInto(setter)
        if type(setter)~='function' then return false end
        setters[#setters+1]=setter
        setter(NS.Trace)
        return true
    end
    function NS.SetProbe(fn)
        if fn~=nil and type(fn)~='function' then return false end
        kitProbe=fn
        return true
    end
end

-- Hover descriptions (player, 2026-10-06: every row has one). Wraps a Row callback so rows and
-- cog rows without a tooltip take one from tips (by label, or 'Owner > Label' for cog rows)
-- or from the shared wording for standard controls. Agent D's original lives in Warnings.lua.
local SHARED_TIPS={['Icon Size']='Width and height of each icon, in pixels.',Size='Width and height of the button, in pixels.',
    Spacing='Gap between icons, in pixels.',['Bar Spacing']='Gap between icons, in pixels.',
    Orientation='Lay the icons out in a row or a column.',['Bar Orientation']='Lay the icons out in a row or a column.',
    ['Opacity %']='How opaque the element is. 100 is fully solid.',Width='Width in pixels.',Height='Height in pixels.',
    ['Font Size']='Size of the text.',['Text Size']='Size of the text.',['Vertical Offset']='Moves it up or down, in pixels.',
    ['Horizontal Offset']='Moves it left or right, in pixels.',['Border Size']='Border thickness in pixels. 0 hides the border.',
    ['Bar Texture']='The fill texture, from Ellesmere\'s texture list. None is a flat fill.',Lane='Where this warning shows: the top lane or above your character.',
    Sound='The sound this warning plays when it appears.',Outline='The outline drawn around the text.',
    ['X Offset']='Moves it left or right, in pixels.',['Y Offset']='Moves it up or down, in pixels.'}
NS.EllesmereSharedTips=SHARED_TIPS
function NS.EllesmereTipRows(Row,tips)
    tips=type(tips)=='table' and tips or {}
    local function Find(key,owner)
        local t=owner and tips[owner..' > '..key] or tips[key] or SHARED_TIPS[key]
        if t==nil and type(key)=='string' and key:find('^Reset ') then t='Restores this section\'s defaults.' end
        if t==nil and type(tips[1])=='function' then t=tips[1](key,owner) end
        return t
    end
    local function Fill(c,owner)
        if type(c)~='table' then return end
        local key=c.text or c.label
        if type(key)=='string' and key~='' and c.tooltip==nil and c.type~='label' then c.tooltip=Find(key,owner) end
        for _,tool in ipairs({'cog','move'}) do
            local o=c[tool]
            if type(o)=='table' and type(o.rows)=='table' then for _,r in ipairs(o.rows) do Fill(r,c.text) end end
        end
    end
    return function(a,b,...) Fill(a);Fill(b);return Row(a,b,...) end
end

-- Text style (copied from Ellesmere's Nameplates text coloring rows; agent D's design).
-- settings.texts[key]={color=, rgb=, size=, outline=, x=, y=}. Default color keeps the element's
-- own (state) colors; Custom uses the swatch; Class uses your class color. Default outline keeps
-- the element's own. Offsets move the text from where the element put it. Unset = today's look.
-- Kit v2 (agent O, 2026-10-07): Outline adds Ellesmere's "Drop Shadow" (outline='shadow': no outline,
-- a black 1 px shadow carried by Ellesmere's shadow font object, EllesmereUI.PrimeFontShadow, which is
-- how Ellesmere renders its own shadows; Ellesmere offers no shadow colour or offset, so neither do we).
-- X / Y offsets moved from the cog into the move popup (the same saved keys x / y).
local TEXT_FLAGS={default=false,outline='OUTLINE',thick='THICKOUTLINE',none='',shadow=''}
local TEXT_COLORS={default=true,custom=true,class=true}
local function TextEntry(settings,key)
    local s=type(settings)=='table' and settings or nil
    local all=s and type(s.texts)=='table' and s.texts or nil
    local t=all and type(all[key])=='table' and all[key] or nil
    return t,s
end
-- Cached (audit C28, Bootstrap kit): paint paths call this per refresh, so the style table is
-- rebuilt only when the entry's values or the size change; otherwise the same table returns.
-- The result is shared and read-only: callers never write into it.
local TEXT_WHITE={1,1,1}
local textStyles=setmetatable({},{__mode='k'}) -- entry table -> {style, and the values it was built from}
local textDefaults={}                          -- size -> style of an unset entry
local NOSIZE={}
local function TN(v,lo,hi,d) return Num(v) and v>=lo and v<=hi and v or d end
function NS.EllesmereTextStyle(settings,key,size)
    local t=TextEntry(settings,key)
    if not t then
        local k=size==nil and NOSIZE or size
        local st=textDefaults[k]
        if not st then st={size=size,outline='default',color='default',rgb=TEXT_WHITE,x=0,y=0};textDefaults[k]=st end
        return st
    end
    local rgb=t.rgb
    local r,g,b
    if type(rgb)=='table' then r,g,b=rgb[1],rgb[2],rgb[3] end
    local c=textStyles[t]
    if c and c.size==size and c.tsize==t.size and c.outline==t.outline and c.color==t.color and c.rgb==rgb and
        c.r==r and c.g==g and c.b==b and c.x==t.x and c.y==t.y then return c.style end
    local style={size=TN(t.size,6,32,size),outline=TEXT_FLAGS[t.outline]~=nil and t.outline or 'default',
        color=TEXT_COLORS[t.color] and t.color or 'default',rgb=Num(r) and Num(g) and Num(b) and rgb or TEXT_WHITE,
        x=TN(t.x,-50,50,0),y=TN(t.y,-50,50,0)}
    if not c then c={};textStyles[t]=c end
    c.style,c.size,c.tsize,c.outline,c.color,c.rgb,c.r,c.g,c.b,c.x,c.y=style,size,t.size,t.outline,t.color,rgb,r,g,b,t.x,t.y
    return style
end
local function ClassRGB()
    local c=NS.PlayerClass()
    local colors=rawget(_G,'RAID_CLASS_COLORS')
    local cc=c and type(colors)=='table' and colors[c]
    if type(cc)=='table' and Num(cc.r) then return cc.r,cc.g,cc.b end
    return 1,1,1
end
-- F2.FDK16-1 (the /fdk all run of 2026-10-16, verify pet-elements and pet-loyalty): a string's anchor can read secret,
-- out of combat too (Ellesmere's pet frame texts on client 70425), and comparing a secret raises. The string's first
-- anchor (only=true: when it is the only one), or nil when there is none or any part reads secret.
local function TextPoint(fs,only)
    if type(fs.GetNumPoints)~='function' or type(fs.GetPoint)~='function' then return nil end
    local n=fs:GetNumPoints()
    if not Num(n) or n<1 or (only and n~=1) then return nil end
    local p,rel,rp,x,y=fs:GetPoint(1)
    if not (Str(p) and Public(rel) and Str(rp) and Num(x) and Num(y)) then return nil end
    return p,rel,rp,x,y
end
function NS.ApplyEllesmereTextStyle(fs,st)
    if type(fs)~='table' or type(st)~='table' or type(fs.GetFont)~='function' then return end
    if type(rawget(fs,'fhkTextBase'))~='table' then
        local path,_,flags=fs:GetFont()
        local p,rel,rp,x,y=TextPoint(fs)
        local obj=fs.GetFontObject and fs:GetFontObject()
        fs.fhkTextBase={path=Str(path) and path or 'Fonts\\FRIZQT__.TTF',flags=Public(flags) and flags or '',point=p and {p,rel,rp,x,y},
            object=type(obj)=='table' and obj or nil}
    end
    local base=rawget(fs,'fhkTextBase')
    local flags=TEXT_FLAGS[st.outline]
    -- Drop Shadow: prime the string with Ellesmere's shadow font object before SetFont (a runtime
    -- SetShadowColor alone does not render). Leaving it puts the element's own font object back.
    local shadow=st.outline=='shadow'
    if shadow~=(fs.fhkShadowPrimed==true) then
        local E=_G.EllesmereUI
        if shadow then
            if E and type(E.PrimeFontShadow)=='function' then pcall(E.PrimeFontShadow,fs,true)
            elseif fs.SetShadowColor then fs:SetShadowColor(0,0,0,1);if fs.SetShadowOffset then fs:SetShadowOffset(1,-1) end end
            fs.fhkShadowPrimed=true
        else
            if base.object and fs.SetFontObject then pcall(fs.SetFontObject,fs,base.object)
            elseif E and type(E.PrimeFontShadow)=='function' then pcall(E.PrimeFontShadow,fs,false)
            elseif fs.SetShadowColor then fs:SetShadowColor(0,0,0,0) end
            fs.fhkShadowPrimed=nil
        end
    end
    -- SetFont and the anchor only when they differ from what the string has now (audit C28): a
    -- repaint with an unchanged style costs reads, not a re-layout.
    local want=flags==false and base.flags or flags
    -- A font or anchor that reads secret is unknown: set it again rather than compare it (F2.FDK16-1).
    local cp,cs,cf=fs:GetFont()
    if not (Str(cp) and Num(cs) and Public(cf)) or cp~=base.path or cs~=st.size or cf~=want then fs:SetFont(base.path,st.size,want) end
    if base.point and fs.ClearAllPoints then
        local b=base.point
        local wx,wy=b[4]+st.x,b[5]+st.y
        local p,rel,rp,x,y=TextPoint(fs,true)
        if p~=b[1] or rel~=b[2] or rp~=b[3] or x~=wx or y~=wy then
            fs:ClearAllPoints();fs:SetPoint(b[1],b[2],b[3],wx,wy)
        end
    end
    -- A chosen color wins over the element's own paints (our own font string, its widget method).
    if st.color=='default' then fs.fhkTextColor=nil
    else
        -- One reused color table per string (audit C28: no table per paint).
        local c=rawget(fs,'fhkTextColorBuf')
        if type(c)~='table' then c={};fs.fhkTextColorBuf=c end
        if st.color=='class' then c[1],c[2],c[3]=ClassRGB() else c[1],c[2],c[3]=st.rgb[1],st.rgb[2],st.rgb[3] end
        fs.fhkTextColor=c
        if not fs.fhkTextHooked and hooksecurefunc then
            fs.fhkTextHooked=true
            hooksecurefunc(fs,'SetTextColor',function(self)
                local c=self.fhkTextColor
                if c and not self.fhkTextPainting then self.fhkTextPainting=true;self:SetTextColor(c[1],c[2],c[3],1);self.fhkTextPainting=nil end
            end)
        end
        fs.fhkTextPainting=true;fs:SetTextColor(fs.fhkTextColor[1],fs.fhkTextColor[2],fs.fhkTextColor[3],1);fs.fhkTextPainting=nil
    end
end
-- One row half: color mode dropdown, its Custom swatch, a cog with size and outline, and the move
-- icon with the X / Y offsets.
function NS.EllesmereTextStyleRow(name,settings,key,size,sync,opts)
    opts=opts or {}
    local function Entry(create)
        local t,s=TextEntry(settings(),key)
        if not t and create and s then s.texts=type(s.texts)=='table' and s.texts or {};t={};s.texts[key]=t end
        return t
    end
    local function Get(k) return NS.EllesmereTextStyle(settings(),key,size)[k] end
    local function Put(k,v) local t=Entry(true);if t then t[k]=v;if sync then sync() end end end
    local function Slider(label,k,lo,hi,tip)
        return {type='slider',label=label,min=lo,max=hi,step=1,tooltip=tip,get=function() return Get(k) end,
            set=function(v) if Num(v) and v>=lo and v<=hi then Put(k,v) end end}
    end
    return {type='dropdown',text=name..' Text Color',values={default='Default',custom='Custom',class='Class Color'},order={'default','custom','class'},
        tooltip='How the '..name:lower()..' text is colored. Default keeps the element\'s own colors (they show its state); Custom uses the swatch; Class Color uses your class color. Size and outline are in the cog, position in the move icon.',
        disabled=opts.disabled,disabledTooltip=opts.why,
        getValue=function() return Get('color') end,setValue=function(v) if TEXT_COLORS[v] then Put('color',v) end end,
        swatches={{tooltip=name..' Text Custom Color',hasAlpha=false,
            getValue=function() local c=Get('rgb');return c[1],c[2],c[3],1 end,
            setValue=function(r,g,b) if Num(r) and Num(g) and Num(b) then Put('rgb',{r,g,b}) end end}},
        cog={title=name..' Text',disabled=opts.disabled,disabledTooltip=opts.why,rows={
            Slider('Text Size','size',6,32,'Size of the text.'),
            {type='dropdown',label='Outline',values={default='Default',outline='Outline',thick='Thick Outline',shadow='Drop Shadow',none='None'},order={'default','outline','thick','shadow','none'},
                tooltip='The outline drawn around the text. Drop Shadow is Ellesmere\'s soft black shadow with no outline. Default keeps the element\'s own.',get=function() return Get('outline') end,
                set=function(v) if TEXT_FLAGS[v]~=nil then Put('outline',v) end end}}},
        -- Position lives in the move popup, Ellesmere's way (player screenshot: Cast Timer = swatch + move).
        move={title=name..' Text Position',disabled=opts.disabled,disabledTooltip=opts.why,rows={
            Slider('X Offset','x',-50,50,'Moves the text left or right, in pixels.'),
            Slider('Y Offset','y',-50,50,'Moves the text up or down, in pixels.')}}}
end
-- The whole text style as a page row (Ellesmere pairs it with a blank or a second text).
function NS.EllesmereTextStyleRows(Row,name,settings,key,size,sync,opts)
    Row(NS.EllesmereTextStyleRow(name,settings,key,size,sync,opts),opts and opts.right or Blank())
end

-- Look: bar texture from Ellesmere's own texture list (EllesmereUI.BuildBarTextureTables, plus
-- SharedMedia through EllesmereUI.AppendSharedMediaTextures), background color and opacity, and
-- the element's overall opacity. settings() returns the element's table (keys texture, bgColor
-- {r,g,b}, bgAlpha 0-1, alpha 0-1). defaults gives today's look.
function NS.EllesmereLook(settings,defaults)
    local s=type(settings)=='table' and settings or {}
    defaults=defaults or {}
    local E=_G.EllesmereUI
    local key=Str(s.texture) and s.texture or defaults.texture or 'none'
    local path
    if key~='none' and E and type(E.BuildBarTextureTables)=='function' then
        local ok,tex=pcall(E.BuildBarTextureTables,true)
        if ok and type(tex)=='table' then path=tex[key] end
        if not path and type(E.AppendSharedMediaTextures)=='function' then
            local t,n,o={}, {}, {}
            pcall(E.AppendSharedMediaTextures,n,o,nil,t);path=t[key]
        end
    end
    local bg=type(s.bgColor)=='table' and Num(s.bgColor.r) and s.bgColor or defaults.bgColor or {r=0,g=0,b=0}
    local function Unit(v,d) return Num(v) and v>=0 and v<=1 and v or d end
    return {texture=key,path=path,bg={bg.r,bg.g,bg.b,Unit(s.bgAlpha,defaults.bgAlpha or .5)},alpha=Unit(s.alpha,defaults.alpha or 1)}
end
function NS.EllesmereLookRows(Row,name,settings,sync,opts)
    opts=opts or {}
    local defaults=opts.defaults or {}
    local function S() local s=settings();return type(s)=='table' and s or {} end
    local function Set(k,v) local s=settings();if type(s)=='table' then s[k]=v;if sync then sync() end end end
    local E=_G.EllesmereUI
    local values,order={none='None'},{'none'}
    if E and type(E.BuildBarTextureTables)=='function' then
        local ok,tex,names,o=pcall(E.BuildBarTextureTables,true)
        if ok and type(names)=='table' and type(o)=='table' then
            values,order=names,o
            if type(E.AppendSharedMediaTextures)=='function' then pcall(E.AppendSharedMediaTextures,values,order,nil,tex) end
        end
    end
    local texture={type='dropdown',text=name..' Texture',values=values,order=order,disabled=opts.disabled,disabledTooltip=opts.why,
        tooltip='The fill texture, from Ellesmere\'s texture list. None is a flat fill.',
        getValue=function() return NS.EllesmereLook(S(),defaults).texture end,setValue=function(v) Set('texture',v) end,
        swatches={{tooltip=name..' Background Color',hasAlpha=false,
            getValue=function() local b=NS.EllesmereLook(S(),defaults).bg;return b[1],b[2],b[3],1 end,
            setValue=function(r,g,b) if Num(r) and Num(g) and Num(b) then Set('bgColor',{r=r,g=g,b=b}) end end}},
        cog={title=name..' Background',disabled=opts.disabled,disabledTooltip=opts.why,rows={
            {type='slider',label='Background Opacity %',min=0,max=100,step=5,tooltip='How opaque the background behind the fill is.',
                get=function() return math.floor(NS.EllesmereLook(S(),defaults).bg[4]*100+.5) end,set=function(v) if Num(v) then Set('bgAlpha',v/100) end end}}}}
    local alpha={type='slider',text=name..' Opacity %',min=10,max=100,step=5,disabled=opts.disabled,disabledTooltip=opts.why,
        tooltip='How opaque the whole element is. 100 is fully solid.',
        getValue=function() return math.floor(NS.EllesmereLook(S(),defaults).alpha*100+.5) end,setValue=function(v) if Num(v) then Set('alpha',v/100) end end}
    Row(texture,alpha)
end

-- Corner Radius (EllesmereUI 9.3.9+, EllesmereUI_RoundedCorners.lua; agent N, 2026-10-07): an inline
-- cog on Border Size, as Ellesmere's own bars. Saved key cornerRadius (0..ROUNDED_MAX_RADIUS, 0
-- default) on the element's table, so it travels with that table's profile. Completely absent when
-- the core has no EllesmereUI.RoundCorners (9.3.8), and free at radius 0: RoundCorners is called
-- only above 0, or once to undo a radius set before.
function NS.EllesmereCornerRadiusAvailable()
    local E=KitEUI()
    return E~=nil and type(E.RoundCorners)=='function' and type(E.RoundedStyleOK)=='function'
end
local function CornerMax() local E=KitEUI();local m=E and E.ROUNDED_MAX_RADIUS;return type(m)=='number' and m>0 and m or 16 end
-- The cog spec for a Border Size row half, or nil without the core API. get() / set(v) read and
-- write the radius; style() returns the border style key; opts.disabled / opts.why grey it with
-- the element.
function NS.EllesmereCornerRadiusCog(get,set,style,opts)
    if not NS.EllesmereCornerRadiusAvailable() then return nil end
    opts=opts or {}
    local function BadStyle()
        local E=KitEUI();local ok,v=pcall(E.RoundedStyleOK,style and style() or 'solid')
        return not (ok and v)
    end
    return {title='Corner Radius',tip='Corner Radius',
        disabled=function() return (opts.disabled and opts.disabled()) or BadStyle() end,
        disabledTooltip=function()
            if opts.disabled and opts.disabled() then local w=opts.why;if type(w)=='function' then w=w() end;return w end
            return 'This option requires the Solid, Glow or Shadow border style.'
        end,
        rows={{type='slider',label='Corner Radius',min=0,max=CornerMax(),step=1,tooltip='Rounds the bar\'s corners, in pixels. 0 keeps them square.',
            get=function() local v=get();return type(v)=='number' and v==v and v or 0 end,
            set=function(v) if type(v)=='number' and v==v and v>=0 and v<=CornerMax() then set(v) end end}}}
end
-- owner: an ancestor of every body texture; parts: roots / textures / border / clip as Ellesmere's
-- RoundCorners takes them.
function NS.ApplyEllesmereCornerRadius(owner,radius,style,parts)
    if type(owner)~='table' or not NS.EllesmereCornerRadiusAvailable() then return false end
    local E=KitEUI()
    radius=type(radius)=='number' and radius==radius and math.max(0,math.min(CornerMax(),math.floor(radius+.5))) or 0
    if radius>0 then
        parts=type(parts)=='table' and parts or {}
        local ok=pcall(E.RoundCorners,owner,radius,{style=StyleKey(style),roots=parts.roots,textures=parts.textures,border=parts.border,clip=parts.clip,rect=parts.rect})
        owner.fhkCornerRadius=ok and radius or nil
        return ok
    elseif rawget(owner,'fhkCornerRadius') then
        pcall(E.RoundCorners,owner,0);owner.fhkCornerRadius=nil
    end
    return false
end
-- Bar style kit (Kit v2, agent O, 2026-10-07): the Cast Bar DISPLAY set for every bar we draw
-- (swing timers, range bar, pet target / XP, energy tick, behind). Keys on the element's table:
--   barBorderStyle ('solid' when unset), barBorderSize (0-4 px), barBorderColor {r,g,b,a}
--   texture ('none' = flat; Ellesmere's list, shared with NS.EllesmereLook)
--   fillCustom (true: fillColor replaces the element's own state colours), fillColor {r,g,b},
--   fillAlpha (0-1, multiplies whatever fill the element paints)
--   bgColor {r=,g=,b=} and bgAlpha (shared with NS.EllesmereLook), smooth (boolean)
-- defaults = today's look of that bar: {borderSize=, borderStyle=, borderColor=, texture=, bgColor=,
-- bgAlpha=, fillAlpha=, smooth=}; pass the same table to the rows and to the style. Unset keys
-- change nothing on the bar: texture and background are painted only once chosen (or when the
-- element hands its own background texture over), so every bar keeps today's look by default.
local function BarTextures()
    local E=KitEUI()
    local values,order,paths={none='None'},{'none'},{}
    if E and type(E.BuildBarTextureTables)=='function' then
        local ok,tex,names,o=pcall(E.BuildBarTextureTables,true)
        if ok and type(names)=='table' and type(o)=='table' and #o>0 then
            values,order,paths=names,o,type(tex)=='table' and tex or {}
            if type(E.AppendSharedMediaTextures)=='function' then pcall(E.AppendSharedMediaTextures,values,order,nil,paths) end
        end
    end
    return values,order,paths
end
NS.EllesmereBarTextures=BarTextures
function NS.EllesmereBarStyle(s,defaults)
    s=type(s)=='table' and s or {}
    defaults=type(defaults)=='table' and defaults or {}
    local look=NS.EllesmereLook(s,{texture=defaults.texture,bgColor=defaults.bgColor,bgAlpha=defaults.bgAlpha})
    local key=StyleKey(s.barBorderStyle or defaults.borderStyle)
    local colour,chosen=NS.EllesmereBorderColour(s.barBorderColor or defaults.borderColor,key)
    local fill=KitColour(s.fillColor)
    return {texture=look.texture,path=look.path,textureSet=type(s.texture)=='string' or defaults.texture~=nil,
        bg=look.bg,bgSet=s.bgColor~=nil or s.bgAlpha~=nil,
        border=StyleNumber(s.barBorderSize,0,4,StyleNumber(defaults.borderSize,0,4,0)),borderStyle=key,borderColor=colour,borderColorSet=chosen,
        fill=s.fillCustom==true and (fill or {r=1,g=1,b=1,a=1}) or nil,fillAlpha=StyleNumber(s.fillAlpha,0,1,StyleNumber(defaults.fillAlpha,0,1,1)),
        smooth=(s.smooth==nil and defaults.smooth==true) or s.smooth==true,
        radius=StyleNumber(s.cornerRadius,0,64,0)}
end
-- The fill an element paints, through the style: the custom colour when chosen, its alpha scaled.
function NS.EllesmereBarFillColor(style,r,g,b,a)
    a=type(a)=='number' and a or 1
    if type(style)~='table' then return r,g,b,a end
    if style.fill then r,g,b=style.fill.r,style.fill.g,style.fill.b end
    return r,g,b,a*(style.fillAlpha or 1)
end
-- Smooth Bar Animation: the client's own StatusBar interpolation (SetValue(value, interpolation),
-- Blizzard SimpleStatusBarAPIDocumentation), as Ellesmere's Smooth Bars. Owners set values with this.
function NS.SetEllesmereBarValue(bar,v)
    if type(bar)~='table' or type(bar.SetValue)~='function' then return end
    if bar.fhkSmooth then
        local ok=pcall(bar.SetValue,bar,v,bar.fhkSmooth)
        if ok then return end
    end
    bar:SetValue(v)
end
local function FillHook(sb)
    if sb.fhkFillHooked or not hooksecurefunc or type(sb.SetStatusBarColor)~='function' then return end
    sb.fhkFillHooked=true
    hooksecurefunc(sb,'SetStatusBarColor',function(self,r,g,b,a)
        local st=self.fhkBarStyle
        if self.fhkFillPainting or not st or (not st.fill and (st.fillAlpha or 1)==1) then return end
        self.fhkFillPainting=true
        pcall(self.SetStatusBarColor,self,NS.EllesmereBarFillColor(st,r,g,b,a))
        self.fhkFillPainting=nil
    end)
end
-- frame: the bar's frame. parts (optional): bar = the StatusBar (default frame), border = the
-- element's own EUI.MakeBorder border, bg = the element's own background texture. Without them
-- the kit makes its own border and background on frame, only once a value asks for one.
function NS.ApplyEllesmereBarStyle(frame,style,parts)
    if type(frame)~='table' or type(style)~='table' then return end
    parts=type(parts)=='table' and parts or {}
    local E=KitEUI()
    local sb=parts.bar or frame
    -- Texture: only once chosen (unset keeps the element's own).
    if type(sb.SetStatusBarTexture)=='function' and (style.textureSet or sb.fhkBarTexture) and sb.fhkBarTexture~=style.texture then
        sb.fhkBarTexture=style.texture
        pcall(sb.SetStatusBarTexture,sb,style.path or 'Interface\\Buttons\\WHITE8X8')
    end
    -- Background: the element's own texture, or ours behind the fill.
    local bg=parts.bg
    if not bg and style.bgSet and frame.CreateTexture then
        bg=rawget(frame,'_fhkBarBg')
        if not bg then bg=frame:CreateTexture(nil,'BACKGROUND',nil,-7);bg:SetAllPoints(frame);frame._fhkBarBg=bg end
    elseif not bg then bg=rawget(frame,'_fhkBarBg');if bg and bg.Hide then bg:Hide() end;bg=nil end
    if bg and type(bg.SetColorTexture)=='function' then
        local c=style.bg;bg:SetColorTexture(c[1],c[2],c[3],c[4]);if bg.Show then bg:Show() end
    end
    -- Border: Ellesmere's own styling (public ApplyBorderStyle) on the element's or our border.
    local border=parts.border or rawget(frame,'_fhkBarBorder')
    if not border and style.border>0 and E and type(E.MakeBorder)=='function' and frame.CreateTexture then
        local ok,b=pcall(E.MakeBorder,frame,0,0,0,1)
        if ok and type(b)=='table' then border=b;frame._fhkBarBorder=b end
    end
    local c=style.borderColor
    local sig=style.border..'|'..style.borderStyle..'|'..('%.3f,%.3f,%.3f,%.3f'):format(c.r,c.g,c.b,c.a)
    local f=NS.EUIField(border,'_frame')
    if f and frame.fhkBarBorderSig~=sig then
        frame.fhkBarBorderSig=sig
        if not (E and type(E.ApplyBorderStyle)=='function' and pcall(E.ApplyBorderStyle,f,style.border,c.r,c.g,c.b,c.a,style.borderStyle)) then
            if style.border<=0 then f:Hide()
            else
                f:Show()
                local PP=E and E.PP
                if PP and type(PP.SetBorderSize)=='function' then pcall(PP.SetBorderSize,f,style.border) end
                if type(border.SetColor)=='function' then pcall(border.SetColor,border,c.r,c.g,c.b,c.a) end
            end
        end
    end
    -- Fill colour and opacity follow every paint the element makes (post-hook on our own bar).
    sb.fhkBarStyle=style
    if style.fill or style.fillAlpha~=1 then
        FillHook(sb)
        if style.fill and type(sb.SetStatusBarColor)=='function' then
            local okc,r,g,b,a=pcall(sb.GetStatusBarColor,sb)
            if not (okc and type(r)=='number' and Public(r)) then r,g,b,a=1,1,1,1 end
            sb:SetStatusBarColor(r,g,b,a)
        end
    end
    -- Smooth Bar Animation.
    local interp=_G.Enum and _G.Enum.StatusBarInterpolation and _G.Enum.StatusBarInterpolation.ExponentialEaseOut
    sb.fhkSmooth=style.smooth and interp or nil
    -- Corner Radius (9.3.9+): nothing at 0 unless a radius was set before.
    if (style.radius or 0)>0 or rawget(frame,'fhkCornerRadius') then
        local fillTex=type(sb.GetStatusBarTexture)=="function" and sb:GetStatusBarTexture() or nil
        NS.ApplyEllesmereCornerRadius(frame,style.radius,style.borderStyle,{textures={bg,fillTex},border=f})
    end
end
-- Page rows, Ellesmere's Cast Bar DISPLAY: Border Style | Border Size (Border Color swatch),
-- Fill Opacity (Fill Color swatch, Custom Fill Color in the cog) | Background (swatch + opacity),
-- Bar Texture | Smooth Animation. opts: defaults (today's look), disabled / why, fill=false
-- (a bar whose fill means nothing to recolor), smooth=false (a bar that does not animate values).
function NS.EllesmereBarStyleRows(Row,name,settings,sync,opts)
    opts=opts or {}
    local defaults=opts.defaults or {}
    local function S() local s=settings();return type(s)=='table' and s or nil end
    local function St() return NS.EllesmereBarStyle(S(),defaults) end
    local function Put(k,v) local s=S();if not s then return end;s[k]=v;if sync then sync() end end
    local dis,why=opts.disabled,opts.why
    local blank=_G.EllesmereUI and _G.EllesmereUI.BlankRowCfg and _G.EllesmereUI.BlankRowCfg() or {type='label',text=''}
    local function Num01(v) return type(v)=='number' and v==v end
    local styles,styleOrder=NS.EllesmereBorderStyles()
    local styleRow={type='dropdown',text=name..' Border Style',values=styles,order=styleOrder,disabled=dis,disabledTooltip=why,
        tooltip='The border texture, from Ellesmere\'s border styles. Solid is the pixel border; a textured style takes its own color until you pick one.',
        getValue=function() local k=St().borderStyle;return styles[k]~=nil and k or 'solid' end,
        setValue=function(k) if styles[k]~=nil then Put('barBorderStyle',k) end end}
    local sizeRow={type='slider',text=name..' Border Size',min=0,max=4,step=1,disabled=dis,disabledTooltip=why,
        tooltip='Border thickness in pixels. 0 hides the border.',
        getValue=function() return St().border end,
        setValue=function(v) if Num01(v) and v>=0 and v<=4 then Put('barBorderSize',v) end end,
        swatches={{tooltip=name..' Border Color',hasAlpha=true,
            getValue=function() local c=St().borderColor;return c.r,c.g,c.b,c.a end,
            setValue=function(r,g,b,a) if Num01(r) and Num01(g) and Num01(b) then Put('barBorderColor',{r,g,b,Num01(a) and a or 1}) end end}}}
    sizeRow.cog=NS.EllesmereCornerRadiusCog(function() local s=S();return s and s.cornerRadius end,function(v) Put('cornerRadius',v) end,
        function() return St().borderStyle end,{disabled=dis,why=why})
    Row(styleRow,sizeRow)
    local fillRow
    if opts.fill~=false then
        fillRow={type='slider',text=name..' Fill Opacity %',min=0,max=100,step=5,disabled=dis,disabledTooltip=why,
            tooltip='How opaque the fill is. The swatch picks one fill color in place of the bar\'s own state colors (Custom Fill Color in the cog).',
            getValue=function() return math.floor(St().fillAlpha*100+.5) end,
            setValue=function(v) if Num01(v) and v>=0 and v<=100 then Put('fillAlpha',v/100) end end,
            swatches={{tooltip=name..' Fill Color',hasAlpha=false,
                getValue=function() local s=S();local c=KitColour(s and s.fillColor,{r=1,g=1,b=1});return c.r,c.g,c.b,1 end,
                setValue=function(r,g,b)
                    if not (Num01(r) and Num01(g) and Num01(b)) then return end
                    local s=S();if not s then return end
                    s.fillColor={r,g,b};s.fillCustom=true;if sync then sync() end
                end}},
            cog={title=name..' Fill',disabled=dis,disabledTooltip=why,rows={
                {type='toggle',label='Custom Fill Color',tooltip='On: the swatch color replaces the bar\'s own state colors. Off: the bar keeps its own colors.',
                    get=function() local s=S();return s and s.fillCustom==true or false end,
                    set=function(v) Put('fillCustom',v and true or nil) end}}}}
    end
    local bgRow={type='slider',text=name..' Background Opacity %',min=0,max=100,step=5,disabled=dis,disabledTooltip=why,
        tooltip='How opaque the background behind the fill is; the swatch is its color.',
        getValue=function() return math.floor(St().bg[4]*100+.5) end,
        setValue=function(v) if Num01(v) and v>=0 and v<=100 then Put('bgAlpha',v/100) end end,
        swatches={{tooltip=name..' Background Color',hasAlpha=false,
            getValue=function() local b=St().bg;return b[1],b[2],b[3],1 end,
            setValue=function(r,g,b) if Num01(r) and Num01(g) and Num01(b) then Put('bgColor',{r=r,g=g,b=b}) end end}}}
    Row(fillRow or blank,bgRow)
    local values,order=BarTextures()
    local texRow={type='dropdown',text=name..' Bar Texture',values=values,order=order,disabled=dis,disabledTooltip=why,
        tooltip='The fill texture, from Ellesmere\'s texture list. None is a flat fill.',
        getValue=function() local k=St().texture;return values[k]~=nil and k or 'none' end,
        setValue=function(k) if values[k]~=nil then Put('texture',k) end end}
    local smoothRow
    if opts.smooth~=false then
        smoothRow={type='toggle',text=name..' Smooth Animation',disabled=dis,disabledTooltip=why,
            tooltip='The fill glides to each new value instead of jumping, as Ellesmere\'s Smooth Bar Animation.',
            getValue=function() return St().smooth end,setValue=function(v) Put('smooth',v and true or false) end}
    end
    Row(texRow,smoothRow or blank)
end

-- Visibility: Ellesmere's own visibility checklist row (EllesmereUI.BuildVisibilityRow, the same
-- row its action bars use) on a store the element owns; the runtime reads it with
-- NS.EllesmereVisibility(store) -> true (show), false (hide) or 'mouseover', through Ellesmere's
-- public EllesmereUI.EvalVisibility. Older cores fall back to a plain dropdown on store.visibility.
local VIS_VALUES={always='Always',in_combat='In Combat',out_of_combat='Out of Combat',mouseover='Mouseover',never='Never'}
local VIS_ORDER={'always','in_combat','out_of_combat','mouseover','never'}
function NS.EllesmereVisibilityRow(name,getStore,sync,opts)
    opts=opts or {}
    local tip=opts.tooltip or ('When the '..name:lower()..' shows.')
    local function Store() local s=getStore();return type(s)=='table' and s or nil end
    return {type='dropdown',text=name..' Visibility',values=VIS_VALUES,order=VIS_ORDER,tooltip=tip,
        disabled=opts.disabled,disabledTooltip=opts.why,
        getValue=function() local s=Store();return s and VIS_VALUES[s.visibility] and s.visibility or (opts.default or 'always') end,
        setValue=function(v) local s=Store();if s and VIS_VALUES[v] then s.visibility=v;if sync then sync() end end end,
        -- RenderSection swaps this row for Ellesmere's checklist row when the core has it.
        euiVisibility={label=name..' Visibility',tooltip=tip,getStore=Store,legacyKey='visibility',
            caps=opts.caps,disabledFn=opts.disabled,disabledTooltip=opts.why,
            onChanged=function() if sync then sync() end end,onOptionChanged=function() if sync then sync() end end}}
end
function NS.EllesmereVisibility(store)
    if type(store)~='table' then return true end
    local E=_G.EllesmereUI
    if E and type(E.EvalVisibility)=='function' then
        local ok,v=pcall(E.EvalVisibility,store)
        if ok and (v==true or v==false or v=='mouseover') then return v end
    end
    local mode=store.visibility or 'always'
    if mode=='never' then return false end
    if mode=='mouseover' then return 'mouseover' end
    local ok,combat=pcall(InCombatLockdown)
    combat=ok and combat==true
    if mode=='in_combat' then return combat end
    if mode=='out_of_combat' then return not combat end
    return true
end

-- Glows (player, 2026-10-06: reuse Ellesmere's glow controls). Our settings keep Ellesmere's
-- prefix keys (<prefix>Type, <prefix>R/G/B, <prefix>ColorMode, <prefix>Lines, ...) so its
-- shared glow options (EllesmereUI.GlowOptions, the Custom Proc Glow block) edit them, and its
-- glow engine (EllesmereUI.Glows) draws them. <prefix>Match (default on) follows the action
-- bars' proc glow as our proc glows do today; picking a style switches it to Custom.
local MATCH=-1
local function GlowEngine() local E=_G.EllesmereUI;return E and type(E.Glows)=='table' and E.Glows or nil end
-- The action bars' proc glow settings: a tolerated internal read (cold path, our sync only),
-- listed in ELLESMERE_PUBLIC_API_WISHLIST as GetModuleSettings.
local function ActionBarsProfile()
    local ns=NS.EUIModule('EllesmereUIActionBars')
    local p=ns and type(ns.EAB)=='table' and type(ns.EAB.db)=='table' and ns.EAB.db.profile
    return type(p)=='table' and p or nil
end
local glowScratch={}
-- RP-B8-02: no table per paint: one default colour and one match table per prefix, reused.
local DEFAULT_GLOW={r=1,g=.776,b=.376}
local matchTables={}
function NS.EllesmereGlowSpec(settings,prefix,defaultColor)
    local G=GlowEngine()
    if not (G and type(G.SpecFromPrefix)=='function') or type(settings)~='table' then return nil end
    local c=defaultColor or DEFAULT_GLOW
    if settings[prefix..'Match']~=false then
        local p=ActionBarsProfile()
        if not p or p.procGlowEnabled==false or p.procGlowType==0 then return nil end
        local t=matchTables[prefix]
        if not t then
            t={keys={prefix..'Type',prefix..'ColorMode',prefix..'ClassColor',prefix..'Lines',prefix..'Thickness',prefix..'Speed',prefix..'R',prefix..'G',prefix..'B'}}
            matchTables[prefix]=t
        end
        local k=t.keys
        t[k[1]],t[k[2]],t[k[3]]=p.procGlowType or 1,p.procGlowColorMode,p.procGlowUseClassColor
        t[k[4]],t[k[5]],t[k[6]]=p.procGlowLines,p.procGlowThickness,p.procGlowSpeed
        local pc=type(p.procGlowColor)=='table' and p.procGlowColor or c
        t[k[7]],t[k[8]],t[k[9]]=pc.r,pc.g,pc.b
        return G.SpecFromPrefix(glowScratch,t,prefix,c.r,c.g,c.b)
    end
    return G.SpecFromPrefix(glowScratch,settings,prefix,c.r,c.g,c.b)
end
-- Ellesmere's glow engine sets the alpha of the frame it draws on (StartGlow: 1, StopGlow: 0), so
-- it never gets the element itself (ELLESMERE_UI_SYSTEMS D2): every glow goes on one dedicated
-- child host (frame._fhkGlowHost) covering the element, above it, mouse-transparent. host is
-- 'icon' (default) or 'bar', so bars resolve the styles Ellesmere offers for bars.
local function GlowHost(frame)
    local host=rawget(frame,'_fhkGlowHost')
    if not host then
        host=CreateFrame('Frame',nil,frame)
        host:SetAllPoints(frame)
        if host.SetFrameLevel and frame.GetFrameLevel then host:SetFrameLevel((frame:GetFrameLevel() or 0)+5) end
        if host.EnableMouse then host:EnableMouse(false) end
        frame._fhkGlowHost=host
    end
    return host
end
NS.EllesmereGlowHost=GlowHost
-- defaultColor ({r,g,b}, optional): the color while the glow's own swatch is unset (a Colours token).
function NS.ApplyEllesmereGlow(frame,settings,prefix,w,h,on,hostKind,defaultColor)
    local G=GlowEngine()
    if not (G and frame) then return false end
    local spec=on~=false and NS.EllesmereGlowSpec(settings,prefix,defaultColor) or nil
    if spec and type(G.StartSpecGlow)=='function' then
        local host=GlowHost(frame)
        local ok=pcall(G.StartSpecGlow,host,spec,w,h,hostKind=='bar' and 'bar' or 'icon')
        host.fhkGlowOn=ok or nil
        return ok
    end
    -- Our own flag (audit C11): no read of Ellesmere's private _euiGlowActive.
    local host=rawget(frame,'_fhkGlowHost')
    if host and host.fhkGlowOn and type(G.StopGlow)=='function' then pcall(G.StopGlow,host) end
    if host then host.fhkGlowOn=nil end
    return false
end
-- Label room (agent S, 2026-10-07; player screenshots: "Range Pu...", "Pet Missi...", "Cleanse..."):
-- Ellesmere cuts a row label 12 px left of its leftmost row tool (QueueLabelClamp). A half row
-- leaves about 391 px for the label, the control and the tools; Expressway 14 glyph widths.
local GLYPH_W={[' ']=3,i=3,l=3,I=3,j=3,["'"]=3,['.']=3,[',']=3,[':']=3,['!']=3,['|']=3,f=4.5,t=4.5,r=4.5,['(']=4,[')']=4,['/']=4,['%']=9,m=9,w=9,M=9,W=9}
NS.EllesmereRowRoom=391
function NS.EllesmereLabelWidth(text)
    local n=0
    if type(text)~='string' then return 0 end
    for ch in text:gmatch('.') do n=n+(GLYPH_W[ch] or (ch:find('%u') and 7 or 6.2)) end
    return n
end
-- The page row: Ellesmere's glow style dropdown plus 'Match Action Bars', with its color
-- swatches and Pixel Glow cog attached inline (EllesmereUI.GlowOptions.AttachInline). Returns
-- nil when the core has no GlowOptions, so the caller simply leaves the row out.
function NS.EllesmereGlowRow(name,settings,sync,opts)
    opts=opts or {}
    local E=_G.EllesmereUI
    local GO=E and E.GlowOptions
    if not (GO and type(GO.PrefixSite)=='function' and type(GO.DropdownSpec)=='function') then return nil end
    local prefix=opts.prefix or 'glow'
    local function T() local s=settings();return type(s)=='table' and s or nil end
    local ok,desc=pcall(GO.PrefixSite,T,prefix,opts.host or 'icon',function() if sync then sync() end end,opts.defaultColor)
    if not ok or type(desc)~='table' then return nil end
    desc.disabled=function()
        if opts.disabled and opts.disabled() then return true end
        local t=T();return t~=nil and t[prefix..'Match']~=false
    end
    local ok2,cfg=pcall(GO.DropdownSpec,desc,name..' Glow',opts.tooltip or ('The glow on the '..name:lower()..'. Match Action Bars follows the Ellesmere action bars proc glow; any other style is your own, with its color and Pixel Glow settings beside it.'))
    if not ok2 or type(cfg)~='table' then return nil end
    local values,order={[MATCH]='Match Action Bars'},{MATCH}
    for k,v in pairs(cfg.values or {}) do values[k]=v end
    for _,v in ipairs(cfg.order or {}) do order[#order+1]=v end
    local get,set=cfg.getValue,cfg.setValue
    cfg.values,cfg.order=values,order
    cfg.disabled,cfg.disabledTooltip=opts.disabled,opts.why
    cfg.getValue=function() local t=T();if t and t[prefix..'Match']~=false then return MATCH end;return get and get() end
    cfg.setValue=function(v)
        local t=T();if not t then return end
        if v==MATCH then t[prefix..'Match']=nil;if sync then sync() end;return end
        t[prefix..'Match']=false
        if set then set(v) end
    end
    cfg.glowSite=desc -- the row tools attach Ellesmere's swatches and cog (RefinementOptions Extras)
    desc.fhkHost=opts.host or 'icon'
    if opts.colorInCog then desc.colorInCog=true end
    NS.EllesmereFitGlowSite(cfg)
    return cfg
end
-- The label keeps its room (agent S, 2026-10-07): beside the 170 px dropdown sit the glow cog
-- (34 px), the live preview (a 36 px icon, or a bar drawn 56 x 12 instead of 110 x 16) and the
-- three color swatches (84 px). When the label would not fit, the swatches go into the glow cog,
-- Ellesmere's own layout for a narrow glow row (colorInCog); a label that still would not fit
-- leaves the preview out. Short labels keep everything inline, as on Ellesmere's Glows page.
-- Run when the row is built and again by the row tools just before they attach (a caller may
-- rename the row after building it). A flag a caller set by hand is kept.
function NS.EllesmereFitGlowSite(cfg)
    local desc=type(cfg)=='table' and cfg.glowSite
    if type(desc)~='table' then return end
    local fit=rawget(desc,'fhkFit')
    if type(fit)~='table' then fit={};desc.fhkFit=fit end
    if desc.colorInCog~=fit.inCog then fit.ownInCog=desc.colorInCog==true end
    if desc.noPreview~=fit.noPreview then fit.ownNoPreview=desc.noPreview==true end
    local bar=(desc.fhkHost or desc.host)=='bar'
    if bar then desc.previewWidth,desc.previewHeight=desc.previewWidth or 56,desc.previewHeight or 12 end
    local need=NS.EllesmereLabelWidth(cfg.text)+4
    local room=NS.EllesmereRowRoom-170-34-((bar and desc.previewWidth or 36)+12)
    desc.colorInCog=(fit.ownInCog or need>room-84) or nil
    desc.noPreview=(fit.ownNoPreview or need>room) or nil
    fit.inCog,fit.noPreview=desc.colorInCog,desc.noPreview
    return desc.colorInCog==true,desc.noPreview==true
end

-- Button feel (player, 2026-10-06): Ellesmere's Pushed Type and Highlight Type on our own
-- clickable buttons. Ellesmere has no public call for them, so the list and media are copied
-- from its options (ActionBars_Options/AnimationsPage_Options.lua) and its media folder; none
-- of its functions are called. 'Match Action Bars' (default) reads the action bar profile's
-- pushedTextureType / highlightTextureType and interaction color once per our sync (the same
-- tolerated read as the glow, wishlist GetModuleSettings).
local FEEL_TYPES={[0]='Match Action Bars',[1]='Light',[2]='Medium',[3]='Strong',[4]='Solid Color',[5]='Border',[6]='None'}
local FEEL_ORDER={0,1,2,3,4,5,6}
local FEEL_MEDIA='Interface\\AddOns\\EllesmereUIActionBars\\Media\\'
local FEEL_TEX={[1]=FEEL_MEDIA..'highlight-2.png',[2]=FEEL_MEDIA..'highlight-3.png',[3]=FEEL_MEDIA..'highlight-4.png',[4]='Interface\\Buttons\\WHITE8X8'}
NS.EllesmereButtonFeelTypes=FEEL_TYPES
function NS.EllesmereButtonFeel(settings)
    local s=type(settings)=='table' and settings or {}
    local p=(s.pushedType==nil or s.pushedType==0 or s.highlightType==nil or s.highlightType==0 or s.feelColor==nil) and ActionBarsProfile() or nil
    local function Type(v,native) if Num(v) and FEEL_TYPES[v] and v~=0 then return v end;return Num(native) and native or 2 end
    local c=type(s.feelColor)=='table' and s.feelColor or (p and type(p.pushedCustomColor)=='table' and p.pushedCustomColor) or {r=.973,g=.839,b=.604,a=1}
    local class=s.feelClassColor
    if class==nil then class=p and p.pushedUseClassColor or false end
    local r,g,b=c.r,c.g,c.b
    if class then r,g,b=ClassRGB() end
    -- r,g,b: what draws (class color when Class Colored is on); cr,cg,cb: the chosen color the row edits.
    return {pushed=Type(s.pushedType,p and p.pushedTextureType),highlight=Type(s.highlightType,p and p.highlightTextureType),
        r=r,g=g,b=b,a=Num(c.a) and c.a or 1,cr=c.r,cg=c.g,cb=c.b,class=class==true,
        border=Num(s.feelBorderSize) and s.feelBorderSize or (p and p.pushedBorderSize) or 4}
end
local function FeelEdges(button,key,on,f)
    local e=button[key]
    if not on then if e then for _,t in ipairs(e) do t:Hide() end end return end
    if not e then
        e={}
        for i=1,4 do local t=button:CreateTexture(nil,'OVERLAY',nil,7);t:SetTexture('Interface\\Buttons\\WHITE8X8');e[i]=t end
        button[key]=e
    end
    local px=f.border
    e[1]:ClearAllPoints();e[1]:SetPoint('TOPLEFT');e[1]:SetPoint('TOPRIGHT');e[1]:SetHeight(px)
    e[2]:ClearAllPoints();e[2]:SetPoint('BOTTOMLEFT');e[2]:SetPoint('BOTTOMRIGHT');e[2]:SetHeight(px)
    e[3]:ClearAllPoints();e[3]:SetPoint('TOPLEFT');e[3]:SetPoint('BOTTOMLEFT');e[3]:SetWidth(px)
    e[4]:ClearAllPoints();e[4]:SetPoint('TOPRIGHT');e[4]:SetPoint('BOTTOMRIGHT');e[4]:SetWidth(px)
    for _,t in ipairs(e) do t:SetVertexColor(f.r,f.g,f.b,f.a);t:Show() end
end
-- Sets our own button's pushed and highlight art. Texture changes on a button are not protected
-- actions, but our buttons may be secure: out of combat only, pending until combat ends.
local feelPending=setmetatable({},{__mode='k'})
local feelDriver
function NS.ApplyEllesmereButtonFeel(button,settings)
    if type(button)~='table' or type(button.SetPushedTexture)~='function' then return false end
    local ok,combat=pcall(InCombatLockdown)
    if ok and combat==true and button.IsProtected and button:IsProtected() then
        feelPending[button]=settings
        if not feelDriver then
            feelDriver=CreateFrame('Frame')
            feelDriver:SetScript('OnEvent',function(self)
                self:UnregisterEvent('PLAYER_REGEN_ENABLED')
                for b,s in pairs(feelPending) do feelPending[b]=nil;NS.ApplyEllesmereButtonFeel(b,s) end
            end)
        end
        feelDriver:RegisterEvent('PLAYER_REGEN_ENABLED')
        return false
    end
    local f=NS.EllesmereButtonFeel(settings)
    local function Art(kind,typeIndex,edgeKey)
        local setter=kind=='pushed' and button.SetPushedTexture or button.SetHighlightTexture
        local getter=kind=='pushed' and button.GetPushedTexture or button.GetHighlightTexture
        if typeIndex==5 or typeIndex==6 then
            setter(button,'')
            if kind=='pushed' then FeelEdges(button,edgeKey,false,f)
            else FeelEdges(button,edgeKey,typeIndex==5 and button:IsMouseOver() or false,f) end
            button[kind..'FeelBorder']=typeIndex==5
            return
        end
        FeelEdges(button,edgeKey,false,f)
        button[kind..'FeelBorder']=false
        setter(button,FEEL_TEX[typeIndex] or FEEL_TEX[2])
        local t=getter and getter(button)
        if t then t:SetAllPoints(button);t:SetVertexColor(f.r,f.g,f.b,f.a);if t.SetBlendMode then t:SetBlendMode(typeIndex==4 and 'BLEND' or 'ADD') end end
    end
    Art('pushed',f.pushed,'fhkPushedEdges')
    Art('highlight',f.highlight,'fhkHighlightEdges')
    -- Border types draw our own edges while pressed or hovered (widget scripts on our button).
    if not button.fhkFeelScripts and button.HookScript then
        button.fhkFeelScripts=true
        local function Edge(key,show) local e=button[key];if e then for _,t in ipairs(e) do t:SetShown(show) end end end
        button:HookScript('OnMouseDown',function(b) if b.pushedFeelBorder then FeelEdges(b,'fhkPushedEdges',true,NS.EllesmereButtonFeel(b.fhkFeelSettings)) end end)
        button:HookScript('OnMouseUp',function(b) Edge('fhkPushedEdges',false) end)
        button:HookScript('OnEnter',function(b) if b.highlightFeelBorder then FeelEdges(b,'fhkHighlightEdges',true,NS.EllesmereButtonFeel(b.fhkFeelSettings)) end end)
        button:HookScript('OnLeave',function(b) Edge('fhkHighlightEdges',false) end)
    end
    button.fhkFeelSettings=settings
    return true
end
-- Page rows: Pushed Type and Highlight Type, then the interaction color and Class Colored, with
-- the Border thickness in the cog. settings() returns the element's table; sync() repaints.
function NS.EllesmereButtonFeelRows(Row,name,settings,sync,opts)
    opts=opts or {}
    local function S() local s=settings();return type(s)=='table' and s or nil end
    local function Set(k,v) local s=S();if s then s[k]=v;if sync then sync() end end end
    local function Pick(text,key,tip)
        return {type='dropdown',text=text,values=FEEL_TYPES,order=FEEL_ORDER,tooltip=tip,disabled=opts.disabled,disabledTooltip=opts.why,
            getValue=function() local s=S();local v=s and s[key];return Num(v) and FEEL_TYPES[v] and v or 0 end,
            setValue=function(v) Set(key,v~=0 and v or nil) end,
            cog={title=text..' Border',disabled=function() return NS.EllesmereButtonFeel(S())[key=='pushedType' and 'pushed' or 'highlight']~=5 end,
                disabledTooltip='Border '..text,rows={{type='slider',label='Border Size',min=1,max=10,step=1,tooltip='Thickness of the border, in pixels.',
                    get=function() return NS.EllesmereButtonFeel(S()).border end,set=function(v) Set('feelBorderSize',v) end}}}}
    end
    Row(Pick('Pushed Type','pushedType','The overlay on '..name:lower()..' while you press one. Match Action Bars uses the Ellesmere action bars choice.'),
        Pick('Highlight Type','highlightType','The overlay on '..name:lower()..' while you hover one. Match Action Bars uses the Ellesmere action bars choice.'))
    Row({type='colorpicker',text=name..' Interactions Color',hasAlpha=true,tooltip='The color of the pushed and highlight overlays. Unset follows the Ellesmere action bars color.',
            -- Locked while the overlays take the class color (saved here, or inherited from the action
            -- bars); the picker shows and edits the chosen color, never the class color (stress test).
            disabled=function() return (opts.disabled and opts.disabled()) or NS.EllesmereButtonFeel(S()).class end,
            disabledTooltip=function() if opts.disabled and opts.disabled() then return opts.why end;return 'Class Colored '..name..' Interactions' end,
            requireState=function() return (opts.disabled and opts.disabled()) and 'enabled' or 'disabled' end,
            getValue=function() local f=NS.EllesmereButtonFeel(S());return f.cr,f.cg,f.cb,f.a end,
            setValue=function(r,g,b,a) if Num(r) and Num(g) and Num(b) then Set('feelColor',{r=r,g=g,b=b,a=Num(a) and a or 1}) end end},
        {type='toggle',text='Class Colored '..name..' Interactions',tooltip='The overlays use your class color.',disabled=opts.disabled,disabledTooltip=opts.why,
            getValue=function() local s=S();if s and s.feelClassColor~=nil then return s.feelClassColor==true end;local p=ActionBarsProfile();return p and p.pushedUseClassColor==true or false end,
            setValue=function(v) Set('feelClassColor',v and true or false) end})
end
-- The load sentinel (F4.RF-CORESVC; LOAD-02, DEF-06): the last line of the core. A feature file may check it once, after
-- its client gate (if not NS.KitReady then return end), instead of fallbacks for an absent core.
NS.KitReady=true
