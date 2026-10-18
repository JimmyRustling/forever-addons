if EUI_CLIENT_BLOCKED then return end
-- Native range / attack controls and movers. Rendering stays in Companion.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local DASH = '\226\128\147' -- en dash: range text format shared with FHK
local ranges,attacks,rangeHome,attackHome
local revision=0
-- enabled / facingWarning start off for everyone (polish brief: everything starts off; F1.2).
local defaults={range={enabled=false,orientation='horizontal',length=260,thickness=3,iconSize=30,blockWidth=48,blockHeight=14,style='textured',
    opacity=.95,text=true,fontSize=11,textOutline='default',textShadow='default',textX=0,textY=0,borderSize=1,
    borderColour={r=0,g=0,b=0},background={r=.12,g=.14,b=.16,a=.9},iconSource='weapon',iconZoom=.08,scale=1,visibility='always',
    colourMode='range',colour={r=.25,g=.84,b=.66},facingWarning=false,castFailureWarning=false,
    bracketCustom=false,distances={},strata='MEDIUM',barBorderStyle='solid',cornerRadius=0},
    plate={mode='glow',glowOpacity=.45,side='right',thickness=6,gap=0,opacity=.7,style='flat',colourMode='range',
        colour={r=.25,g=.84,b=.66},textColourMode='range',textColour={r=.94,g=.95,b=.97},
        textSize=10,textX=0,textY=-5,textOutline='default',textShadow='default'},
    frame={enabled=false,side='right',placement='outside',thickness=5,borderSize=2,borderColour={r=0,g=0,b=0},gap=0,opacity=.9,style='flat',
        visibility='always',colourMode='range',colour={r=.25,g=.84,b=.66},target=true,focus=true,targettarget=false,
        barBorderStyle='solid',bgColor={r=0,g=0,b=0},bgAlpha=0,cornerRadius=0},
    attacks={enabled=false,melee=true,ranged=true,labels=true,orientation='horizontal',gap=20,opacity=1,style='class',
        borderSize=1,borderColour={r=0,g=0,b=0},textSize=8,textOutline='default',textShadow='default',textX=0,textY=0,scale=1,visibility='always',strata='MEDIUM'}}
NS.EllesmereIndicatorDefaults=defaults
local function Copy(t)
    local c={};for k,v in pairs(t) do c[k]=type(v)=='table' and Copy(v) or v end;return c
end
local validated=setmetatable({},{__mode='k'})
-- NS.Settings keeps the first call's defaults only: one shared empty table, not a new one per call (RF-CORE-02).
local NO_DEFAULTS={}
local function PrepareFields(s, template, kind)
    for k,v in pairs(template) do
        local own=s[k]
        local public=not (issecretvalue and issecretvalue(own))
        if type(v)=='table' then
            if not public or type(own)~='table' then own=Copy(v);s[k]=own end
            PrepareFields(own,v)
        elseif not public or type(own)~=type(v) or
            type(v)=='number' and (own~=own or own<=-math.huge or own>=math.huge) then
            s[k]=v
        end
    end
end
local function PrepareIndicators(all)
    local record=validated[all] or {}
    for kind,template in pairs(defaults) do
        local s=all[kind]
        if type(s)~='table' or (issecretvalue and issecretvalue(s)) then s={};all[kind]=s end
        if kind=='frame' and s.placement==nil then
            if (s.side==nil or s.side=='left') and (s.thickness==nil or s.thickness==3) then s.side,s.thickness='right',5 end
            s.placement='outside'
        end
        if kind=='attacks' and s.activeGlowType==nil then s.activeGlowMatch=false;s.activeGlowType=0 end
        if kind=='range' and s.pulseGlowType==nil then s.pulseGlowMatch=false;s.pulseGlowType=0 end
        PrepareFields(s,template,kind)
        record[kind]=s
    end
    validated[all]=record
end
function NS.EllesmereIndicatorSettings(kind)
    if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
    local all
    if NS.Settings then all=NS.Settings('indicators',NO_DEFAULTS,PrepareIndicators)
    else
        all=FHKEllesmereDB.indicators
        if type(all)~='table' then all={};FHKEllesmereDB.indicators=all end
    end
    local record=validated[all]
    if not record or record[kind]~=all[kind] then PrepareIndicators(all) end
    return all[kind]
end
-- Ellesmere's public unlock state (EllesmereUI.IsUnlockModeActive, 9.3.8); older builds only
-- had the internal flag.
function NS.EllesmereUnlockActive()
    if type(EUI.IsUnlockModeActive)=='function' then
        local ok,v=pcall(EUI.IsUnlockModeActive,EUI)
        if ok then return v==true end
    end
    return false
end
local Unlocked=NS.EllesmereUnlockActive
-- Visibility rows (Ellesmere's Always / In Combat): an indicator outside its rule hides.
function NS.EllesmereIndicatorVisibleNow(kind)
    local s=NS.EllesmereIndicatorSettings(kind)
    if s.visibility~='combat' or Unlocked() then return true end
    local v=UnitAffectingCombat and UnitAffectingCombat('player')
    return not (issecretvalue and issecretvalue(v)) and v==true
end
local function Pixel(v) return EUI.PP and EUI.PP.FromPixels and EUI.PP.FromPixels(v) or v end
local function Read(fn,...)
    if type(fn)~='function' then return end
    local ok,v=pcall(fn,...)
    if ok and not (issecretvalue and issecretvalue(v)) then return v end
end
-- Range brackets (player, 2026-10-06: "customisability in what is shown in each bracket"):
-- per bracket, whether the centre indicator shows, what its text says, a custom label, and
-- an optional pulse and sound when the target enters that bracket.
local BRACKETS={{'melee','Melee'},{'deadzone','Dead Zone'},{'shoot','Shooting'},{'far','Too Far'},{'out','Out Of Range'},{'unknown','Unknown'}}
NS.EllesmereRangeBrackets=BRACKETS
-- pulseWhen (G-NEW-31): 'combat' pulses only in combat; any other value is Always (G31R-5). With pulse=false
-- the bracket is Off whatever it says.
local BRACKET_DEFAULT={show=true,content='both',label='',pulse=false,sound='none',pulseWhen='always'}
local PULSE_WHEN,PULSE_ORDER={off='Off',combat='In Combat',always='Always'},{'off','combat','always'}
-- Range bracket colors (agent S, 2026-10-07): one Bootstrap Colours token per bracket, used only by
-- range readouts. Each follows its shared token until the player sets it (Companion).
local BRACKET_TOKEN={melee='rangeMelee',deadzone='rangeDeadZone',shoot='rangeShoot',far='rangeFar',out='rangeOut',unknown='rangeUnknown'}
NS.EllesmereRangeBracketTokens=BRACKET_TOKEN
local STATE_BRACKET={melee='melee',close='deadzone',boundary='deadzone',shoot='shoot',far='far',out='out',beyond='out',distance='unknown',unknown='unknown'}
local STATE_FALLBACK={melee={199/255,135/255,1},deadzone={1,.3,.25},shoot={.25,.84,.66}}
-- The color of a range state (Companion's range palette once it is built; else the token).
function NS.EllesmereRangeStateColour(state)
    local R=NS.EllesmereRangePalette
    local c=type(R)=='table' and R[state]
    if type(c)=='table' then return c end
    local key=STATE_BRACKET[state] or 'unknown'
    -- Without Companion (test worlds): the saved color, then the token.
    local saved=type(FHKEllesmereDB)=='table' and type(FHKEllesmereDB.hunterColors)=='table' and FHKEllesmereDB.hunterColors[BRACKET_TOKEN[key]]
    if type(saved)=='table' and type(saved[1])=='number' then return saved end
    local t=NS.Colours and NS.Colours[BRACKET_TOKEN[key]]
    if type(t)=='table' and type(t[1])=='number' then return {t[1],t[2],t[3]} end
    return STATE_FALLBACK[key] or {.62,.66,.70}
end
function NS.EllesmereRangeBracket(key)
    local s=NS.EllesmereIndicatorSettings('range')
    if type(s.brackets)~='table' then s.brackets={} end
    local b=s.brackets[key]
    if type(b)~='table' then b={};s.brackets[key]=b end
    for k,v in pairs(BRACKET_DEFAULT) do if b[k]==nil or type(b[k])~=type(v) then b[k]=v end end
    return b
end
-- Bracket presets: Always Show; Hide While Shooting (the indicator only speaks when you are not
-- shooting); Problems Only (dead zone, too far and out of range, with a pulse on entering).
local BRACKET_PRESETS={
    all={melee={show=true,pulse=false},deadzone={show=true,pulse=false},shoot={show=true,pulse=false},far={show=true,pulse=false},out={show=true,pulse=false},unknown={show=true,pulse=false}},
    quiet={melee={show=true,pulse=false},deadzone={show=true,pulse=false},shoot={show=false,pulse=false},far={show=true,pulse=false},out={show=true,pulse=false},unknown={show=true,pulse=false}},
    problems={melee={show=false,pulse=false},deadzone={show=true,pulse=true},shoot={show=false,pulse=false},far={show=true,pulse=true},out={show=true,pulse=true},unknown={show=false,pulse=false}},
}
-- Fields a preset writes but never compares (G31R-2): Problems Only pulses In Combat once applied (G-NEW-31,
-- open question 3), while a profile saved before keeps reading as Problems Only.
local BRACKET_PRESET_WRITES={problems={deadzone={pulseWhen='combat'},far={pulseWhen='combat'},out={pulseWhen='combat'}}}
-- The class range band (WAR-NEW-1; NS.RegisterEllesmereRangeBand below). Its brackets join the presets (Charge as
-- Shooting, a good state; Too Close as Dead Zone, a problem; Too Close keeps Always: it only reads out of combat),
-- but count towards the preset only while its master is on, so a saved preset reads the same with the band off.
local band
local function BandOn() return band~=nil and NS.EllesmereIndicatorSettings('range')[band.setting]==true end
function NS.GetEllesmereRangeBracketPreset()
    -- Custom chosen in the dropdown stays Custom (tracker A12): its distance rows open.
    if NS.EllesmereIndicatorSettings('range').bracketCustom==true then return 'custom' end
    local skipBand=band~=nil and not BandOn()
    for name,preset in pairs(BRACKET_PRESETS) do
        local match=true
        for key,fields in pairs(preset) do
            if not (skipBand and band.byKey[key]) then
                local b=NS.EllesmereRangeBracket(key)
                for k,v in pairs(fields) do if b[k]~=v then match=false end end
            end
        end
        if match then return name end
    end
    return 'custom'
end
function NS.ApplyEllesmereRangeBracketPreset(name)
    local s=NS.EllesmereIndicatorSettings('range')
    if name=='custom' then s.bracketCustom=true;NS.ApplyEllesmereIndicators();return true end
    local preset=BRACKET_PRESETS[name]
    if not preset then return false end
    s.bracketCustom=false
    for key,fields in pairs(preset) do
        local b=NS.EllesmereRangeBracket(key)
        for k,v in pairs(fields) do b[k]=v end
    end
    for key,fields in pairs(BRACKET_PRESET_WRITES[name] or {}) do
        local b=NS.EllesmereRangeBracket(key)
        for k,v in pairs(fields) do b[k]=v end
    end
    NS.ApplyEllesmereIndicators()
    return true
end
-- Class range bands (WAR-NEW-1, F8.WAR1): a class file adds its own brackets to the Range Indicator, as class cues
-- plug into ClassCues.lua. def = {setting = its indicators.range master key (default false), master = {text, tooltip,
-- note}, brackets = {{key, name, token, label, like, preview}, ...} in distance order (they follow Melee; like = the
-- bracket whose preset fields they take), Classify = fn(sample, high, exact)}. Classify runs for the target only,
-- out of the indicator's own reading, and sets sample.band to a bracket key or leaves it nil: the range state stays,
-- so nameplates and the unit frame range bar keep their reading (Decision D4). The class file loads for its class
-- only (P8), so other classes register nothing and pay one nil check. (band and BandOn are declared above the presets.)
function NS.RegisterEllesmereRangeBand(def)
    if band or type(def)~='table' or type(def.setting)~='string' or type(def.Classify)~='function' or type(def.brackets)~='table' then return false end
    band={setting=def.setting,master=type(def.master)=='table' and def.master or {},Classify=def.Classify,items={},byKey={}}
    defaults.range[def.setting]=false
    local at=2
    for _,item in ipairs(def.brackets) do
        local key=item.key
        if type(key)=='string' and not BRACKET_TOKEN[key] then
            table.insert(BRACKETS,at,{key,item.name});at=at+1
            BRACKET_TOKEN[key],STATE_BRACKET[key]=item.token,key
            for _,preset in pairs(BRACKET_PRESETS) do preset[key]=preset[item.like] end
            band.items[#band.items+1]=item;band.byKey[key]=item
        end
    end
    local scenarios=NS.EllesmerePreviewScenarios
    if type(scenarios)=='table' then for _,item in ipairs(band.items) do scenarios[item.key]=item.preview end end
    return true
end
NS.EllesmereRangeBandOn=BandOn
-- The centre indicator's look for a band reading: the bracket's token (kept current by ApplyEllesmereHunterColours),
-- its label and its bracket key; nil for any other sample. No allocation.
function NS.EllesmereRangeBandAppearance(sample)
    local item=band and type(sample)=='table' and sample.band and band.byKey[sample.band]
    if not item then return nil end
    local c=NS.Colours and NS.Colours[item.token]
    if type(c)~='table' or type(c[1])~='number' then c=item.fallback end
    return c,item.label,item.key
end
-- The eye's cycle with the band on: base with the band's states after Melee (one list, built once).
function NS.EllesmereRangeBandCycle(base)
    if not BandOn() or type(base)~='table' then return nil end
    if band.cycleBase~=base then
        local list={base[1]}
        for _,item in ipairs(band.items) do list[#list+1]=item.key end
        for i=2,#base do list[#list+1]=base[i] end
        band.cycle,band.cycleBase=list,base
    end
    return band.cycle
end
-- G-NEW-35 (F5.G35): Range Text only in range, every class (scopes/G-NEW-35-range-text-in-range-only.md, G35R-1..14).
-- Ellesmere's Distance to Target Text is read as the nameplate profile's rangeTextEnabled through the module's public
-- NP_GetProfile (TIER_C.md saved-key register); only a plain true is on. No hook, event or job.
local HunterInRange,OtherMaximum
do
local HUNTER_IN={shoot=true,close=true,melee=true}
local lastBracket,lastHigh -- one parse per bracket string (the target's reading repeats it every sweep)
-- A hunter's reading is in range while shooting, in the dead zone, in melee, or a Distance whose upper edge is within the
-- shot maximum (sample.maximum: Auto Shot, Hawk Eye and the Sniper bonus, or the player's Shooting Range).
function HunterInRange(sample)
    local state=sample.state
    if HUNTER_IN[state] then return true end
    if state~='distance' then return false end
    local b=sample.bracket
    if b~=lastBracket then lastBracket=b;lastHigh=type(b)=='string' and tonumber(b:match(DASH..'([%d%.]+) yd$')) or nil end
    local max=tonumber(sample.maximum)
    return lastHigh~=nil and max~=nil and lastHigh<=max
end
-- G35R-9: a reading's inRange (a boolean). Readings of NS.GetEllesmereRange carry it; others (the preview samples) are
-- read by the hunter rule.
function NS.EllesmereRangeInRange(sample)
    if type(sample)~='table' then return false end
    if type(sample.inRange)=='boolean' then return sample.inRange end
    return HunterInRange(sample)
end
function NS.EllesmereDistanceTextOn()
    local np=_G.EllesmereNameplates_NS
    local p=type(np)=='table' and type(np.NP_GetProfile)=='function' and np.NP_GetProfile() or nil
    local v=type(p)=='table' and p.rangeTextEnabled
    if issecretvalue and issecretvalue(v) then return false end
    return v==true
end
-- RG-B12-8 (F1.B12-RG-8): another class's maximum follows Ellesmere's Out of Range = Custom distance where the player set
-- one, so the plate's number and Ellesmere's out-of-range fade agree (DESIGN_DECISIONS Range: no number out of range).
-- The nameplate profile's outOfRangeMode and outOfRangeCustomRange are read through the public NP_GetProfile (TIER_C.md
-- section 6, R17) and passed to Ellesmere's Range_GetAttackCutoff, which rounds and clamps them as its fade does
-- (EUI_Nameplates_Init.lua:358-359). Else our own Custom Out Of Range distance, else the class default.
function OtherMaximum()
    local np=_G.EllesmereNameplates_NS
    local p=type(np)=='table' and type(np.NP_GetProfile)=='function' and np.NP_GetProfile() or nil
    if type(p)=='table' then
        local mode,v=p.outOfRangeMode,p.outOfRangeCustomRange
        if not (NS.IsSecret(mode) or NS.IsSecret(v)) and mode=='custom' and tonumber(v) then
            local cut=NS.SafeNumber(Read(EUI.Range_GetAttackCutoff,v))
            if cut then return cut end
        end
    end
    local custom=NS.EllesmereRangeCustom
    return custom and tonumber(custom.out) or NS.SafeNumber(Read(EUI.Range_GetAttackCutoff),40)
end
local function On(key)
    if NS.EllesmereFrameOn then return NS.EllesmereFrameOn(key)==true end
    return type(FHKEllesmereDB)=='table' and FHKEllesmereDB[key]==true
end
-- What the target plate's Range Text shows: false, 'all' (every reading) or 'inrange'. A hunter: Range Text, with its
-- cog's Only In Range (nameplateRangeTextInRange, a restriction). Other classes: only the in-range form, on their own key
-- (nameplateRangeTextOthers; G35R-1, RT-B12-04: a hunter's Only In Range never turns it on for alts on the profile),
-- standing down while Ellesmere's Distance to Target Text is on, so one plate never carries two numbers (G35R-7;
-- hunters keep both, G35R-13).
function NS.EllesmereRangeTextMode()
    if select(2,UnitClass('player'))=='HUNTER' then
        if not On('nameplateRangeText') then return false end
        return On('nameplateRangeTextInRange') and 'inrange' or 'all'
    end
    if not On('nameplateRangeTextOthers') or NS.EllesmereDistanceTextOn() then return false end
    return 'inrange'
end
-- The eye's reading (G35R-3): a hunter's own sample; another class in range at its cutoff (melee "0-5", a caster a band
-- under its longest spell). One table, rebuilt only when the cutoff changes.
local preview={state='distance',title='In range',bracket='',minimum=0,maximum=-1,inRange=true}
function NS.EllesmereRangePreviewReading(base)
    if select(2,UnitClass('player'))=='HUNTER' then return base end
    local cut=OtherMaximum()
    if preview.maximum~=cut then
        preview.maximum=cut
        if cut<=5 then
            preview.state,preview.title,preview.bracket,preview.distance='melee','Melee','0'..DASH..'5 yd',nil
        else
            local low=math.floor(cut*.6/5)*5
            preview.state,preview.title,preview.distance='distance','In range',low
            preview.bracket=string.format('%g'..DASH..'%g yd',low,low+5)
        end
    end
    return preview
end
end
-- G-NEW-35 end
local otherSamples={} -- F3.PERF-1 W2: other classes' range samples, one per unit token
-- The range reading for a unit. Hunters: RangeBackend.lua's reading. F3.PERF-1 W2 (PMX-2): other classes get one sample
-- table per unit token, refreshed in place on every read (the F1R-04 pattern of RangeBackend.lua's GetUnitRange); a caller
-- that keeps it sees the newer reading of the same unit. Read only (the band's Classify, part of this reading, writes band).
function NS.GetEllesmereRange(unit)
    if select(2,UnitClass('player'))=='HUNTER' then
        local v=NS.GetUnitRange(unit)
        if type(v)=='table' then v.inRange=HunterInRange(v) end
        return v
    end
    local custom=NS.EllesmereRangeCustom
    local slot=type(unit)=='string' and not (issecretvalue and issecretvalue(unit)) and unit or ''
    local sample=otherSamples[slot]
    if not sample then sample={};otherSamples[slot]=sample end
    sample.state,sample.title,sample.bracket,sample.minimum,sample.maximum,sample.inRange='unknown','Range unavailable','',0,OtherMaximum(),false
    sample.exact,sample.distance,sample.band=nil,nil,nil
    if Read(UnitExists,unit)~=true or Read(UnitCanAttack,'player',unit)~=true or Read(UnitIsDead,unit)==true then return sample end
    local api=NS.RangeLogic
    local exact=api and api.ReadDistance and api.ReadDistance(unit)
    local bracket=api and api.ReadLibraryBracket and api.ReadLibraryBracket(unit)
    local low,high=bracket and bracket.low,bracket and bracket.high
    if type(exact)=='number' then
        sample.exact=string.format('%.1f yd',exact)
        low=math.floor(exact/5)*5;high=low+5
        if exact<=5 then low,high=0,5 end
    end
    -- Ellesmere's single-unit helpers keep one-slot caches (review R6): the target only;
    -- other plates use the sweep API.
    local single=unit=='target'
    if type(low)~='number' and single then low=Read(EUI.Range_LowerBound,unit) end
    if type(low)=='number' then
        sample.bracket=type(high)=='number' and string.format('%g' .. DASH .. '%g yd',low,high) or string.format('%g+ yd',low)
        sample.distance=exact or low;sample.state,sample.title='distance','Distance'
    end
    local beyond
    if single then beyond=Read(EUI.Range_IsBeyondAttackRange,unit,sample.maximum)
    else beyond=Read(EUI.Range_SweepBeyond,unit,sample.maximum) end
    if type(exact)=='number' and exact>sample.maximum or beyond==true then sample.state,sample.title='out','Out of range'
    elseif type(high)=='number' and high<=(custom and custom.melee or 5) then sample.state,sample.title='melee','Melee'
    elseif beyond==false then sample.title='In range' end
    -- G-NEW-35 (G35R-9): in range at the class maximum: melee, Ellesmere's not-beyond answer, or an exact distance
    -- (one past the maximum is 'out' above). An unanswered probe or a secret value stays not in range.
    sample.inRange=sample.state~='out' and (sample.state=='melee' or beyond==false or type(exact)=='number')
    if band and single and BandOn() then band.Classify(sample,high,exact) end
    return sample
end
-- Text follows the font of the module that owns it (audit F18): plate text uses
-- Nameplates; the centre range indicator sits with Resource Bars.
local function Font(fs,size,module)
    module=module or 'nameplates'
    if EUI.ApplyModuleFont then EUI.ApplyModuleFont(fs,nil,size,module)
    else fs:SetFont((EUI.GetFontPath and EUI.GetFontPath(module)) or 'Fonts\\FRIZQT__.TTF',size,'OUTLINE') end
    if NS.ApplyEllesmereCueText then NS.ApplyEllesmereCueText(fs,'world') end
end
-- Ellesmere's text knobs (size and outline) for our own text. 'default' keeps the module
-- font's own flags (today's look); the others set the outline explicitly.
local OUTLINE_FLAGS={none='',outline='OUTLINE',thick='THICKOUTLINE'}
function NS.ApplyEllesmereIndicatorText(fs,size,outline,module)
    if not fs or not fs.SetFont then return end
    Font(fs,size,module or 'resourceBars')
    local flags=OUTLINE_FLAGS[outline]
    if flags and fs.GetFont then
        local path,current=fs:GetFont()
        if type(path)=='string' and not (issecretvalue and issecretvalue(path)) then fs:SetFont(path,type(current)=='number' and current or size,flags) end
    end
end
NS.EllesmereTextOutlines={default='Font Default',none='None',outline='Outline',thick='Thick Outline'}
NS.EllesmereTextOutlineOrder={'default','none','outline','thick'}
-- Bar textures: our Flat and Native Texture, plus every texture in Ellesmere's own bar list
-- (its Resource Bars globals, read only, resolved through EllesmereUI.ResolveTexturePath).
local FLAT,NATIVE='Interface\\Buttons\\WHITE8X8','Interface\\AddOns\\EllesmereUI\\media\\textures\\atrocity.tga'
local function Texture(style,key)
    if type(key)=='string' and key~='' then
        local list=NS.EUIGlobal('_ERB_BarTextures','table')
        local path=type(EUI.ResolveTexturePath)=='function' and EUI.ResolveTexturePath(list,key,nil) or (type(list)=='table' and list[key])
        if type(path)=='string' or type(path)=='number' then return path end
    end
    return style=='textured' and NATIVE or FLAT
end
NS.EllesmereIndicatorTexture=Texture
-- The dropdown: our two first, then Ellesmere's list in its own order.
function NS.EllesmereBarTextureChoices()
    local values,order={flat='Flat',textured='Native Texture'},{'flat','textured'}
    local names,list=NS.EUIGlobal('_ERB_BarTextureNames','table'),NS.EUIGlobal('_ERB_BarTextureOrder','table')
    if type(list)=='table' then
        for _,key in ipairs(list) do
            if type(key)=='string' and key~='---' and not values[key] then
                values[key]=type(names)=='table' and names[key] or key;order[#order+1]=key
            end
        end
    end
    return values,order
end
local function Position(frame,settings,home,point)
    frame:ClearAllPoints()
    local pos=settings.position
    if pos then frame:SetPoint(pos.point or 'CENTER',UIParent,pos.relPoint or 'CENTER',pos.x or 0,pos.y or 0)
    else frame:SetPoint(point,home,point,0,point=='TOP' and 0 or -3) end
end
-- A black backdrop extends one physical pixel around the coloured rail only.
-- Anchoring to its texture keeps both orientations and label layout intact.
function NS.PaintEllesmereRangeOutline(frame)
    if not frame or not frame.fill then return end
    local edge=frame._fhkRangeOutline
    local on=NS.EllesmereVividThemeEnabled and NS.EllesmereVividThemeEnabled() and
        not (FHKEllesmereDB and FHKEllesmereDB.pixelIconEdges==false) and
        not (NS.EllesmereRangeBorderTextured and NS.EllesmereRangeBorderTextured())
    if not on then if edge then edge:Hide() end return end
    if not edge then
        edge=frame:CreateTexture(nil,'BACKGROUND',nil,-1)
        frame._fhkRangeOutline=edge
    end
    local size=NS.EllesmereIndicatorSettings('range').borderSize
    size=type(size)=='number' and size or 1
    if size<=0 then if edge then edge:Hide() end return end
    local scale=frame:GetEffectiveScale()
    local px=(EUI.PP and EUI.PP.perfect or 1)/scale*size
    if edge._pixel~=px then
        edge:ClearAllPoints()
        edge:SetPoint('TOPLEFT',frame.fill,'TOPLEFT',-px,px)
        edge:SetPoint('BOTTOMRIGHT',frame.fill,'BOTTOMRIGHT',px,-px)
        edge._pixel=px
    end
    local opacity=NS.EllesmereIndicatorSettings('range').opacity
    local c=NS.EllesmereIndicatorSettings('range').borderColour
    local r,g,b=type(c)=='table' and c.r or 0,type(c)=='table' and c.g or 0,type(c)=='table' and c.b or 0
    if edge._opacity~=opacity or edge._r~=r or edge._g~=g or edge._b~=b then edge:SetColorTexture(r,g,b,opacity);edge._opacity,edge._r,edge._g,edge._b=opacity,r,g,b end
    edge:Show()
    return edge
end
function NS.SyncEllesmereRangeOutline() NS.PaintEllesmereRangeOutline(ranges) end
-- Text knobs shared by the indicators: size and outline (ApplyEllesmereTextStyle), shadow.
local function TextShadow(fs,mode)
    if not fs or not fs.SetShadowOffset or mode==nil or mode=='default' then return end
    if mode=='on' then fs:SetShadowOffset(1,-1);if fs.SetShadowColor then fs:SetShadowColor(0,0,0,1) end
    else fs:SetShadowOffset(0,0) end
end
NS.ApplyEllesmereTextShadow=TextShadow
local function Colour(c,d)
    if type(c)=='table' and type(c.r)=='number' and type(c.g)=='number' and type(c.b)=='number' then return c.r,c.g,c.b end
    return d.r,d.g,d.b
end
-- Visibility holders: each indicator sits in a frame of ours that hides it outside its
-- visibility rule (Ellesmere's Always / In Combat rows), without touching Companion's fades.
local holders={}
local function Holder(kind,frame)
    local h=holders[kind]
    if not h then
        h=CreateFrame('Frame',nil,UIParent);h:SetFrameStrata('MEDIUM');h:EnableMouse(false)
        holders[kind]=h
    end
    if frame and frame.GetParent and frame:GetParent()~=h then frame:SetParent(h) end
    return h
end
-- Combat edges through the kit's event hub (audit Batch 2b P5), only while some indicator uses In Combat.
local function OnCombatEdge() NS.SyncEllesmereIndicatorVisibility();revision=revision+1 end
function NS.SyncEllesmereIndicatorVisibility()
    local any=false
    for kind,h in pairs(holders) do
        h:SetShown(NS.EllesmereIndicatorVisibleNow(kind))
        if NS.EllesmereIndicatorSettings(kind).visibility=='combat' then any=true end
    end
    if NS.EllesmereIndicatorSettings('frame').visibility=='combat' then any=true end
    if not NS.On then return end -- the kit (Bootstrap.lua); absent only in some mocked worlds
    if any then
        NS.On('PLAYER_REGEN_DISABLED','indicatorVisibility',OnCombatEdge);NS.On('PLAYER_REGEN_ENABLED','indicatorVisibility',OnCombatEdge)
    else NS.OffAll('indicatorVisibility') end
end
-- The icon shown in the Weapon Icon shape.
local ICONS={autoshot=75,shoot=5019}
local function IconTexture(source)
    if source=='class' then return 'Interface\\Icons\\ClassIcon_'..tostring(select(2,UnitClass('player')) or 'Hunter') end
    local spell=ICONS[source]
    if spell and C_Spell and C_Spell.GetSpellTexture then
        local ok,tex=pcall(C_Spell.GetSpellTexture,spell)
        if ok and tex and not (issecretvalue and issecretvalue(tex)) then return tex end
    end
    return GetInventoryItemTexture and GetInventoryItemTexture('player',18) or 'Interface\\Icons\\INV_Weapon_Bow_02'
end
local function ApplyRangeShape()
    if not ranges then return end
    local s=NS.EllesmereIndicatorSettings('range')
    Holder('range',ranges)
    -- Scale only once the player has set one: an untouched indicator keeps its inherited scale.
    local scale=type(s.scale)=='number' and s.scale>0 and s.scale or 1
    if ranges.SetScale and (scale~=1 or ranges._fhkScaled) then ranges:SetScale(scale);ranges._fhkScaled=scale~=1 end
    Position(ranges,s,rangeHome,'TOP')
    ranges.rail:ClearAllPoints();ranges.fill:ClearAllPoints()
    ranges.left:ClearAllPoints();ranges.right:ClearAllPoints()
    local thickness=Pixel(s.thickness)
    local tx,ty=s.textX or 0,s.textY or 0
    local br,bg,bb=Colour(s.borderColour,defaults.range.borderColour)
    -- Icon style (player: "an action bar icon that changes colour rather than the
    -- bar"): the chosen icon inside a border in the range colour, the yardage beneath.
    -- The fill paints the border, so every state colour, including facing warnings,
    -- reaches it unchanged.
    -- Block style (player: "just a coloured block with a black outline that changes
    -- colour based on the range"): the fill alone, in the range colour, with an
    -- outline; the yardage stays on the nameplate.
    local iconMode,blockMode=s.orientation=='icon',s.orientation=='block'
    if ranges.icon then ranges.icon:SetShown(iconMode);ranges.iconEdge:SetShown(iconMode) end
    ranges.rail:SetShown(not (iconMode or blockMode))
    -- Block mode uses the shared indicator border (the racial icons' framing).
    local frameBorder=blockMode and NS.AddEllesmereFrameBorder and NS.AddEllesmereFrameBorder(ranges) or ranges._fhkFrameBorder
    -- Border Size in pixels and Border Color (Ellesmere's knobs); 0 hides it. 1 black is today's look.
    local borderPx=type(s.borderSize)=='number' and s.borderSize or 1
    if frameBorder then
        frameBorder:SetShown(blockMode and borderPx>0)
        if blockMode and borderPx>0 and EUI.PP then
            if EUI.PP.SetBorderSize then pcall(EUI.PP.SetBorderSize,ranges,borderPx) end
            if EUI.PP.SetBorderColor then pcall(EUI.PP.SetBorderColor,ranges,br,bg,bb,1) end
        end
    end
    local back=type(s.background)=='table' and s.background or defaults.range.background
    if ranges.rail.SetColorTexture then
        ranges.rail:SetColorTexture(back.r or .12,back.g or .14,back.b or .16,type(back.a)=='number' and back.a or .9)
    end
    if blockMode then
        local w,h=s.blockWidth or 48,s.blockHeight or 14
        ranges:SetSize(w,h)
        ranges.fill:SetPoint('TOPLEFT',ranges,'TOPLEFT',0,0);ranges.fill:SetSize(w,h)
        ranges.fill:SetTexture(Texture('flat',s.texture))
        if ranges.iconEdge then ranges.iconEdge:Hide() end
        -- Facing errors still name themselves, just under the block.
        ranges.left:SetPoint('TOP',ranges.fill,'BOTTOM',tx,ty-2)
        NS.ApplyEllesmereIndicatorText(ranges.left,s.fontSize,s.textOutline);TextShadow(ranges.left,s.textShadow)
        ranges.left:Hide();ranges.right:Hide()
        NS.SyncEllesmereRangeOutline()
        return
    end
    if iconMode then
        local size=s.iconSize or 30
        if not ranges.icon then
            ranges.iconEdge=ranges:CreateTexture(nil,'BACKGROUND',nil,-2)
            ranges.icon=ranges:CreateTexture(nil,'ARTWORK',nil,2)
        end
        ranges.iconEdge:SetColorTexture(br,bg,bb,1)
        local z=type(s.iconZoom)=='number' and s.iconZoom or .08
        ranges.icon:SetTexCoord(z,1-z,z,1-z)
        ranges:SetSize(size,size+(s.text and s.fontSize+4 or 0))
        local edge=Pixel(2)
        ranges.fill:SetPoint('TOP',ranges,'TOP',0,0);ranges.fill:SetSize(size,size)
        ranges.iconEdge:ClearAllPoints()
        ranges.iconEdge:SetPoint('TOPLEFT',ranges.fill,'TOPLEFT',-Pixel(borderPx),Pixel(borderPx))
        ranges.iconEdge:SetPoint('BOTTOMRIGHT',ranges.fill,'BOTTOMRIGHT',Pixel(borderPx),-Pixel(borderPx))
        ranges.iconEdge:SetShown(borderPx>0)
        ranges.icon:ClearAllPoints()
        ranges.icon:SetPoint('TOPLEFT',ranges.fill,'TOPLEFT',edge,-edge);ranges.icon:SetPoint('BOTTOMRIGHT',ranges.fill,'BOTTOMRIGHT',-edge,edge)
        ranges.icon:SetTexture(IconTexture(s.iconSource))
        ranges.right:SetPoint('TOP',ranges.fill,'BOTTOM',tx,ty-2)
        ranges.left:SetPoint('TOP',ranges.right,'BOTTOM',0,-1)
        ranges.fill:SetTexture('Interface\\Buttons\\WHITE8X8')
        NS.ApplyEllesmereIndicatorText(ranges.left,s.fontSize,s.textOutline);NS.ApplyEllesmereIndicatorText(ranges.right,s.fontSize,s.textOutline)
        TextShadow(ranges.left,s.textShadow);TextShadow(ranges.right,s.textShadow)
        ranges.left:Hide();ranges.right:SetShown(s.text)
        NS.SyncEllesmereRangeOutline()
        return
    end
    if s.orientation=='vertical' then
        ranges:SetSize(s.text and 110 or thickness,s.length)
        for _,t in ipairs({ranges.rail,ranges.fill}) do
            t:SetPoint('TOPLEFT',ranges,'TOPLEFT',0,0);t:SetPoint('BOTTOMLEFT',ranges,'BOTTOMLEFT',0,0);t:SetWidth(thickness)
        end
        ranges.left:SetPoint('TOPLEFT',ranges,'TOPLEFT',thickness+5+tx,ty)
        ranges.right:SetPoint('BOTTOMLEFT',ranges,'BOTTOMLEFT',thickness+5+tx,ty)
    else
        ranges:SetSize(s.length,s.text and math.max(22,s.fontSize+thickness+6) or thickness)
        for _,t in ipairs({ranges.rail,ranges.fill}) do
            t:SetPoint('BOTTOMLEFT',ranges,'BOTTOMLEFT',0,0);t:SetPoint('BOTTOMRIGHT',ranges,'BOTTOMRIGHT',0,0);t:SetHeight(thickness)
        end
        ranges.left:SetPoint('TOPLEFT',ranges,'TOPLEFT',2+tx,ty-1);ranges.right:SetPoint('TOPRIGHT',ranges,'TOPRIGHT',-2+tx,ty-1)
    end
    ranges.fill:SetTexture(Texture(s.style,s.texture))
    NS.ApplyEllesmereIndicatorText(ranges.left,s.fontSize,s.textOutline);NS.ApplyEllesmereIndicatorText(ranges.right,s.fontSize,s.textOutline)
    TextShadow(ranges.left,s.textShadow);TextShadow(ranges.right,s.textShadow)
    ranges.left:SetShown(s.text);ranges.right:SetShown(s.text)
    NS.SyncEllesmereRangeOutline()
end
-- Border styles for the bar rows (swing timers, range indicator, unit frame range bar): the Kit
-- v2 list (Ellesmere's border textures), else Ellesmere's public dropdown builder directly.
-- nil while the core has only Solid, so the row is left out.
function NS.EllesmereIndicatorBorderStyles()
    local v,o=NS.EllesmereBorderStyles and NS.EllesmereBorderStyles()
    if type(v)=='table' and type(o)=='table' and #o>1 then return v,o end
    if type(EUI.GetBorderTextureDropdown)~='function' then return nil end
    local ok
    ok,v,o=pcall(EUI.GetBorderTextureDropdown)
    if not ok or type(v)~='table' or type(o)~='table' or #o<2 then return nil end
    if not v.solid then
        local nv,no={solid='Solid'},{'solid'}
        for _,k in ipairs(o) do nv[k]=v[k];no[#no+1]=k end
        v,o=nv,no
    end
    return v,o
end
-- Border Style (Cast Bar template, agent N): Solid keeps each shape's own pixel border; any other
-- Ellesmere border texture goes on a child frame of ours around the fill through the public
-- EllesmereUI.ApplyBorderStyle, and the solid pieces hide.
local STRATA={BACKGROUND=true,LOW=true,MEDIUM=true,HIGH=true,DIALOG=true,FULLSCREEN=true,FULLSCREEN_DIALOG=true,TOOLTIP=true}
local function Textured(s)
    return type(s.barBorderStyle)=='string' and s.barBorderStyle~='solid' and s.barBorderStyle~='' and type(s.borderSize)=='number' and s.borderSize>0
        and type(EUI.ApplyBorderStyle)=='function'
end
NS.EllesmereRangeBorderTextured=function() return Textured(NS.EllesmereIndicatorSettings('range')) end
local function StyledEdge(owner,anchor,s,r,g,b)
    local edge=owner._fhkStyledEdge
    if not Textured(s) then if edge then edge:Hide() end return false end
    if not edge then edge=CreateFrame('Frame',nil,owner);edge:EnableMouse(false);owner._fhkStyledEdge=edge end
    edge:ClearAllPoints();edge:SetAllPoints(anchor)
    if edge.SetFrameLevel and owner.GetFrameLevel then edge:SetFrameLevel((owner:GetFrameLevel() or 0)+3) end
    edge:Show()
    pcall(EUI.ApplyBorderStyle,edge,s.borderSize,r,g,b,1,s.barBorderStyle)
    return true
end
local function ApplyRange()
    ApplyRangeShape()
    if not ranges then return end
    local s=NS.EllesmereIndicatorSettings('range')
    -- Frame Strata, as Ellesmere's own elements offer it.
    local strata=STRATA[s.strata] and s.strata or 'MEDIUM'
    local h=holders.range
    if h and h.SetFrameStrata then h:SetFrameStrata(strata) end
    if ranges.SetFrameStrata then ranges:SetFrameStrata(strata) end
    local br,bg,bb=Colour(s.borderColour,defaults.range.borderColour)
    if StyledEdge(ranges,ranges.fill,s,br,bg,bb) then
        if ranges._fhkFrameBorder then ranges._fhkFrameBorder:Hide() end
        if ranges.iconEdge then ranges.iconEdge:Hide() end
        if ranges._fhkRangeOutline then ranges._fhkRangeOutline:Hide() end
    end
    -- Corner Radius (EllesmereUI 9.3.9+; nothing at 0): the block and bar shapes, not the icon.
    local radius=s.orientation~='icon' and type(s.cornerRadius)=='number' and s.cornerRadius or 0
    if NS.ApplyEllesmereCornerRadius and (radius>0 or rawget(ranges,'fhkCornerRadius')) then
        NS.ApplyEllesmereCornerRadius(ranges,radius,s.barBorderStyle,{textures={ranges.fill,ranges.rail},border=Textured(s) and ranges._fhkStyledEdge or ranges,rect=ranges.fill})
    end
end
-- Custom range distances (tracker A12): yards the player set while the bracket preset is
-- Custom. Only keys the player moved are present; the others keep the measured spell ranges.
-- Published as a plain table so the range readers pay one field read.
local DISTANCE_LIMITS={melee={3,10},deadzone={5,20},shoot={20,60},out={20,80}}
NS.EllesmereRangeDistanceLimits=DISTANCE_LIMITS
local function SyncDistances()
    local s=NS.EllesmereIndicatorSettings('range')
    local d=type(s.distances)=='table' and s.distances or {}
    local out,any=nil,false
    if NS.GetEllesmereRangeBracketPreset()=='custom' then
        out={}
        for k,l in pairs(DISTANCE_LIMITS) do
            local v=d[k]
            if type(v)=='number' and v==v and v>=l[1] and v<=l[2] then out[k]=v;any=true end
        end
    end
    local was=NS.EllesmereRangeCustom
    NS.EllesmereRangeCustom=any and out or nil
    if (was~=nil or any) and NS.ResetEllesmereRangeCache then NS.ResetEllesmereRangeCache() end
end
NS.SyncEllesmereRangeDistances=SyncDistances
-- Glow on the range indicator as the target enters a bracket with Pulse On Entering
-- (Ellesmere's glow styles; None by default, today's look).
local pulseToken
function NS.PulseEllesmereRangeGlow()
    if not ranges or not NS.ApplyEllesmereGlow then return end
    local s=NS.EllesmereIndicatorSettings('range')
    local w,h=ranges.fill:GetWidth(),ranges.fill:GetHeight()
    -- Bars and the block resolve Ellesmere's bar glow styles; the Icon shape its icon styles.
    local host=s.orientation=='icon' and 'icon' or 'bar'
    if not NS.ApplyEllesmereGlow(ranges,s,'pulseGlow',w,h,true,host) then return end
    local token={};pulseToken=token
    if C_Timer and C_Timer.After then
        C_Timer.After(.8,function() if pulseToken==token then NS.ApplyEllesmereGlow(ranges,s,'pulseGlow',w,h,false,host) end end)
    end
end
function NS.ApplyEllesmereIndicators()
    revision=revision+1
    SyncDistances()
    ApplyRange()
    if NS.SyncEllesmereFacingCue then NS.SyncEllesmereFacingCue() end
    if attacks then
        local a=NS.EllesmereIndicatorSettings('attacks')
        local h=Holder('attacks',attacks)
        local strata=STRATA[a.strata] and a.strata or 'MEDIUM'
        if h.SetFrameStrata then h:SetFrameStrata(strata) end
        if attacks.SetFrameStrata then attacks:SetFrameStrata(strata) end
        local scale=type(a.scale)=='number' and a.scale>0 and a.scale or 1
        if attacks.SetScale and (scale~=1 or attacks._fhkScaled) then attacks:SetScale(scale);attacks._fhkScaled=scale~=1 end
        Position(attacks,a,attackHome,'TOP')
        -- The original pulse anchor sits just below the HUD, not at its top.
        if not NS.EllesmereIndicatorSettings('attacks').position then
            attacks:ClearAllPoints();attacks:SetPoint('TOP',attackHome,'BOTTOM',0,-3)
        end
        if NS.ApplyAttackCueSize then NS.ApplyAttackCueSize() end
        NS.ApplyEllesmereAttackStyle()
    end
    NS.SyncEllesmereIndicatorVisibility()
    if NS.SyncEllesmereCompanionListening then NS.SyncEllesmereCompanionListening() end
    if NS.RepaintEllesmereRangePreview then NS.RepaintEllesmereRangePreview() end
    if Unlocked() and EUI.NotifyElementResized then
        EUI.NotifyElementResized('ForeverRangeIndicator');EUI.NotifyElementResized('ForeverAttackIndicators')
    end
end
-- Ellesmere's standard knobs on the attack squares (Companion builds them): border size
-- in pixels for the framed squares, label size and outline. Defaults are today's look.
function NS.ApplyEllesmereAttackStyle()
    if not attacks or type(attacks.cells)~='table' then return end
    local s=NS.EllesmereIndicatorSettings('attacks')
    local px=type(s.borderSize)=='number' and s.borderSize or 1
    for _,cell in ipairs(attacks.cells) do
        local square=cell.square
        local border=square and square._fhkFrameBorder
        if border then
            border:SetShown(px>0)
            if px>0 and EUI.PP and EUI.PP.SetBorderSize then pcall(EUI.PP.SetBorderSize,square,px) end
            local c=type(s.borderColour)=='table' and s.borderColour or defaults.attacks.borderColour
            if px>0 and EUI.PP and EUI.PP.SetBorderColor then pcall(EUI.PP.SetBorderColor,square,c.r or 0,c.g or 0,c.b or 0,1) end
        end
        if cell.text and (cell._fhkTextSize~=s.textSize or cell._fhkTextOutline~=s.textOutline) then
            NS.ApplyEllesmereIndicatorText(cell.text,s.textSize,s.textOutline,'extras')
            cell._fhkTextSize,cell._fhkTextOutline=s.textSize,s.textOutline
        end
        if cell.text then
            NS.ApplyEllesmereTextShadow(cell.text,s.textShadow)
            if (s.textX or 0)~=0 or (s.textY or 0)~=0 then
                cell.text:ClearAllPoints();cell.text:SetPoint('TOP',cell,'BOTTOM',s.textX or 0,(s.textY or 0)-1)
            end
        end
    end
end
local function Element(key,label,kind,frame,order)
    return EUI.MakeUnlockElement({key=key,label=label,group='Resource & Cast Bars',order=order,noResize=true,
        getFrame=function() return frame end,getSize=function() return frame:GetWidth(),frame:GetHeight() end,
        isHidden=function() return NS.EllesmereIndicatorSettings(kind).enabled==false end,
        savePos=function(_,point,relPoint,x,y)
            NS.EllesmereIndicatorSettings(kind).position={point=point,relPoint=relPoint,x=x,y=y}
            if not Unlocked() then NS.ApplyEllesmereIndicators() end
        end,
        loadPos=function() return NS.EllesmereIndicatorSettings(kind).position end,
        clearPos=function() NS.EllesmereIndicatorSettings(kind).position=nil end,
        applyPos=function() NS.ApplyEllesmereIndicators() end})
end
function NS.RegisterEllesmereIndicators(rangeFrame,attackFrame,hud)
    ranges,attacks,rangeHome,attackHome=rangeFrame,attackFrame,hud,hud
    ranges:SetParent(UIParent);attacks:SetParent(UIParent)
    NS.ApplyEllesmereIndicators()
    if EUI.MakeUnlockElement and EUI.RegisterUnlockElements then
        if EUI.RegisterUnlockModeListener then EUI:RegisterUnlockModeListener('FHKEllesmereIndicators',function() NS.SyncEllesmereIndicatorVisibility() end) end
        EUI:RegisterUnlockElements({Element('ForeverRangeIndicator','Range Indicator','range',ranges,285),
            Element('ForeverAttackIndicators','Auto Attack Indicators','attacks',attacks,286)},'ForeverRefinements')
    end
end
-- Range cue presets (audit F23): each cue answers its own question, so a preset
-- picks which questions you want answered rather than repeating one fact.
--   Minimal:  target glow + centre line (am I in range of my target?)
--   Weaving:  + plate text, range names, non-target glow, unit-frame bar (where is everything?)
--   Detailed: + yard units, target-of-target bar, attack labels
local RANGE_PRESETS={
    minimal={flat={nameplateRangeText=false,rangeNameColors=false,targetRangeGlow=true,nonTargetRange=false,showRangeUnits=false},
        range={enabled=true,text=false},frame={enabled=false,targettarget=false},attacks={labels=false}},
    weaving={flat={nameplateRangeText=true,rangeNameColors=true,targetRangeGlow=true,nonTargetRange=true,showRangeUnits=false},
        range={enabled=true,text=true},frame={enabled=true,targettarget=false},attacks={labels=true}},
    detailed={flat={nameplateRangeText=true,rangeNameColors=true,targetRangeGlow=true,nonTargetRange=true,showRangeUnits=true},
        range={enabled=true,text=true},frame={enabled=true,targettarget=true},attacks={labels=true}},
}
local function Flag(v) return v==true end -- companion toggles default off (F1.2)
function NS.GetEllesmereRangePreset()
    local db=FHKEllesmereDB or {}
    for name,preset in pairs(RANGE_PRESETS) do
        local match=true
        for key,value in pairs(preset.flat) do
            local current
            if NS.EllesmereFrameOn then current=NS.EllesmereFrameOn(key)==true
            elseif key=='showRangeUnits' then current=db[key]==true
            else current=Flag(db[key]) end
            if current~=value then match=false end
        end
        for kind,fields in pairs(preset) do
            if kind~='flat' then
                local s=NS.EllesmereIndicatorSettings(kind)
                for key,value in pairs(fields) do if (s[key]~=false)~=value then match=false end end
            end
        end
        if match then return name end
    end
    return 'custom'
end
function NS.ApplyEllesmereRangePreset(name)
    local preset=RANGE_PRESETS[name]
    if not preset then return false end
    if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
    for key,value in pairs(preset.flat) do FHKEllesmereDB[key]=value end
    for kind,fields in pairs(preset) do
        if kind~='flat' then
            local s=NS.EllesmereIndicatorSettings(kind)
            for key,value in pairs(fields) do s[key]=value end
        end
    end
    NS.ApplyEllesmereIndicators()
    return true
end
-- A stripe along one edge of host; gap moves it outward.
local function PlaceEdge(t,host,s)
    t:ClearAllPoints()
    local side=s.side
    if side=='left' or side=='right' then
        local edge=side=='left' and 'LEFT' or 'RIGHT'
        local dx=side=='left' and -Pixel(s.gap) or Pixel(s.gap)
        t:SetPoint('TOP'..edge,host,'TOP'..edge,dx,0);t:SetPoint('BOTTOM'..edge,host,'BOTTOM'..edge,dx,0)
        t:SetWidth(Pixel(s.thickness))
    else
        local edge=side=='top' and 'TOP' or 'BOTTOM'
        local dy=side=='top' and Pixel(s.gap) or -Pixel(s.gap)
        t:SetPoint(edge..'LEFT',host,edge..'LEFT',0,dy);t:SetPoint(edge..'RIGHT',host,edge..'RIGHT',0,dy)
        t:SetHeight(Pixel(s.thickness))
    end
    t:SetTexture(Texture(s.style,s.texture))
end
-- Soft range glow for non-target plates: Ellesmere's target-glow art, dimmer and
-- without the centre fill, so the real target glow stays dominant. The ring sits
-- entirely OUTSIDE the bar (extend == corner): an inward overlap met in the middle
-- of short plates and drew a bright line across the health text.
local GLOW_TEX='Interface\\AddOns\\EllesmereUINameplates\\Media\\background.png'
local GLOW_MARGIN,GLOW_CORNER,GLOW_EXTEND=0.48,7,7
local function RangeGlow(plate,f)
    if f.rangeGlow then return f.rangeGlow end
    local g=CreateFrame('Frame',nil,f)
    g:SetFrameStrata('BACKGROUND');g:SetFrameLevel(1)
    g:SetPoint('TOPLEFT',plate.health,'TOPLEFT',-GLOW_EXTEND,GLOW_EXTEND)
    g:SetPoint('BOTTOMRIGHT',plate.health,'BOTTOMRIGHT',GLOW_EXTEND,-GLOW_EXTEND)
    g.textures={}
    local m,c=GLOW_MARGIN,GLOW_CORNER
    local function Tex(l,r,t,b)
        local tex=g:CreateTexture(nil,'BACKGROUND')
        -- Normal blending: an additive glow vanished on bright ground (Barrens,
        -- snow), where every bright hue is under 2.5 : 1 (audit 2026-10-03).
        tex:SetTexture(GLOW_TEX);tex:SetBlendMode('BLEND');tex:SetTexCoord(l,r,t,b)
        g.textures[#g.textures+1]=tex
        return tex
    end
    local tl,tr=Tex(0,m,0,m),Tex(1-m,1,0,m)
    local bl,br=Tex(0,m,1-m,1),Tex(1-m,1,1-m,1)
    for _,corner in ipairs({{tl,'TOPLEFT'},{tr,'TOPRIGHT'},{bl,'BOTTOMLEFT'},{br,'BOTTOMRIGHT'}}) do
        corner[1]:SetSize(c,c);corner[1]:SetPoint(corner[2])
    end
    local top=Tex(m,1-m,0,m);top:SetHeight(c);top:SetPoint('TOPLEFT',tl,'TOPRIGHT');top:SetPoint('TOPRIGHT',tr,'TOPLEFT')
    local bottom=Tex(m,1-m,1-m,1);bottom:SetHeight(c);bottom:SetPoint('BOTTOMLEFT',bl,'BOTTOMRIGHT');bottom:SetPoint('BOTTOMRIGHT',br,'BOTTOMLEFT')
    local left=Tex(0,m,m,1-m);left:SetWidth(c);left:SetPoint('TOPLEFT',tl,'BOTTOMLEFT');left:SetPoint('BOTTOMLEFT',bl,'TOPLEFT')
    local right=Tex(1-m,1,m,1-m);right:SetWidth(c);right:SetPoint('TOPRIGHT',tr,'BOTTOMRIGHT');right:SetPoint('BOTTOMRIGHT',br,'TOPRIGHT')
    g:Hide();f.rangeGlow=g
    return g
end
-- Dark mode (player request): on black plates a glow overpowers everything, so
-- range is a 2px strip along the bottom of every enemy plate instead, the same
-- grammar as the dark swing bars (top line = health, bottom strip = state).
local function DarkMode() return NS.EllesmereDarkMode and NS.EllesmereDarkMode() or false end
local function DarkStrip(plate,f)
    if f.darkStrip then return f.darkStrip end
    local t=f:CreateTexture(nil,'OVERLAY',nil,7)
    t:SetPoint('BOTTOMLEFT',plate.health,'BOTTOMLEFT',0,0);t:SetPoint('BOTTOMRIGHT',plate.health,'BOTTOMRIGHT',0,0)
    t:SetHeight(Pixel(2));t:SetColorTexture(1,1,1,1);t:Hide()
    f.darkStrip=t
    return t
end
-- Shows the non-target range mark in the chosen style and hides the other one.
function NS.SetEllesmereRangeMarkShown(plate,f,shown)
    if DarkMode() then
        f.rangeStrip:Hide();if f.rangeGlow then f.rangeGlow:Hide() end
        DarkStrip(plate,f):SetShown(shown)
        return
    end
    if f.darkStrip then f.darkStrip:Hide() end
    local glow=NS.EllesmereIndicatorSettings('plate').mode~='stripe'
    f.rangeStrip:SetShown(shown and not glow)
    if glow and shown then RangeGlow(plate,f):Show() elseif f.rangeGlow then f.rangeGlow:Hide() end
end
function NS.PaintEllesmereRangeStripe(plate,f,colour)
    local s=NS.EllesmereIndicatorSettings('plate')
    local custom=s.colourMode=='custom' and s.colour or nil
    if DarkMode() then
        DarkStrip(plate,f):SetVertexColor(custom and custom.r or colour[1],custom and custom.g or colour[2],custom and custom.b or colour[3],1)
        return
    end
    if s.mode~='stripe' then
        local g=RangeGlow(plate,f)
        local r,gr,b=custom and custom.r or colour[1],custom and custom.g or colour[2],custom and custom.b or colour[3]
        for _,tex in ipairs(g.textures) do tex:SetVertexColor(r,gr,b,s.glowOpacity or .45) end
        return
    end
    local t=f.rangeStrip
    if f._rangeRevision~=revision then PlaceEdge(t,plate.health,s);f._rangeRevision=revision end
    t:SetVertexColor(custom and custom.r or colour[1],custom and custom.g or colour[2],custom and custom.b or colour[3],s.opacity)
end
-- Outside: a bordered tab joined to the frame's edge, overlapping it by one
-- border pixel so the two borders merge and the tab reads as part of the frame.
-- Inside: the plain accent stripe along the edge.
local function PlaceTab(m,host,s)
    local tab,bar=m.tab,m.bar
    local one=(EUI.PP and EUI.PP.perfect or Pixel(1))/m:GetEffectiveScale()
    local px=one*(s.borderSize or 2)
    tab:ClearAllPoints();bar:ClearAllPoints()
    if s.placement=='inside' then
        tab:SetAllPoints(host);m.border:Hide()
        PlaceEdge(bar,host,s)
        if m.bg then m.bg:ClearAllPoints();m.bg:SetAllPoints(bar) end
        StyledEdge(m,tab,{borderSize=0})
        if NS.ApplyEllesmereCornerRadius and rawget(tab,'fhkCornerRadius') then NS.ApplyEllesmereCornerRadius(tab,0) end
        return
    end
    local bc=type(s.borderColour)=='table' and s.borderColour or defaults.frame.borderColour
    -- Border Style: a textured border replaces the pixel border (agent N).
    local textured=StyledEdge(m,tab,s,bc.r or 0,bc.g or 0,bc.b or 0)
    m.border:SetShown(px>0 and not textured)
    if EUI.PP and EUI.PP.SetBorderSize then EUI.PP.SetBorderSize(tab,s.borderSize or 2) end
    if EUI.PP and EUI.PP.SetBorderColor then pcall(EUI.PP.SetBorderColor,tab,bc.r or 0,bc.g or 0,bc.b or 0,1)
    elseif m.border.SetColorTexture then m.border:SetColorTexture(bc.r or 0,bc.g or 0,bc.b or 0,1) end
    if textured then m.border:Hide() end
    local side,size=s.side,one*s.thickness+2*px
    local off=(s.gap or 0)>0 and one*s.gap or -px
    if side=='left' or side=='right' then
        local near,far=side=='right' and 'LEFT' or 'RIGHT',side=='right' and 'RIGHT' or 'LEFT'
        local dx=side=='right' and off or -off
        tab:SetPoint('TOP'..near,host,'TOP'..far,dx,0);tab:SetPoint('BOTTOM'..near,host,'BOTTOM'..far,dx,0)
        tab:SetWidth(size)
    else
        local near,far=side=='top' and 'BOTTOM' or 'TOP',side=='top' and 'TOP' or 'BOTTOM'
        local dy=side=='top' and off or -off
        tab:SetPoint(near..'LEFT',host,far..'LEFT',0,dy);tab:SetPoint(near..'RIGHT',host,far..'RIGHT',0,dy)
        tab:SetHeight(size)
    end
    bar:SetPoint('TOPLEFT',tab,'TOPLEFT',px,-px);bar:SetPoint('BOTTOMRIGHT',tab,'BOTTOMRIGHT',-px,px)
    bar:SetTexture(Texture(s.style,s.texture))
    if m.bg then m.bg:ClearAllPoints();m.bg:SetAllPoints(bar) end
    if NS.ApplyEllesmereCornerRadius and ((type(s.cornerRadius)=='number' and s.cornerRadius>0) or rawget(tab,'fhkCornerRadius')) then
        NS.ApplyEllesmereCornerRadius(tab,s.cornerRadius,s.barBorderStyle,{textures={bar,m.bg},border=textured and m._fhkStyledEdge or tab})
    end
end
-- Range bar on Ellesmere unit frames in the range colour, fading in and out
-- with the reading.
-- Preview eye (agent N, gap #17): the frames Companion paints are remembered (weak keys), and
-- every one that is on screen shows the bar cycling through the range states this class reaches,
-- 1.5 s each, in their bracket colors, until the eye is turned off (agent S, 2026-10-07).
local markFrames=setmetatable({},{__mode='k'})
local markPreviewState
local function MarkPreview() return markPreviewState~=nil end
function NS.PaintEllesmereFrameRangeMark(frame,colour,visible)
    markFrames[frame]=true
    if MarkPreview() then
        colour=NS.EllesmereRangeStateColour(markPreviewState);visible=true
    else visible=visible and NS.EllesmereIndicatorVisibleNow('frame') end
    local m=frame._fhkRangeMark
    if not m then
        if not visible then return end
        m=CreateFrame('Frame',nil,frame)
        m:SetAllPoints(frame);m:SetFrameLevel(frame:GetFrameLevel()+20);m:EnableMouse(false)
        m.tab=CreateFrame('Frame',nil,m);m.tab:EnableMouse(false)
        m.bar=m.tab:CreateTexture(nil,'ARTWORK')
        -- Background behind the fill (none by default: alpha 0).
        m.bg=m.tab:CreateTexture(nil,'BACKGROUND',nil,1)
        -- Ellesmere's own pixel-perfect border, so the tab matches the frame's.
        if EUI.PP and EUI.PP.CreateBorder then m.border=EUI.PP.CreateBorder(m.tab,0,0,0,1,2,'OVERLAY',0) end
        if not m.border then
            m.border=m.tab:CreateTexture(nil,'BACKGROUND');m.border:SetAllPoints(m.tab)
            m.border:SetColorTexture(0,0,0,1)
        end
        m:SetAlpha(0);m._fhkHideAfterFade=true;m:Hide()
        frame._fhkRangeMark=m
    end
    local s=NS.EllesmereIndicatorSettings('frame')
    if visible then
        local scale=m:GetEffectiveScale()
        if m._revision~=revision or m._scale~=scale then PlaceTab(m,frame,s);m._revision=revision;m._scale=scale end
        local c=s.colourMode=='custom' and s.colour or nil
        m.bar:SetVertexColor(c and c.r or colour[1],c and c.g or colour[2],c and c.b or colour[3],s.opacity)
        local bgc=NS.EllesmereKitColour and NS.EllesmereKitColour(s.bgColor) or type(s.bgColor)=='table' and s.bgColor or defaults.frame.bgColor
        local bga=type(s.bgAlpha)=='number' and s.bgAlpha or 0
        if m.bg then m.bg:SetColorTexture(bgc.r or 0,bgc.g or 0,bgc.b or 0,bga) end
    end
    if NS.FadeEllesmere then NS.FadeEllesmere(m,visible) else m:SetShown(visible);m:SetAlpha(visible and 1 or 0) end
end
-- The bar hides while range is unknown, so the cycle leaves Unknown out.
local MARK_CYCLE={HUNTER={'melee','close','shoot','far','out'},other={'melee','shoot','out'}}
local markToken
function NS.PreviewEllesmereFrameRangeBar(on)
    local list=MARK_CYCLE[select(2,UnitClass('player'))] or MARK_CYCLE.other
    local token={};markToken=token
    local i=1
    local function Paint()
        markPreviewState=on and list[i] or nil
        revision=revision+1
        -- Off: hidden until Companion's next range pass paints the real reading.
        for frame in pairs(markFrames) do NS.PaintEllesmereFrameRangeMark(frame,nil,on and true or false) end
    end
    Paint()
    -- One timer at a time, only while the eye is on.
    if on and C_Timer and C_Timer.After then
        local function Step()
            if markToken~=token then return end
            i=i%#list+1;Paint()
            C_Timer.After(1.5,Step)
        end
        C_Timer.After(1.5,Step)
    end
end
function NS.EllesmereFrameRangeBarPreviewing() return MarkPreview() end
-- The Unit Frames > Frame Cues header draws the bar on its sample frame (player report 2026-10-07:
-- "the point of the preview is to mock up how the options impact what the player sees"): the same tab,
-- placement, border, texture and colours as the live bar, shown at once (no fade, no visibility rule).
function NS.PaintEllesmereFrameRangeMarkSample(frame,state,show)
    local m=frame and frame._fhkRangeMarkSample
    if not show then if m then m:Hide() end return end
    if not m then
        m=CreateFrame('Frame',nil,frame);m:SetAllPoints(frame);m:SetFrameLevel(frame:GetFrameLevel()+20);m:EnableMouse(false)
        m.tab=CreateFrame('Frame',nil,m);m.tab:EnableMouse(false)
        m.bar=m.tab:CreateTexture(nil,'ARTWORK')
        m.bg=m.tab:CreateTexture(nil,'BACKGROUND',nil,1)
        if EUI.PP and EUI.PP.CreateBorder then m.border=EUI.PP.CreateBorder(m.tab,0,0,0,1,2,'OVERLAY',0) end
        if not m.border then m.border=m.tab:CreateTexture(nil,'BACKGROUND');m.border:SetAllPoints(m.tab);m.border:SetColorTexture(0,0,0,1) end
        frame._fhkRangeMarkSample=m
    end
    local s=NS.EllesmereIndicatorSettings('frame')
    PlaceTab(m,frame,s)
    local colour=NS.EllesmereRangeStateColour and NS.EllesmereRangeStateColour(state or 'shoot') or {.25,.84,.66}
    local c=s.colourMode=='custom' and s.colour or nil
    m.bar:SetVertexColor(c and c.r or colour[1],c and c.g or colour[2],c and c.b or colour[3],s.opacity)
    local bgc=NS.EllesmereKitColour and NS.EllesmereKitColour(s.bgColor) or type(s.bgColor)=='table' and s.bgColor or defaults.frame.bgColor
    m.bg:SetColorTexture(bgc.r or 0,bgc.g or 0,bgc.b or 0,type(s.bgAlpha)=='number' and s.bgAlpha or 0)
    m:SetAlpha(1);m:Show()
    return m -- the Frame Cues header maps its tab to the RANGE BAR master (G-NEW-7)
end
NS.EllesmereFrameRangeBarPreviewState=function() return markPreviewState end
local slots={
    {key='textSlotTop',anchor='BOTTOM',point='TOP',xOff=0,top=true,justify='CENTER'}, -- SetJustifyH takes LEFT/CENTER/RIGHT only (review)
    {key='textSlotLeft',anchor='LEFT',point='LEFT',xOff=4},
    {key='textSlotCenter',anchor='CENTER',point='CENTER',xOff=0},
    {key='textSlotRight',anchor='RIGHT',point='RIGHT',xOff=-2},
    {key='textSlotBottomLeft',anchor='TOPLEFT',point='BOTTOMLEFT',xOff=0,bottom=true,justify='LEFT'},
    {key='textSlotBottomRight',anchor='TOPRIGHT',point='BOTTOMRIGHT',xOff=0,bottom=true,justify='RIGHT'}}
local kinds={euiRangeDistance=true,euiRangeState=true,euiRangeFull=true}
-- Changes to native text-slot cogs invalidate only layout, not range probes. Instead of
-- hooking the nameplate module's refresh (plugin rules), a cheap signature of the slot
-- settings is compared at most once a second.
local SLOT_FIELDS={'','Size','XOffset','YOffset','Strata'}
local slotSig,slotSigAt
local slotParts={} -- reused: the signature allocates no table (audit C28)
local function CheckSlotSettings(p)
    local now=GetTime()
    if slotSigAt and now-slotSigAt<1 then return end
    slotSigAt=now
    local parts=slotParts
    for i=#parts,1,-1 do parts[i]=nil end
    for _,slot in ipairs(slots) do
        for _,field in ipairs(SLOT_FIELDS) do parts[#parts+1]=tostring(p[slot.key..field]) end
    end
    local sig=table.concat(parts,'|')
    if slotSig and sig~=slotSig then revision=revision+1 end
    slotSig=sig
end
NS.CheckEllesmereRangeSlotSettings=function(p) slotSigAt=nil;CheckSlotSettings(p or {}) end
-- Range text coloring: Range State (the range colors), Native Slot Color, Custom (swatch) or
-- Class (your class color, read once).
local classRGB
local function ClassColour()
    if classRGB then return classRGB end
    local _,c=UnitClass('player')
    local colors=rawget(_G,'RAID_CLASS_COLORS')
    local cc=type(colors)=='table' and type(c)=='string' and colors[c]
    classRGB=type(cc)=='table' and type(cc.r)=='number' and {r=cc.r,g=cc.g,b=cc.b} or {r=1,g=1,b=1}
    return classRGB
end
local function TextColour(s)
    if s.textColourMode=='custom' then return s.textColour end
    if s.textColourMode=='class' then return ClassColour() end
end
NS.EllesmereRangeTextColour=TextColour
function NS.PaintEllesmereRangeText(plate,f,distance,state,colour,visible)
    local np=_G.EllesmereNameplates_NS
    local p=np and (np.NP_GetProfile and np.NP_GetProfile() or np.db and np.db.profile) or {}
    p=p or {}
    CheckSlotSettings(p)
    local s=NS.EllesmereIndicatorSettings('plate')
    f.rangeSlots=f.rangeSlots or {}
    local assigned=false
    for _,slot in ipairs(slots) do
        local key=slot.key
        local element=np and np.GetTextSlot and np.GetTextSlot(key) or p[key]
        local fs=f.rangeSlots[key]
        if kinds[element] then
            assigned=true
            if not fs then fs=f:CreateFontString(nil,'OVERLAY');f.rangeSlots[key]=fs end
            -- Native slot position/size/strata and colour controls remain authoritative.
            local drop=plate.cast and plate.cast:IsShown() and (tonumber(NS.EUIField and NS.EUIField(plate,'_castDrop')) or 0) or 0
            if fs._revision~=revision or fs._element~=element or fs._drop~=drop then
                if np.SlotTextHost then fs:SetParent(np.SlotTextHost(plate,key,p[key..'Strata'] or 'MEDIUM')) end
                if np.SetFSFont then np.SetFSFont(fs,np.GetTextSlotSize and np.GetTextSlotSize(key) or 10)
                else Font(fs,p[key..'Size'] or 10) end
                local x,y=p[key..'XOffset'] or 0,p[key..'YOffset'] or 0
                if plate.PlaceSlotText then plate:PlaceSlotText(fs,slot,x,y+(slot.top and 5 or 0))
                else
                    fs:ClearAllPoints();fs:SetPoint(slot.anchor,plate.health,slot.point,slot.xOff+x,y+(slot.bottom and drop-2 or slot.top and 5 or 0))
                end
                fs:SetJustifyH(slot.justify or slot.anchor)
                fs._revision,fs._element,fs._drop=revision,element,drop
            end
            local text=element=='euiRangeState' and state or element=='euiRangeFull' and (distance..' | '..state) or distance
            if fs._text~=text then fs:SetText(text);fs._text=text end
            local custom=TextColour(s) or s.textColourMode=='slot' and
                (p[key..'Color'] or np.defaults and np.defaults[key..'Color'])
            fs:SetTextColor(custom and custom.r or colour[1],custom and custom.g or colour[2],custom and custom.b or colour[3],1)
            fs:SetShown(visible)
        elseif fs then fs:Hide() end
    end
    -- Hidden default text keeps its place: the loot cue may be using it (suite review SF-9).
    if not assigned and visible then
        -- Same face and outline as the plate's health numbers (text consistency).
        -- Font and anchor only when they change (review R10); the colour follows range every tick.
        local anchor=plate.cast and plate.cast:IsShown() and plate.cast or plate.health
        if f._fhkTextRevision~=revision or f._fhkTextAnchor~=anchor then
            if np and np.SetFSFont then np.SetFSFont(f.text,s.textSize) else Font(f.text,s.textSize,'nameplates') end
            -- Outline and shadow from the text cog; Font Default keeps the plate's own.
            local flags=OUTLINE_FLAGS[s.textOutline]
            if flags and f.text.GetFont then
                local path,size=f.text:GetFont()
                if type(path)=='string' and not (issecretvalue and issecretvalue(path)) then f.text:SetFont(path,type(size)=='number' and size or s.textSize,flags) end
            end
            if NS.ApplyEllesmereTextShadow then NS.ApplyEllesmereTextShadow(f.text,s.textShadow) end
            f.text:ClearAllPoints();f.text:SetPoint('TOP',anchor,'BOTTOM',s.textX,s.textY)
            f._fhkTextRevision,f._fhkTextAnchor=revision,anchor
        end
        local c=TextColour(s)
        f.text:SetTextColor(c and c.r or colour[1],c and c.g or colour[2],c and c.b or colour[3],1)
    end
    return assigned
end
-- Section Reset (review C8): a button that restores only its own section's settings, after
-- Ellesmere's confirm popup when the suite offers one. Shared by every companion builder:
-- reset() does the work, then the page re-reads its rows. keeps (VA-6, F1.11): the row labels the
-- Reset leaves as they are on purpose (which features are on); the options stress test reads it.
-- sectionReset (F4.SC-11): with solo, the options kit keeps it its section's last row (RenderSection).
function NS.EllesmereSectionReset(section,reset,tooltip,keeps)
    local name=tostring(section)
    local title='Reset '..name
    local function Go()
        local ok,err=pcall(reset)
        if not ok and type(geterrorhandler)=='function' then pcall(geterrorhandler(),err) end
        if EUI.RefreshPage then pcall(EUI.RefreshPage,EUI) end
    end
    return {type='button',text=title,resetKeeps=keeps,sectionReset=true,
        tooltip=tooltip or ('Restores the '..name..' settings to their defaults. Other sections keep theirs.'),
        onClick=function()
            if type(EUI.ShowConfirmPopup)=='function' and pcall(EUI.ShowConfirmPopup,EUI,{title=title,
                message='Restore the '..name..' settings to their defaults?',confirmText='Reset',cancelText='Cancel',onConfirm=Go}) then
                return
            end
            Go()
        end}
end
-- N34 (SC6C-2): a confirmed section Reset the row kit keeps alone on its row; disabled / why grey it while there is
-- nothing to reset.
local function SoloReset(section,reset,tooltip,disabled,why,keeps)
    local r=NS.EllesmereSectionReset(section,reset,tooltip,keeps)
    r.solo,r.disabled,r.disabledTooltip=true,disabled,why
    return r
end
-- What a section Reset keeps on each indicator (AGENTS P4, F4.R360-RESETS): every switch and the Unlock Mode position.
-- range: the master, Range Indicator Text, the failure cues, a class band (chargeBand), Sniper Shot Shots Left, the
-- Custom bracket choice and each bracket's Show In switch; attacks: the master, the labels, both squares and Show
-- Attack Squares While Off; frame: the master and the three frames.
local RESET_KEEPS={range={'enabled','text','facingWarning','castFailureWarning','chargeBand','sniperShots','bracketCustom','position'},
    attacks={'enabled','labels','melee','ranged','showIdle','position'},frame={'enabled','target','focus','targettarget'},plate={}}
-- One indicator's settings back to DEFAULTS in place (option rows keep their reference), but its switches and position.
local function ResetIndicator(kind)
    local s=NS.EllesmereIndicatorSettings(kind)
    local kept,shows={}, {}
    for _,k in ipairs(RESET_KEEPS[kind] or {}) do kept[k]=s[k] end
    if type(s.brackets)=='table' then
        for key,b in pairs(s.brackets) do if type(b)=='table' and type(b.show)=='boolean' then shows[key]=b.show end end
    end
    for k in pairs(s) do s[k]=nil end
    for k,v in pairs(defaults[kind]) do s[k]=type(v)=='table' and Copy(v) or v end
    for k,v in pairs(kept) do s[k]=v end
    if next(shows) then s.brackets={};for key,show in pairs(shows) do s.brackets[key]={show=show} end end
    NS.ApplyEllesmereIndicators()
end
NS.ResetEllesmereIndicatorSection=ResetIndicator
local SIDES,SIDE_ORDER={left='Left',right='Right',top='Top',bottom='Bottom'},{'left','right','top','bottom'}
local TEXTURES,TEXTURE_ORDER={flat='Flat',textured='Native Texture'},{'flat','textured'}
-- Saved colours are read defensively: a damaged value falls back to the default.
local function RGB(c,d)
    if type(c)=='table' and type(c.r)=='number' and type(c.g)=='number' and type(c.b)=='number' then return c.r,c.g,c.b end
    return d.r,d.g,d.b
end
-- Ellesmere's row tools (review C10): the main choice on the row, sizes in its cog, its
-- colour as an inline swatch. Rows that do not apply grey out and say why (review C9).
-- Option rows read and write the live settings table on every call (tracker A1): a profile
-- switch, import or re-attach hands out a new table, and a captured one would be orphaned.
-- The kit's live settings view (Bootstrap); a plain one where the kit is not loaded (test worlds).
local function Live(get)
    if NS.EllesmereLiveSettings then return NS.EllesmereLiveSettings(get) end
    return setmetatable({},{__index=function(_,k) return get()[k] end,__newindex=function(_,k,v) get()[k]=v end})
end
function NS.AddEllesmereIndicatorOptions(Row,kind)
    local s=Live(function() return NS.EllesmereIndicatorSettings(kind) end)
    local base=defaults[kind]
    local function Set(key,v)
        s[key]=v
        if kind=='attacks' and key=='enabled' then FHKEllesmereDB.attackPulses=v end
        NS.ApplyEllesmereIndicators()
    end
    local function Needs(cfg,off,why) if off then cfg.disabled,cfg.disabledTooltip=off,why end;return cfg end
    local function Toggle(text,key) return {type='toggle',text=text,getValue=function() return s[key]~=false end,setValue=function(v) Set(key,v) end} end
    local function Drop(text,key,values,order) return {type='dropdown',text=text,values=values,order=order,getValue=function() return s[key] end,setValue=function(v) Set(key,v) end} end
    local function Slider(text,key,min,max,step) return {type='slider',text=text,min=min,max=max,step=step or 1,
        getValue=function() local v=s[key];return type(v)=='number' and v or base[key] end,setValue=function(v) Set(key,v) end} end
    local function CogSlider(label,key,min,max,step,off,why) return {type='slider',label=label,min=min,max=max,step=step or 1,disabled=off,disabledTooltip=why,
        get=function() local v=s[key];return type(v)=='number' and v or base[key] end,set=function(v) Set(key,v) end} end
    -- Opacity reads as a percentage (audit F28); stored as 0-1. F4.RR-21 (N22): step 1, no "%" in the label.
    local function CogPercent(label,key,min,off,why) return {type='slider',label=label,min=min,max=100,step=1,disabled=off,disabledTooltip=why,
        get=function() local v=s[key];v=type(v)=='number' and v or base[key] or 1;return math.floor(v*100+.5) end,set=function(v) Set(key,v/100) end} end
    local function CogDrop(label,key,values,order,off,why) return {type='dropdown',label=label,values=values,order=order,disabled=off,disabledTooltip=why,
        get=function() return s[key] end,set=function(v) Set(key,v) end} end
    local function Swatch(key,tip,off,why) return {tooltip=tip,hasAlpha=false,disabled=off,disabledTooltip=why,
        getValue=function() local r,g,b=RGB(s[key],base[key]);return r,g,b,1 end,
        setValue=function(r,g,b)
            if type(r)~='number' or type(g)~='number' or type(b)~='number' then return end
            s[key]={r=r,g=g,b=b};NS.ApplyEllesmereIndicators()
        end} end
    local function ColourMode(text) return Drop(text,'colourMode',{range='Range State',custom='Custom'},{'range','custom'}) end
    -- Every control explains itself on hover (player, 2026-10-06), cog and move rows included.
    local TIPS={['Bar Length']='Length of the bar shapes.',['Bar Thickness']='Thickness of the bar shapes, in pixels.',
        ['Bar Texture']='Fill texture: Flat, Native Texture or one of the Ellesmere bar textures.',['Texture']='Fill texture: Flat, Native Texture or one of the Ellesmere bar textures.',
        ['Block Width']='Width of the Color Block.',['Block Height']='Height of the Color Block.',['Icon Size']='Size of the icon.',
        ['Icon']='Which icon the Icon shape shows.',['Icon Zoom %']='Crops the icon edge, in percent.',
        ['Border Size']='Border thickness in pixels. 0 hides the border.',['Border']='Border thickness in pixels. 0 hides the border.',
        ['Opacity']='Opacity of the element, in percent.',['Font Size']='Size of the text.',['Text Size']='Size of the text.',['Text Outline']='Outline around the text.',
        ['Text Shadow']='Drop shadow behind the text.',['X Offset']='Moves it left or right.',['Y Offset']='Moves it up or down.',
        ['Position']='Which edge of the frame the bar sits on.',['Placement']='Outside the frame as a tab, or inside along its edge.',
        ['Thickness']='Thickness of the bar, in pixels.',['Gap']='Space between the element and what it sits beside.',
        ['Layout']='How the squares are arranged.',['Artwork']='Which icons the squares show.',['Label Size']='Size of the square labels.',
        ['Label Outline']='Outline around the square labels.',['Label Shadow']='Drop shadow behind the square labels.',
        ['Size']='Size of each square.',['Scale %']='Scales the whole element.',['Glow Opacity']='Opacity of the soft glow, in percent.',
        ['Stripe Position']='Which edge of the plate the stripe sits on.',['Stripe Thickness']='Thickness of the stripe, in pixels.',
        ['Stripe Gap']='Space between the stripe and the plate.',['Stripe Opacity']='Opacity of the stripe, in percent.',['Stripe Texture']='Fill texture of the stripe.',
        ['Custom Label']='Text shown instead of the bracket name. Empty keeps the name.',['Pulse On Entering']='Pulses the indicator once when your target enters this bracket. In Combat: only while you are in combat.',
        ['Sound On Entering']='Plays a sound when your target enters this bracket.'}
    local function Tip(c)
        if type(c)~='table' then return end
        if c.tooltip==nil and (c.text or c.label) then c.tooltip=TIPS[c.text or c.label] end
        for _,k in ipairs({'cog','move'}) do
            if type(c[k])=='table' then for _,r in ipairs(c[k].rows or {}) do Tip(r) end end
        end
    end
    local RawRow=Row
    Row=function(l,r,adv) Tip(l);Tip(r);return RawRow(l,r,adv) end
    -- Bar textures from the Ellesmere list; Flat and Native Texture keep their old keys.
    local texValues,texOrder=NS.EllesmereBarTextureChoices()
    local function TextureCog(label,off,why) return {type='dropdown',label=label,values=texValues,order=texOrder,disabled=off,disabledTooltip=why,
        get=function() return s.texture or s.style end,
        set=function(v) if v=='flat' or v=='textured' then s.style,s.texture=v,nil else s.texture=v end;NS.ApplyEllesmereIndicators() end} end
    local VIS,VIS_ORDER={always='Always',combat='In Combat'},{'always','combat'}
    local function Visibility(text) local c=Drop(text,'visibility',VIS,VIS_ORDER);c.tooltip='Always, or only while you are in combat.';return c end
    local function ScaleCog() return {type='slider',label='Scale %',min=50,max=200,step=5,
        get=function() return math.floor((type(s.scale)=='number' and s.scale or 1)*100+.5) end,set=function(v) Set('scale',v/100) end} end
    local SHADOWS,SHADOW_ORDER={default='Font Default',on='On',off='Off'},{'default','on','off'}
    local function AlphaSwatch(key,tip,off,why) return {tooltip=tip,hasAlpha=true,disabled=off,disabledTooltip=why,
        getValue=function() local c=type(s[key])=='table' and s[key] or base[key];return c.r,c.g,c.b,type(c.a)=='number' and c.a or 1 end,
        setValue=function(r,g,b,a)
            if type(r)~='number' or type(g)~='number' or type(b)~='number' then return end
            s[key]={r=r,g=g,b=b,a=type(a)=='number' and a or 1};NS.ApplyEllesmereIndicators()
        end} end
    -- Bar kit rows (Cast Bar template, agent N): Border Style from Ellesmere's border texture list
    -- (public EllesmereUI.GetBorderTextureDropdown; the row is left out without it), Frame Strata,
    -- and the master toggles hide their dependent rows (EllesmereUI.SectionToggleSetValue).
    local function Prebuild() return type(EUI.IsSearchPrebuild)=='function' and EUI.IsSearchPrebuild() or false end
    local function Blank() return NS.EllesmereKitBlank and NS.EllesmereKitBlank() or {type='label',text=''} end
    -- Rows after a master hide while it is off (Kit v2 dependsOn; disabled stays for older cores).
    local function Gated(master,OFF)
        local RawRow=Row
        Row=function(l,r,adv)
            for _,c in ipairs({l,r}) do if type(c)=='table' and c~=master and c.dependsOn==nil then c.dependsOn=OFF end end
            return RawRow(l,r,adv)
        end
    end
    local function BorderStyle(text,tip,off,why)
        local v,o=NS.EllesmereIndicatorBorderStyles()
        if not v then return nil end
        local cog=NS.EllesmereCornerRadiusCog and NS.EllesmereCornerRadiusCog(function() return s.cornerRadius end,
            function(r) s.cornerRadius=r;revision=revision+1;NS.ApplyEllesmereIndicators() end,function() return s.barBorderStyle end,{disabled=off,why=why}) or nil
        return {type='dropdown',text=text,values=v,order=o,disabled=off,disabledTooltip=why,cog=cog,
            tooltip=tip..' Solid is the pixel border; the others are Ellesmere\'s border textures. Picking one sets its usual border color.',
            getValue=function() return v[s.barBorderStyle] and s.barBorderStyle or 'solid' end,
            setValue=function(k)
                if not v[k] then return end
                s.barBorderStyle=k
                if type(EUI.GetBorderStyleSelectDefaults)=='function' then
                    local ok2,c=pcall(EUI.GetBorderStyleSelectDefaults,k)
                    if ok2 and type(c)=='table' and type(c.r)=='number' then s.borderColour={r=c.r,g=c.g,b=c.b} end
                end
                revision=revision+1;NS.ApplyEllesmereIndicators()
            end}
    end
    local function Strata(text,off,why)
        local sv,so={LOW='Low',MEDIUM='Medium',HIGH='High',DIALOG='Dialog'},{'LOW','MEDIUM','HIGH','DIALOG'}
        if NS.EllesmereStrataChoices then
            local kv,ko=NS.EllesmereStrataChoices()
            if type(kv)=='table' and type(ko)=='table' then
                sv,so={},{}
                for _,k in ipairs(ko) do if k~='default' and STRATA[k] and kv[k] then sv[k]=kv[k];so[#so+1]=k end end
            end
        end
        return {type='dropdown',text=text,values=sv,order=so,
            tooltip='Controls the order that overlapping elements display in. Set higher to show above other elements.',disabled=off,disabledTooltip=why,
            getValue=function() return STRATA[s.strata] and s.strata or 'MEDIUM' end,setValue=function(v) if STRATA[v] then Set('strata',v) end end}
    end
    if kind=='plate' then
        local glowOff=function() return s.mode=='stripe' end
        local stripeOff=function() return s.mode~='stripe' end
        local GLOW,STRIPE='This option applies to the Soft Glow mark','This option applies to the Edge Stripe mark'
        local mark=Drop('Non-Target Range Mark','mode',{glow='Soft Glow',stripe='Edge Stripe'},{'glow','stripe'})
        mark.tooltip='How enemies other than your target show their range: a soft glow around the plate or a stripe along one edge. Dark Mode always uses a thin bottom strip.'
        mark.cog={title='Range Mark',rows={CogPercent('Glow Opacity','glowOpacity',10,glowOff,GLOW),
            CogDrop('Stripe Position','side',SIDES,SIDE_ORDER,stripeOff,STRIPE),CogSlider('Stripe Thickness','thickness',1,12,1,stripeOff,STRIPE),
            CogSlider('Stripe Gap','gap',0,12,1,stripeOff,STRIPE),CogPercent('Stripe Opacity','opacity',10,stripeOff,STRIPE),
            CogDrop('Stripe Texture','style',TEXTURES,TEXTURE_ORDER,stripeOff,STRIPE)}}
        local markColour=ColourMode('Range Mark Color')
        markColour.tooltip='Range State: the glow or stripe follows the range colors. Custom: one color, set with the swatch.'
        markColour.swatches={Swatch('colour','Custom Range Mark Color',function() return s.colourMode~='custom' end,'This option requires Range Mark Color set to Custom')}
        Row(mark,markColour)
        local text=Drop('Range Text Color','textColourMode',{range='Range State',slot='Native Slot Color',custom='Custom',class='Class Color'},{'range','slot','custom','class'})
        text.tooltip='Range State: the text follows the range colors. Native Slot Color: the color set on its text slot. Custom: the swatch color. Class Color: your class color. The cog sets the outline and shadow.'
        text.cog={title='Range Text',rows={
            CogSlider('Text Size','textSize',8,20),
            CogDrop('Text Outline','textOutline',NS.EllesmereTextOutlines,NS.EllesmereTextOutlineOrder),
            CogDrop('Text Shadow','textShadow',SHADOWS,SHADOW_ORDER)}}
        text.move={title='Range Text Position',rows={CogSlider('X Offset','textX',-150,150),CogSlider('Y Offset','textY',-60,60)}}
        text.swatches={Swatch('textColour','Custom Range Text Color',function() return s.textColourMode~='custom' end,'This option requires Range Text Color set to Custom')}
        local size=Slider('Default Range Text Size','textSize',8,20)
        size.tooltip='Size of the range text under the plate when no native text slot shows range.'
        size.move={title='Default Range Text Position',rows={CogSlider('X Offset','textX',-150,150),CogSlider('Y Offset','textY',-60,60)}}
        -- Range Text is every class's again (G-NEW-35, F5.G35), so its style rows show for every class.
        Row(text,size)
        -- RU-B12-03 (N34): the confirmed Reset alone on the section's last row; what it leaves is in its tooltip.
        local reset=NS.EllesmereSectionReset('Range Style',function() ResetIndicator('plate') end,
            'Restores the nameplate range mark and range text settings to their defaults. Native text slot settings and other sections keep theirs.')
        reset.solo=true
        Row(reset,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''})
    elseif kind=='frame' then
        local off=function() return s.enabled==false end
        local OFF='Unit Frame Range Bar'
        local bar=Toggle('Unit Frame Range Bar','enabled')
        bar.tooltip='A bar in the range color on the target, focus and target of target frames. It hides while range is unknown.'
        bar.preview={tip='Show the range bar on your target, focus and target of target frames in every range color in turn, until you turn the eye off',
            disabled=off,disabledTooltip=OFF,
            show=function() NS.PreviewEllesmereFrameRangeBar(true) end,hide=function() NS.PreviewEllesmereFrameRangeBar(false) end}
        bar.cog={title='Range Bar',disabled=off,disabledTooltip=OFF,rows={
            CogDrop('Position','side',SIDES,SIDE_ORDER),
            CogDrop('Placement','placement',{outside='Extends the Frame',inside='Inside the Frame'},{'outside','inside'}),
            CogSlider('Thickness','thickness',1,12),CogSlider('Gap','gap',0,12),
            CogSlider('Border','borderSize',0,3,1,function() return s.placement=='inside' end,'This option applies when Placement is Extends the Frame'),
            CogPercent('Opacity','opacity',10),TextureCog('Texture')}}
        local colour=Needs(ColourMode('Range Bar Color'),off,OFF)
        colour.tooltip='Range State: the bar follows the range colors. Custom: one color, set with the swatch. The second swatch is the border color.'
        colour.swatches={Swatch('colour','Custom Range Bar Color',function() return s.colourMode~='custom' end,'This option requires Range Bar Color set to Custom'),
            Swatch('borderColour','Range Bar Border Color',function() return s.placement=='inside' end,'This option applies when Placement is Extends the Frame')}
        Gated(bar,OFF)
        Row(bar,colour)
        local inside=function() return off() or s.placement=='inside' end
        local INSIDE=function() return off() and OFF or 'This option applies when Placement is Extends the Frame' end
        local back={type='slider',text='Range Bar Background',min=0,max=100,step=5,disabled=off,disabledTooltip=OFF,
            tooltip='Opacity of a background behind the bar\'s fill, in percent. 0 (the default) draws none. The swatch is its color.',
            getValue=function() return math.floor((type(s.bgAlpha)=='number' and s.bgAlpha or 0)*100+.5) end,
            setValue=function(v) if type(v)=='number' then s.bgAlpha=v/100;NS.ApplyEllesmereIndicators() end end}
        back.swatches={Swatch('bgColor','Range Bar Background Color',off,OFF)}
        Row(BorderStyle('Range Bar Border Style','The border of the bar when it extends the frame.',inside,INSIDE) or Blank(),back)
        local tf,ff=Needs(Toggle('Target Frame','target'),off,OFF),Needs(Toggle('Focus Frame','focus'),off,OFF)
        tf.tooltip,ff.tooltip='Shows the bar on the target frame.','Shows the bar on the focus frame.'
        Row(tf,ff)
        local tot=Needs(Toggle('Target of Target Frame','targettarget'),off,OFF)
        tot.tooltip='Shows the bar on the target of target frame too. Enemies only; hidden while range is unknown.'
        Row(tot,Needs(Visibility('Range Bar Visibility'),off,OFF))
        -- The frame bar has no free position, so its reset is the section's own (review 2026-10-06).
        Row(NS.EllesmereSectionReset('Range Bar',function() ResetIndicator('frame') end,
            'Restores the range bar look, colors and visibility. Unit Frame Range Bar and the frames it shows on stay on or off.',
            {'Unit Frame Range Bar','Target Frame','Focus Frame','Target of Target Frame'}),
            {type='label',text='The bar moves with its unit frame'})
    elseif kind=='range' then
        local off=function() return s.enabled==false end
        local OFF='Range Indicator'
        -- The switch rows Reset Range Indicator keeps (resetKeeps; F4.R360-RESETS), with each Show In row and a band master.
        local RANGE_KEEPS={'Range Indicator','Range Indicator Text','Facing Failure Cue','Line Of Sight / Movement Failure Cue',
            'Range Bracket Preset','Sniper Shot Shots Left'}
        local indicator=Toggle('Range Indicator','enabled')
        indicator.setValue=function(v)
            if not v and NS.SetEllesmerePreviewScenario then NS.SetEllesmerePreviewScenario(nil) end
            Set('enabled',v)
        end
        indicator.tooltip='The center range indicator for your target: a bar, a block or your weapon icon in the range color.'
        -- The eye cycles through every range state this class reaches, 1.5 s each, in its bracket
        -- color, label and text, until it is turned off or the options close (agent S, 2026-10-07).
        indicator.preview={tip='Preview the range indicator in every range state in turn, until you turn the eye off',disabled=off,disabledTooltip=OFF,show=function()
            if NS.SetEllesmerePreviewScenario then NS.SetEllesmerePreviewScenario('cycle') end
        end,hide=function() if NS.SetEllesmerePreviewScenario then NS.SetEllesmerePreviewScenario(nil) end end}
        local text=Needs(Toggle('Range Indicator Text','text'),function() return off() or s.orientation=='block' end,
            function() return off() and OFF or 'This option does not apply to the Color Block shape' end)
        text.tooltip='Shows the range state and yards beside or under the indicator.'
        text.cog={title='Range Indicator Text',rows={CogSlider('Font Size','fontSize',8,20),CogDrop('Text Outline','textOutline',NS.EllesmereTextOutlines,NS.EllesmereTextOutlineOrder),
            CogDrop('Text Shadow','textShadow',SHADOWS,SHADOW_ORDER)}}
        text.move={title='Range Text Position',rows={CogSlider('X Offset','textX',-100,100),CogSlider('Y Offset','textY',-100,100)}}
        -- Text Coloring (Range State / Class Color / Custom + swatch), agent K's Companion helper.
        if NS.DecorateEllesmereRangeTextColour then NS.DecorateEllesmereRangeTextColour(text) end
        Gated(indicator,OFF)
        Row(indicator,text)
        Row(Needs({type='toggle',text='Facing Failure Cue',
            tooltip='Shows FACE TARGET beside the range indicator when the client reports a facing failure. Clears after a successful harmful cast, target change or a short timeout.',
            getValue=function() return s.facingWarning~=false end,
            setValue=function(v) s.facingWarning=v;if NS.SyncEllesmereFacingCue then NS.SyncEllesmereFacingCue() end end},off,OFF),
            {type='button',text='Check Facing Data',tooltip='Prints what the client reports about facing your target.',
                onClick=function() if NS.ExplainEllesmereFacing then NS.ExplainEllesmereFacing() end end})
        Row(Needs({type='toggle',text='Line Of Sight / Movement Failure Cue',
            tooltip='Shows NO LINE OF SIGHT or STOP MOVING on the range indicator after a confirmed client error. Clears on target change, a successful harmful cast or after 1.2 seconds.',
            getValue=function() return s.castFailureWarning==true end,
            setValue=function(v) s.castFailureWarning=v;if NS.SyncEllesmereFacingCue then NS.SyncEllesmereFacingCue() end end},off,OFF),
            {type='label',text='Cast failures share the range indicator'})
        local bars=function() return s.orientation=='icon' or s.orientation=='block' end
        local BARS='This option applies to the Horizontal and Vertical Bar shapes'
        local notBlock=function() return s.orientation~='block' end
        local notIcon=function() return s.orientation~='icon' end
        local shape=Needs(Drop('Range Indicator Shape','orientation',{horizontal='Horizontal Bar',vertical='Vertical Bar',icon='Icon',block='Color Block'},
            {'block','icon','horizontal','vertical'}),off,OFF)
        shape.tooltip='Color Block: a block with an outline. Icon: an icon framed in the range color. Bars: a thin rail with the range text.'
        shape.cog={title='Range Indicator Size',rows={
            CogSlider('Bar Length','length',80,500,1,bars,BARS),CogSlider('Bar Thickness','thickness',1,16,1,bars,BARS),
            TextureCog('Bar Texture',bars,BARS),
            CogSlider('Block Width','blockWidth',16,200,1,notBlock,'This option applies to the Color Block shape'),
            CogSlider('Block Height','blockHeight',6,40,1,notBlock,'This option applies to the Color Block shape'),
            CogSlider('Icon Size','iconSize',20,48,1,notIcon,'This option applies to the Icon shape'),
            CogDrop('Icon','iconSource',{weapon='Ranged Weapon',autoshot='Auto Shot',shoot='Shoot',class='Class Icon'},{'weapon','autoshot','shoot','class'},notIcon,'This option applies to the Icon shape'),
            {type='slider',label='Icon Zoom %',min=0,max=30,step=1,disabled=notIcon,disabledTooltip='This option applies to the Icon shape',
                get=function() return math.floor((type(s.iconZoom)=='number' and s.iconZoom or .08)*100+.5) end,set=function(v) Set('iconZoom',v/100) end},
            CogSlider('Border Size','borderSize',0,4),CogPercent('Opacity','opacity',10),ScaleCog()}}
        local colour=Needs(ColourMode('Range Indicator Color'),off,OFF)
        colour.tooltip='Range State: the indicator follows the range colors. Custom: one color, set with the swatch. The other swatches are the border and the bar background.'
        colour.swatches={Swatch('colour','Custom Range Indicator Color',function() return s.colourMode~='custom' end,'This option requires Range Indicator Color set to Custom'),
            Swatch('borderColour','Range Indicator Border Color'),
            AlphaSwatch('background','Range Bar Background',bars,BARS)}
        Row(shape,colour)
        Row(Needs(Visibility('Range Indicator Visibility'),off,OFF),Strata('Range Indicator Strata',off,OFF))
        Row(BorderStyle('Range Indicator Border Style','The border around the block, the icon or the bar.',off,OFF) or Blank(),
            {type='label',text='Move it in Unlock Mode: Range Indicator'})
        -- Row order (agent S, 2026-10-07, player: "where's the options for each distance readout and
        -- bar colour?"): the bracket preset, then one row per bracket (show it, its color, what the
        -- text says; the cog holds label, pulse and sound), then the custom distances, the pulse
        -- glow and Sniper Shot.
        Row({type='dropdown',text='Range Bracket Preset',values={all='Always Show',quiet='Hide While Shooting',problems='Problems Only',custom='Custom'},
            order={'all','quiet','problems','custom'},disabled=off,disabledTooltip=OFF,
            tooltip='Always Show: the indicator shows in every bracket. Hide While Shooting: it shows only when you are not in shooting range. Problems Only: dead zone, too far and out of range, each with a pulse as you enter it.',
            getValue=function() return NS.GetEllesmereRangeBracketPreset() end,
            setValue=function(v) NS.ApplyEllesmereRangeBracketPreset(v) end},
            {type='label',text='Custom opens the range distances below'})
        local soundValues={none='None',raid='Raid Warning',alarm='Alarm',ready='Ready Check',tick='Tick'}
        local soundOrder={'none','raid','alarm','ready','tick'}
        local contents={both='State And Yards',label='State Only',yards='Yards Only',none='Color Only'}
        -- Only the brackets this class can reach: Dead Zone, Shooting and Too Far are Hunter readings.
        local hunter=select(2,UnitClass('player'))=='HUNTER'
        local HUNTER_ONLY={deadzone=true,shoot=true,far=true}
        -- Ellesmere's "Apply to: All | Multiple" (public EllesmereUI.BuildSyncIcon, as on the swing
        -- timer rows; Apply To audit G12, agent S): the text content, and the cog's Pulse On Entering
        -- and Sound On Entering, copied across the brackets this class reaches. Colors and custom
        -- labels stay per bracket on purpose.
        local reach,reachNames={},{}
        for _,item in ipairs(BRACKETS) do
            if hunter or not HUNTER_ONLY[item[1]] then reach[#reach+1]=item[1];reachNames[item[1]]=item[2] end
        end
        local function BracketSync(row,side,key,fields,label)
            if Prebuild() or type(EUI.BuildSyncIcon)~='function' or type(row)~='table' then return end
            local region=row[side]
            if type(region)~='table' then return end
            local function Apply(list)
                local src=NS.EllesmereRangeBracket(key)
                for _,k in ipairs(list) do
                    if k~=key and reachNames[k] then
                        local dst=NS.EllesmereRangeBracket(k)
                        for _,f in ipairs(fields) do dst[f]=src[f] end
                    end
                end
                NS.ApplyEllesmereIndicators()
                if EUI.RefreshPage then pcall(EUI.RefreshPage,EUI) end
            end
            pcall(EUI.BuildSyncIcon,{region=region,tooltip='Apply '..label..' to all range brackets',
                isSynced=function()
                    local src=NS.EllesmereRangeBracket(key)
                    for _,k in ipairs(reach) do
                        local dst=NS.EllesmereRangeBracket(k)
                        for _,f in ipairs(fields) do if dst[f]~=src[f] then return false end end
                    end
                    return true
                end,
                onClick=function() Apply(reach) end,
                multiApply={elementKeys=reach,elementLabels=reachNames,getCurrentKey=function() return key end,
                    onApply=function(checked) Apply(type(checked)=='table' and checked or {}) end}})
        end
        -- Each bracket's color: its range* token (Hunter Colors store), shown and saved like every
        -- other token swatch; range readouts only, so swing timers and attack squares keep theirs.
        -- A band's rows (WAR-NEW-1) grey with its master too, and name it.
        local bandOff=function() return off() or not BandOn() end
        local BAND=function() return off() and OFF or band and band.master.text or OFF end
        local function BracketSwatch(key,name)
            local token=BRACKET_TOKEN[key]
            local tip=name..' Color'
            local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(token,tip)
            if type(sw)~='table' then
                sw={tooltip=tip,hasAlpha=false,
                    getValue=function()
                        local c=NS.EllesmereRangeStateColour(key=='deadzone' and 'close' or key)
                        return c[1],c[2],c[3],1
                    end,
                    setValue=function(r,g,b)
                        if type(r)~='number' or type(g)~='number' or type(b)~='number' then return end
                        if type(FHKEllesmereDB.hunterColors)~='table' then FHKEllesmereDB.hunterColors={} end
                        FHKEllesmereDB.hunterColors[token]={r,g,b}
                        if NS.ApplyEllesmereHunterColours then NS.ApplyEllesmereHunterColours() else NS.ApplyEllesmereIndicators() end
                    end}
            end
            sw.disabled,sw.disabledTooltip=band and band.byKey[key] and bandOff or off,band and band.byKey[key] and BAND or OFF
            return sw
        end
        local bandRow=false
        for _,item in ipairs(BRACKETS) do
            local key,name=item[1],item[2]
            if hunter or not HUNTER_ONLY[key] then
            local banded=band and band.byKey[key]
            local dis,why=banded and bandOff or off,banded and BAND or OFF
            -- The band's master leads its bracket rows, with its note beside it (WAR1R-2: no blank half). The note
            -- is kept (keep=true): the row kit would fold it into the tooltip and draw "Charge Band | (blank)" mid-
            -- section (RU-B10-01). Five halves cannot pair without breaking the bracket rows: a recorded N14 deviation.
            if banded and not bandRow then
                bandRow=true
                local m=band.master
                RANGE_KEEPS[#RANGE_KEEPS+1]=m.text
                Row({type='toggle',text=m.text,tooltip=m.tooltip,disabled=off,disabledTooltip=OFF,
                    getValue=function() return BandOn() end,
                    setValue=function(v)
                        -- Switching on under a named preset gives the band's brackets that preset's fields, so the
                        -- preset still reads the same.
                        local preset=v==true and not BandOn() and BRACKET_PRESETS[NS.GetEllesmereRangeBracketPreset()]
                        if preset then
                            for bk in pairs(band.byKey) do
                                local bb=NS.EllesmereRangeBracket(bk)
                                for k,val in pairs(preset[bk] or {}) do bb[k]=val end
                            end
                        end
                        Set(band.setting,v==true)
                    end},
                    {type='label',text=m.note or '',keep=true})
            end
            local b=Live(function() return NS.EllesmereRangeBracket(key) end)
            local function BSet(k,v) b[k]=v;NS.ApplyEllesmereIndicators() end
            RANGE_KEEPS[#RANGE_KEEPS+1]='Show In '..name
            local show={type='toggle',text='Show In '..name,disabled=dis,disabledTooltip=why,
                tooltip=banded and banded.tooltip or 'Off hides the range indicator while your target is in this bracket. Plates and unit frames keep their range color.\n\nThe swatch is this bracket\'s color on the range indicator, the unit frame range bar and nameplate range readouts. Swing timers and attack squares keep their own colors.',
                getValue=function() return b.show end,setValue=function(v) BSet('show',v) end}
            show.swatches={BracketSwatch(key,name)}
            show.cog={title=name..' Bracket',disabled=dis,disabledTooltip=why,rows={
                {type='input',label='Custom Label',get=function() return b.label end,
                    set=function(v)
                        v=type(v)=='string' and v:gsub('|',''):gsub('^%s+',''):gsub('%s+$','') or ''
                        BSet('label',v:sub(1,24))
                    end},
                -- G-NEW-31 (N24): one dropdown over pulse + pulseWhen, so presets, Apply To and saves keep working.
                {type='dropdown',label='Pulse On Entering',values=PULSE_WHEN,order=PULSE_ORDER,
                    get=function() return not b.pulse and 'off' or b.pulseWhen=='combat' and 'combat' or 'always' end,
                    set=function(v) b.pulse=v=='combat' or v=='always';b.pulseWhen=v=='combat' and 'combat' or 'always';NS.ApplyEllesmereIndicators() end},
                {type='dropdown',label='Sound On Entering',values=soundValues,order=soundOrder,get=function() return b.sound end,
                    set=function(v) BSet('sound',v);if NS.PlayEllesmereCueSound then NS.PlayEllesmereCueSound(v,'bracketPreview') end end}}}
            -- The Apply To on Show In covers its cog's pulse and sound (Ellesmere's cog rows host no
            -- sync icon); the one on <Bracket> Text covers what the text says.
            local row=Row(show,{type='dropdown',text=name..' Text',values=contents,order={'both','label','yards','none'},disabled=dis,disabledTooltip=why,
                tooltip='What the range indicator text says in this bracket. Color Only keeps just the bar or block color.',
                getValue=function() return b.content end,setValue=function(v) BSet('content',v) end})
            BracketSync(row,'_leftRegion',key,{'pulse','pulseWhen','sound'},'Pulse On Entering and Sound On Entering')
            BracketSync(row,'_rightRegion',key,{'content'},name..' Text')
            end
        end
        -- Custom range distances (tracker A12), in yards, for the brackets this class can reach.
        local notCustom=function() return off() or NS.GetEllesmereRangeBracketPreset()~='custom' end
        local CUSTOM=function() return off() and OFF or 'This option requires Range Bracket Preset set to Custom' end
        local function Effective(key)
            local d=type(s.distances)=='table' and s.distances[key]
            if type(d)=='number' then return d end
            local sample=NS.GetUnitRange and select(2,UnitClass('player'))=='HUNTER' and NS.EllesmereShotRange and {NS.EllesmereShotRange()} or nil
            if key=='deadzone' then return sample and sample[1] or 8 end
            -- F4.H4: the shooting default is the maximum the indicator uses, Hawk Eye included, without Sniper.
            local high=sample and sample[2] or 35
            local shoot=high+(NS.EllesmereHawkEyeBonus and NS.EllesmereHawkEyeBonus(high) or 0)
            if key=='shoot' then return shoot end
            if key=='out' then return select(2,UnitClass('player'))=='HUNTER' and shoot+6 or (Read(EUI.Range_GetAttackCutoff) or 40) end
            return 5
        end
        local function Distance(text,key,tip)
            local l=DISTANCE_LIMITS[key]
            return {type='slider',text=text,min=l[1],max=l[2],step=1,tooltip=tip,disabled=notCustom,disabledTooltip=CUSTOM,
                getValue=function() return math.floor(Effective(key)+.5) end,
                setValue=function(v)
                    if type(v)~='number' then return end
                    if type(s.distances)~='table' then s.distances={} end
                    s.distances[key]=v;NS.ApplyEllesmereIndicators()
                end}
        end
        local melee=Distance('Melee Range (yd)','melee','Your target counts as in melee up to this many yards.')
        local outFrom=Distance('Out Of Range From (yd)','out','Your target counts as out of range from this many yards.')
        if hunter then
            Row(melee,Distance('Dead Zone Ends (yd)','deadzone','The dead zone runs from melee range to here; Auto Shot works from this distance.'))
            Row(Distance('Shooting Range (yd)','shoot','Auto Shot reaches this far. Sniper Shot adds its 10 yards on top.'),outFrom)
        else
            Row(melee,outFrom)
        end
        -- Pulse Glow (label shortened, agent S: "Range Pulse Glow" was cut off beside its tools). Its
        -- colors go in the glow cog, Ellesmere's own layout for a narrow glow row (colorInCog);
        -- the kit decides that by itself, set here so older kits do the same.
        local pulse=NS.EllesmereGlowRow and NS.EllesmereGlowRow('Pulse',function() return NS.EllesmereIndicatorSettings('range') end,function() NS.PulseEllesmereRangeGlow() end,
            {prefix='pulseGlow',disabled=off,why=OFF,tooltip='A glow on the range indicator as your target enters a bracket with Pulse On Entering. None keeps the plain pulse.'})
        if type(pulse)=='table' and type(pulse.glowSite)=='table' then pulse.glowSite.colorInCog=true end
        if pulse then Row(pulse,Blank()) end
        -- Sniper Shot shots left and its glow (coverage gap 4; agent J, HunterAuras.lua).
        if NS.AddEllesmereSniperRangeRows then NS.AddEllesmereSniperRangeRows(Row) end
        -- N34 (SC6C-2): each Reset asks first and sits alone on its own row, after the section's settings.
        Row(SoloReset('Range Distances',function() s.distances={};NS.ApplyEllesmereIndicators() end,'Returns every range distance to the measured spell ranges.',
            function() return type(s.distances)~='table' or next(s.distances)==nil end,'This option is available after changing a distance'),Blank())
        Row(SoloReset('Range Position',function() s.position=nil;NS.ApplyEllesmereIndicators() end,'Returns the indicator to its place under the HUD. Move it in Unlock Mode.',
            function() return s.position==nil end,'This option is available after moving the indicator in Unlock Mode'),Blank())
        Row(SoloReset('Range Indicator',function()
            -- The bracket colors too (agent S): unset, each follows its shared token again.
            local saved=type(FHKEllesmereDB)=='table' and FHKEllesmereDB.hunterColors
            if type(saved)=='table' then for _,token in pairs(BRACKET_TOKEN) do saved[token]=nil end end
            if NS.ApplyEllesmereHunterColours then NS.ApplyEllesmereHunterColours() end
            ResetIndicator('range')
        end,'Restores the Range Indicator shape, text, colors (the bracket colors too) and bracket labels, pulses and sounds to their defaults. Every switch (the indicator, its text, the failure cues, the Show In rows and the bracket preset) and its position stay.',
            nil,nil,RANGE_KEEPS),Blank())
    else
        local off=function() return s.enabled==false end
        local OFF='Auto Attack Indicators'
        local main=Toggle('Auto Attack Indicators','enabled')
        -- Preview eye once Companion (which draws the squares) offers one: NS.PreviewEllesmereAttackIndicators(on).
        if NS.PreviewEllesmereAttackIndicators then
            main.preview={tip='Light the attack squares until you turn the eye off',disabled=off,disabledTooltip=OFF,
                show=function() NS.PreviewEllesmereAttackIndicators(true) end,hide=function() NS.PreviewEllesmereAttackIndicators(false) end}
        end
        main.tooltip='Squares by the range indicator that light while Auto Shot, Shoot, Throw or melee auto attack is on. The swatch is the square border color.'
        main.swatches={Swatch('borderColour','Attack Square Border Color',function() return off() or s.orientation~='flank' end,
            'This option applies to the Either Side of Range layout, which uses framed squares')}
        main.cog={title='Auto Attack Indicators',disabled=off,disabledTooltip=OFF,rows={
            CogDrop('Layout','orientation',{flank='Either Side of Range',horizontal='Horizontal',vertical='Vertical'},{'flank','horizontal','vertical'}),
            CogSlider('Gap','gap',0,50),
            CogDrop('Artwork','style',{class='Class Icons',combat='Combat Icons'},{'class','combat'},function() return s.orientation=='flank' end,
                'This option does not apply to the Either Side of Range layout, which uses framed squares'),
            CogPercent('Opacity','opacity',10),CogSlider('Border Size','borderSize',0,4,1,function() return s.orientation~='flank' end,
                'This option applies to the Either Side of Range layout, which uses framed squares'),
            CogSlider('Label Size','textSize',6,16),CogDrop('Label Outline','textOutline',NS.EllesmereTextOutlines,NS.EllesmereTextOutlineOrder),
            CogDrop('Label Shadow','textShadow',SHADOWS,SHADOW_ORDER),ScaleCog(),
            {type='slider',label='Size',min=16,max=48,step=1,
                get=function() local v=FHKEllesmereDB.attackCueSize;return type(v)=='number' and v or 28 end,
                set=function(v) FHKEllesmereDB.attackCueSize=v;NS.ApplyEllesmereIndicators() end}}}
        local labels=Needs(Toggle('Attack Indicator Labels','labels'),off,OFF)
        labels.tooltip='Names each square: the ranged one follows Auto Shot, Shoot or Throw.'
        labels.move={title='Attack Label Position',rows={CogSlider('X Offset','textX',-50,50),CogSlider('Y Offset','textY',-50,50)}}
        if NS.EllesmereAttackColourSwatch then labels.swatches={NS.EllesmereAttackColourSwatch('labelColour','Attack Label Color',function() return off() or s.labels==false end,'Attack Indicator Labels')} end
        Gated(main,OFF)
        Row(main,labels)
        local mi,ri=Needs(Toggle('Melee Attack Indicator','melee'),off,OFF),Needs(Toggle('Ranged / Shoot / Throw Indicator','ranged'),off,OFF)
        mi.tooltip,ri.tooltip='Shows the melee auto attack square.','Shows the Auto Shot, Shoot or Throw square.'
        -- Lit, unlit and label colors (agent K, Companion's NS.EllesmereAttackColourSwatch; unset = today's colors).
        local function WithColour(cfg,key,tip,offFn,why)
            if NS.EllesmereAttackColourSwatch then cfg.swatches=cfg.swatches or {};cfg.swatches[#cfg.swatches+1]=NS.EllesmereAttackColourSwatch(key,tip,offFn or off,why or OFF) end
            return cfg
        end
        WithColour(mi,'meleeColour','Melee Square Lit Color');WithColour(ri,'rangedColour','Ranged Square Lit Color')
        Row(mi,ri)
        Row(WithColour(Needs({type='toggle',text='Show Attack Squares While Off',tooltip='Keeps the squares visible while no auto attack is on.',
            getValue=function() return s.showIdle==true end,setValue=function(v) Set('showIdle',v) end},off,OFF),
            'idleColour','Unlit Square Color',function() return off() or s.orientation~='flank' end,
            'This option applies to the Either Side of Range layout, which uses framed squares'),
            Needs(Visibility('Attack Indicator Visibility'),off,OFF))
        -- A glow on a square as its attack switches on (patch 2 B6, agent J). None by default.
        local attackGlow=NS.EllesmereGlowRow and NS.EllesmereGlowRow('Auto Attack',function() return NS.EllesmereIndicatorSettings('attacks') end,function() NS.ApplyEllesmereIndicators() end,
            {prefix='activeGlow',disabled=function() return off() or s.orientation~='flank' end,why='Auto Attack Indicators (Either Side of Range layout)',
            tooltip='A glow on the Auto Shot and melee squares while that attack is on (Either Side of Range layout). None by default.'})
        Row(attackGlow or Blank(),Strata('Attack Indicator Strata',off,OFF))
        Row(SoloReset('Attack Position',function() s.position=nil;NS.ApplyEllesmereIndicators() end,'Returns the squares to their place under the HUD.',
            function() return s.position==nil end,'This option is available after moving the squares in Unlock Mode'),Blank())
        Row(SoloReset('Attack Indicators',function()
            FHKEllesmereDB.attackCueSize=nil
            ResetIndicator('attacks')
        end,'Restores the Auto Attack Indicators look, colors, visibility and strata to their defaults. Auto Attack Indicators, the labels, both squares, Show Attack Squares While Off and their position stay.',
            nil,nil,{'Auto Attack Indicators','Attack Indicator Labels','Melee Attack Indicator','Ranged / Shoot / Throw Indicator','Show Attack Squares While Off'}),Blank())
    end
end
-- Live page preview (Resource Bars > Range header, agent N): the range indicator as configured,
-- once per range state this class can read (hunters: melee, dead zone, shooting, too far, out of
-- range and unknown), in the range bracket colors (agent S) or the Custom color. Repainted when an
-- option changes.
local HUNTER_STATES={{'melee','Melee'},{'close','Dead Zone'},{'shoot','Shooting'},{'far','Too Far'},{'out','Out Of Range'},{'unknown','Unknown'}}
local OTHER_STATES={{'melee','Melee'},{'shoot','In Range'},{'out','Out Of Range'},{'unknown','Unknown'}}
-- Click-to-scroll (G-NEW-7 5.3): each state's sample leads to its Show In row, then Range Indicator
-- (other classes have no Show In Shooting, so their In Range sample lands on Range Indicator).
local PREVIEW_MAP={melee={'RANGE INDICATOR','Show In Melee','Range Indicator'},close={'RANGE INDICATOR','Show In Dead Zone','Range Indicator'},
    shoot={'RANGE INDICATOR','Show In Shooting','Range Indicator'},far={'RANGE INDICATOR','Show In Too Far','Range Indicator'},
    out={'RANGE INDICATOR','Show In Out Of Range','Range Indicator'},unknown={'RANGE INDICATOR','Show In Unknown','Range Indicator'}}
local rangePreview,previewOwner
local function PreviewCell(box,i)
    local cell=box.cells[i]
    if cell then return cell end
    cell=CreateFrame('Frame',nil,box)
    cell.back=cell:CreateTexture(nil,'BACKGROUND',nil,-2)
    cell.rail=cell:CreateTexture(nil,'BACKGROUND',nil,1)
    cell.fill=cell:CreateTexture(nil,'ARTWORK',nil,1)
    cell.icon=cell:CreateTexture(nil,'ARTWORK',nil,2)
    cell.text=cell:CreateFontString(nil,'OVERLAY')
    box.cells[i]=cell
    return cell
end
local function PaintRangePreview()
    local box=rangePreview
    if not box or not box:GetParent() then return end
    local s=NS.EllesmereIndicatorSettings('range')
    local list=select(2,UnitClass('player'))=='HUNTER' and HUNTER_STATES or OTHER_STATES
    -- A class band (WAR-NEW-1) adds its states after Melee while its master is on; the header repaints in place.
    if list==OTHER_STATES and BandOn() then
        if not band.states then
            band.states={OTHER_STATES[1]}
            for _,item in ipairs(band.items) do band.states[#band.states+1]={item.key,item.name} end
            for i=2,#OTHER_STATES do band.states[#band.states+1]=OTHER_STATES[i] end
        end
        list=band.states
    end
    local owner=previewOwner
    if owner then NS.PreviewPaintBegin(owner,box:GetParent()) end
    local shape=s.orientation
    local px=type(s.borderSize)=='number' and s.borderSize or 1
    local w,h
    if shape=='block' then w,h=s.blockWidth or 48,s.blockHeight or 14
    elseif shape=='icon' then w=s.iconSize or 30;h=w
    elseif shape=='vertical' then w,h=math.max(1,s.thickness or 3),math.min(s.length or 260,70)
    else w,h=math.min(s.length or 260,140),math.max(1,s.thickness or 3) end
    local cw=math.max(w,80)+14
    local br,bgc,bb=Colour(s.borderColour,defaults.range.borderColour)
    local back=type(s.background)=='table' and s.background or defaults.range.background
    for i,item in ipairs(list) do
        local cell=PreviewCell(box,i)
        local c=s.colourMode=='custom' and type(s.colour)=='table' and {s.colour.r,s.colour.g,s.colour.b} or NS.EllesmereRangeStateColour(item[1])
        cell:SetSize(cw,h+22)
        cell:ClearAllPoints();cell:SetPoint('TOPLEFT',box,'TOPLEFT',(i-1)*cw,0)
        cell:SetAlpha(type(s.opacity)=='number' and s.opacity or 1)
        local f,icon,rail,edge=cell.fill,cell.icon,cell.rail,cell.back
        f:ClearAllPoints();f:SetPoint('TOP',cell,'TOP',0,0);f:SetSize(w,h)
        edge:ClearAllPoints();edge:SetPoint('TOPLEFT',f,'TOPLEFT',-px,px);edge:SetPoint('BOTTOMRIGHT',f,'BOTTOMRIGHT',px,-px)
        edge:SetColorTexture(br,bgc,bb,1);edge:SetShown(px>0 and shape~='horizontal' and shape~='vertical')
        rail:SetAllPoints(f);rail:SetColorTexture(back.r or .12,back.g or .14,back.b or .16,type(back.a)=='number' and back.a or .9)
        rail:SetShown(shape=='horizontal' or shape=='vertical')
        if shape=='icon' then
            -- The fill frames the icon in the state color, as on the real indicator.
            f:SetTexture('Interface\\Buttons\\WHITE8X8')
            icon:ClearAllPoints();icon:SetPoint('TOPLEFT',f,'TOPLEFT',2,-2);icon:SetPoint('BOTTOMRIGHT',f,'BOTTOMRIGHT',-2,2)
            local z=type(s.iconZoom)=='number' and s.iconZoom or .08
            icon:SetTexCoord(z,1-z,z,1-z);icon:SetTexture(IconTexture(s.iconSource));icon:Show()
        else
            f:SetTexture(Texture(shape=='block' and 'flat' or s.style,s.texture));icon:Hide()
        end
        f:SetVertexColor(c[1],c[2],c[3],1)
        NS.ApplyEllesmereIndicatorText(cell.text,s.fontSize or 11,s.textOutline);TextShadow(cell.text,s.textShadow)
        cell.text:ClearAllPoints();cell.text:SetPoint('TOP',f,'BOTTOM',0,-4)
        cell.text:SetText(item[2]);cell.text:SetTextColor(c[1],c[2],c[3],1);cell.text:Show()
        cell:Show()
        if owner then NS.PreviewHit(owner,cell,item[1]) end
    end
    for i=#list+1,#box.cells do box.cells[i]:Hide() end
    if owner then NS.PreviewPaintEnd(owner) end
    local width,height=#list*cw,h+22
    box:SetSize(width,height)
    local fit=math.min(1,(box._width-60)/math.max(1,width))
    box:SetScale(fit)
    -- Top-anchored 12 px down (where centring put it), so a hint line under the header never overlaps it (G-NEW-7 5.5).
    box:ClearAllPoints();box:SetPoint('TOP',box:GetParent(),'TOP',0,-12/fit)
    return math.floor(height*fit+24.5)
end
NS.RepaintEllesmereRangePreview=function() if rangePreview then PaintRangePreview() end end
function NS.BuildEllesmereRangePreview(header,width)
    if (type(EUI.IsSearchPrebuild)=='function' and EUI.IsSearchPrebuild()) or type(header)~='table' then return 0 end
    -- One sample at a time: hide the last build on a header Ellesmere may hand us again.
    if rangePreview and rangePreview.Hide then rangePreview:Hide() end
    local box=CreateFrame('Frame',nil,header)
    box._width=type(width)=='number' and width>100 and width or 600
    box.cells={}
    rangePreview=box
    -- A band's samples lead to their Show In rows, then its master.
    if band then for _,item in ipairs(band.items) do PREVIEW_MAP[item.key]=PREVIEW_MAP[item.key] or {'RANGE INDICATOR','Show In '..item.name,band.master.text} end end
    previewOwner=NS.PreviewOwner and NS.PreviewOwner('range','states',PREVIEW_MAP) or nil
    box:SetPoint('TOP',header,'TOP',0,-12)
    return PaintRangePreview() or 0
end
-- Pixel geometry depends on the scale (review R9): repaint everything. Through the kit's event hub
-- (Bootstrap.lua; absent only in some mocked worlds).
if NS.On then
NS.On('UI_SCALE_CHANGED','rangeLayout',function() revision=revision+1;ApplyRange() end)
NS.On('PLAYER_LOGIN','rangeLayout',function()
    NS.Off('PLAYER_LOGIN','rangeLayout')
    -- The live header of Resource Bars > Range (RefinementOptions loads last).
    if NS.RegisterEllesmerePagePreview then NS.RegisterEllesmerePagePreview('resourcebars','Range',NS.BuildEllesmereRangePreview) end
end)
end
