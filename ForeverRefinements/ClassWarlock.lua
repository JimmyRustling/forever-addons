if EUI_CLIENT_BLOCKED then return end
-- Warlock only (F8.WLK3, scopes/WLK-NEW-3-drain-soul-shard-mark.md; AGENTS.md P8: "class specific files should
-- be class specific"). Drain Soul Mark: a second line on the hostile target's health bar at a chosen percent
-- (25% by default) while you know Drain Soul and, by default, your Soul Shards are below Class Supplies' Low Soul
-- Shards Below, so you start the channel in time for the kill to land inside it (a kill under Drain Soul always
-- gives a shard on Forever). Drawn by the Core target mark painter (UnitRefinements.lua,
-- NS.RegisterEllesmereTargetMark) in its own pass, so it never waits on the Execute Mark (WLK3R-2); its own look
-- cog, glow row and color token (WLK3R-1), its own Reset. Secret safe: health is never read (the line sits at a
-- share of the bar's width; its glow is clipped to the fill's edge by the client). Off: no event, no texture,
-- the unit sweep not kept awake by it. Also the Demon Health Cue (WLK-NEW-5, below). Other classes load nothing.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='WARLOCK' then return end
end

-------------------------------------------------------------------------------
-- Demon Health Cue (WLK-NEW-5, scopes/WLK-NEW-5-demon-health-cue.md, ROADMAP F8.WLK5): the warlock's half of the Pet Health
-- Cue (engine and options: CorePetHealthCue.lua; built E2, unverified: probes P-H57-2 on a warlock and the kit's Health
-- Funnel channel read). While the demon is at or below the Health Funnel point a pulsing edge shows on Ellesmere's pet
-- frame (and an optional Center Mark); the demon's health is secret, so the engine hands the client's curve result straight
-- to SetAlpha. Health Funnel (755 is rank 1; later ranks are matched by name, never by id) is known by any rank; the
-- cue is quiet while you channel it. The warlock has no range part. Nothing is created or subscribed while the mode is None.
-- The two probes each have one switch the answer flips (Probe below); both outcomes are built.
-------------------------------------------------------------------------------
local PC,W=NS.PetHealthCue,NS.EllesmereWarnings
local K=type(W)=='table' and W.kit
if type(PC)=='table' and type(PC.Register)=='function' and type(K)=='table' then
    local FUNNEL=755
    -- route: P-H57-2 on a warlock (does SetAlpha(UnitHealthPercent('pet', true, curve)) draw the demon's edge, and
    --   only below the point?).  nil = not answered yet (shipped): the engine route runs as for the hunter, and any read it
    --   cannot make hides the cue;  true = ok, the same;  false = it does not: the secret route is off, so the cue shows
    --   only while the demon's health reads as a plain number and is hidden when it is secret.
    -- channel: the kit's Health Funnel channel read (UnitChannelInfo('player') beside Mend).  nil = not answered yet
    --   (shipped): the channel is read and an unreadable one counts as "not channelling" (the cue stays; the demon is
    --   still low, so it never says anything untrue);  true = plain, the same;  false = unreadable in combat: it is not read.
    local Probe={route=nil,channel=nil}
    local function FunnelName()
        local name=K.Read(C_Spell and C_Spell.GetSpellName,FUNNEL)
        if type(name)=='string' and name~='' then return name end
    end
    -- Known by any rank: rank 1 by id, then the rank last found, then the highest learned rank by name (as the Mend Pet
    -- check does). A refusal is remembered for two seconds so a warlock without the spell makes no spell-info table per
    -- health event.
    local rankSeen,lastLook,lastKnown
    local function Known()
        local fn=C_SpellBook and C_SpellBook.IsSpellKnown
        if type(fn)~='function' then return false end
        if K.Read(fn,FUNNEL)==true or (rankSeen and K.Read(fn,rankSeen)==true) then return true end
        local now=K.Read(GetTime)
        if lastLook and K.Number(now) and now>=lastLook and now-lastLook<2 then return lastKnown end
        local name=FunnelName()
        local info=name and K.Read(C_Spell and C_Spell.GetSpellInfo,name)
        local id=type(info)=='table' and NS.SafeNumber(info.spellID)
        lastKnown=false
        if id and id~=FUNNEL and K.Read(fn,id)==true then rankSeen=id;lastKnown=true end
        lastLook=K.Number(now) and now or nil
        return lastKnown
    end
    -- True while you channel Health Funnel (by name); false when you do not, or the channel cannot be read.
    local function Quiet()
        if Probe.channel==false then return false end
        local name,_,_,read=K.Read(UnitChannelInfo,'player')
        if not read then return false end
        local own=FunnelName()
        return own~=nil and name==own
    end
    PC.Register({
        Class=function() return select(2,K.Read(UnitClass,'player'))=='WARLOCK' end,
        Known=Known,
        Quiet=Quiet,
        Away=function() return K.AwayFor('act') end,
        Name=FunnelName,
        Engine=function() return Probe.route~=false end,
        title='Demon Health Cue',
        thresholdLabel='Health Funnel At',
        thresholdTip='The demon health, in percent, at or below which the cue shows.',
        masterTip='Shows on the element that your demon is at or below the Health Funnel point (a pulsing edge on the pet frame, a filled center mark). Quiet while you channel Health Funnel. Works once you know Health Funnel.',
        resetTip='Restores the Health Funnel point and the cue\'s pulse, glow, sizes, opacities and color. Which cue shows and the center mark\'s place stay as they are.',
    })
    PC.Probe=Probe
end

-- Drain Soul Mark needs the Core target mark painter (UnitRefinements.lua).
if not NS.RegisterEllesmereTargetMark then return end
local NAME='Drain Soul Mark'
local TOKEN='drainSoulMark'
local KEY='drainSoulMark'
-- Drain Soul 1120 (L10; 8288 L24, 8289 L38, 11675 L52; client tables 1.60.1.70291, reference use), known by any
-- rank through its name. Soul Shard 6265.
local DRAIN_SOUL=1120
local SHARD=6265
local DEFAULTS={enabled=false,pct=25,lowOnly=true,width=2,outline=1,height=100,opacity=1}
local LIMITS={pct={10,50,5},width={1,8,1},outline={0,4,1},height={10,100,5},opacity={.1,1}}

local function Validate(t)
    for k,v in pairs(DEFAULTS) do
        local x=rawget(t,k)
        if x~=nil then
            local bad
            if type(v)=='boolean' then bad=NS.IsSecret(x) or type(x)~='boolean'
            else
                local l=LIMITS[k]
                bad=NS.IsSecret(x) or type(x)~='number' or x~=x or x<l[1] or x>l[2] or (l[3] and x%l[3]~=0)
            end
            if bad then t[k]=nil end
        end
    end
    -- Glow: None until a style is picked; set once, so a chosen Match Action Bars sticks (as the Execute Mark).
    if rawget(t,'glowType')==nil then t.glowMatch=false;t.glowType=0 end
end
-- Reading never creates the profile table (zero cost while off); create=true for a setter or a glow row.
local NONE={glowMatch=false,glowType=0}
setmetatable(NONE,{__index=DEFAULTS})
local function Settings(create)
    if not create then
        local db=_G.FHKEllesmereDB
        if type(db)~='table' or type(db.drainSoulMark)~='table' then return NONE end
    end
    return NS.Settings(KEY,DEFAULTS,Validate)
end
local shipped
do
    local c=NS.Colours and NS.Colours[TOKEN]
    shipped=type(c)=='table' and {c[1],c[2],c[3]} or {.53,.53,.93}
end
local function Token()
    local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
    local own=type(saved)=='table' and saved[TOKEN]
    if type(own)=='table' and NS.SafeNumber(own[1]) and NS.SafeNumber(own[2]) and NS.SafeNumber(own[3]) then return own end
    return shipped
end

-- Cached reads, refreshed only by the events below (subscribed only while the mark is on).
local known,shards=nil,nil -- nil: not read yet / unknown
local function KnownID(id) return NS.SafeTrue(C_SpellBook and C_SpellBook.IsSpellKnown,id) end
local function ReadKnown()
    if KnownID(DRAIN_SOUL) then return true end
    local name=NS.SafeRead(C_Spell and C_Spell.GetSpellName,DRAIN_SOUL)
    local info=type(name)=='string' and NS.SafeRead(C_Spell and C_Spell.GetSpellInfo,name)
    local id=type(info)=='table' and NS.SafeNumber(info.spellID)
    return id~=nil and id~=DRAIN_SOUL and KnownID(id) or false
end
local function ReadShards()
    local n=NS.SafeNumber((NS.SafeRead(C_Item and C_Item.GetItemCount,SHARD)))
    return n and n>=0 and n or nil
end
-- Low Soul Shards Below as Class Supplies saved it (ClassStock.lua DEFAULTS shardLow 3, LIMITS 0-32), read
-- as it is (F8.RR-04, readiness F1-B7b SAFE RS-06): never through Class Supplies' settings pass, which
-- creates and refills FHKEllesmereDB.classStock and ran on every paint, for a feature that may be off.
local function ShardLow()
    local db=_G.FHKEllesmereDB
    local stock=type(db)=='table' and db.classStock
    local v=type(stock)=='table' and NS.SafeNumber(stock.shardLow)
    return v and v>=0 and v<=32 and v or 3
end
-- Low: Class Supplies' Low Soul Shards Below (no shard left always counts). An unreadable count is unknown:
-- no line (never a guess).
local function Low()
    if shards==nil then return false end
    return shards==0 or shards<ShardLow()
end
local function Enabled() return Settings().enabled==true end
-- The unit sweep is kept awake only while the line can show now (F8.RR-04, readiness F1-B7b PERF RP-B7b-02):
-- on, Drain Soul known, the shards rule met and a hostile target. Each change of that answer (a bag, spell or
-- target event, all subscribed only while the mark is on) resyncs the unit refinements once.
local awake=false
local function Awake(on)
    if not (on and known==true) then return false end
    if Settings().lowOnly==true and not Low() then return false end
    return NS.SafeTrue(_G.UnitCanAttack,'player','target')
end
local function Refresh()
    local a=Awake(Enabled())
    if a==awake then return end
    awake=a
    if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end
end
local function OnBags() shards=ReadShards();Refresh() end
-- Learning Drain Soul wakes the unit sweep (Active): resync only when the answer changed.
local function OnSpells()
    local k=ReadKnown()
    if k==known then return end
    known=k
    awake=Awake(Enabled())
    if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end
end
local watching=false
local function Watch(on)
    on=on==true
    if on==watching then return end
    watching=on
    if on then
        NS.On('BAG_UPDATE_DELAYED',KEY,OnBags)
        NS.On('SPELLS_CHANGED',KEY,OnSpells)
        NS.On('PLAYER_ENTERING_WORLD',KEY,OnSpells)
        NS.On('PLAYER_TARGET_CHANGED',KEY,Refresh)
        known,shards=ReadKnown(),ReadShards()
    else
        NS.OffAll(KEY)
        known,shards,awake=nil,nil,false
    end
end
local function Active()
    local on=Enabled()
    Watch(on)
    awake=Awake(on)
    return awake
end
local function Wanted()
    -- RS-01 (F1-B7b): start the spell watch here too, so the mark works when another unit-frame feature keeps the
    -- sweep running and the Active() branch is skipped. Watch returns at once when nothing changed.
    local on=Enabled()
    Watch(on)
    if not (on and known==true) then return false end
    return Settings().lowOnly~=true or Low()
end

NS.DrainSoulMark={Settings=Settings,Token=Token,Low=Low,
    State=function() return {enabled=Enabled(),watching=watching,known=known,shards=shards,low=Low(),wanted=Wanted()} end}

-- Unit Frames > COLOR AND TEXT REFINEMENTS, under the Execute Mark: Drain Soul Mark; Drain Soul Mark Glow. Returns
-- its look reset for the section's one Reset (RU-B12-01).
local function Rows(Row)
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        Row({type='label',text=NAME},{type='label',text=NAME..' Glow'})
        return
    end
    local function Off() return not Enabled() end
    local function Sync()
        if NS.SyncEllesmereUnitRefinements then NS.SyncEllesmereUnitRefinements() end
        if NS.RepaintEllesmereFramePreview then NS.RepaintEllesmereFramePreview() end
    end
    local function Put(k,v) Settings(true)[k]=v;Sync() end
    local function Slider(label,k,tip,scale)
        local l=LIMITS[k];scale=scale or 1
        local step=l[3] or .05
        return {type='slider',label=label,min=l[1]*scale,max=l[2]*scale,step=step*scale,tooltip=tip,
            get=function() return math.floor(Settings()[k]*scale+.5) end,
            set=function(v)
                v=NS.SafeNumber(v)
                if not v then return end
                v=v/scale
                if v<l[1] or v>l[2] then return end
                if l[3] then v=math.floor(v/l[3]+.5)*l[3] end
                Put(k,v)
            end}
    end
    local master={type='toggle',text=NAME,
        tooltip='A line on your hostile target\'s health bar at the health to start Drain Soul, so the kill lands inside the channel and gives a Soul Shard. Shows once you know Drain Soul and, by default, while your shards are below Class Supplies\' Low Soul Shards Below.',
        getValue=function() return Enabled() end,setValue=function(v) Put('enabled',v==true) end}
    local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(TOKEN,NAME..' Color')
    if sw then
        local set=sw.setValue
        sw.getValue=function() local c=Token();return c[1],c[2],c[3],1 end
        sw.setValue=function(...) set(...);Sync() end
        sw.disabled=Off;sw.disabledTooltip=NAME
        master.swatches={sw}
    end
    master.cog={title=NAME,disabled=Off,disabledTooltip=NAME,rows={
        Slider('Health %','pct','The target health, as a share of its bar, where the line sits.'),
        {type='toggle',label='Only While Shards Are Low',tooltip='Shows the line only while your Soul Shards are below Low Soul Shards Below (Class Supplies). Off: always.',
            get=function() return Settings().lowOnly==true end,set=function(v) Put('lowOnly',v==true) end},
        Slider('Thickness','width','Width of the line in pixels.'),
        Slider('Outline Size','outline','Black outline on each side of the line in pixels; 0 hides it.'),
        Slider('Line Height %','height','Height of the line as a share of the health bar; 100 is the full bar.'),
        Slider('Opacity %','opacity','Opacity of the line and its outline.',100)}}
    master.preview={tip='Preview the '..NAME..' on your player and target frames',duration=4,disabled=Off,disabledTooltip=NAME,
        show=function() if NS.PreviewEllesmereFrameOverlay then NS.PreviewEllesmereFrameOverlay('drainSoul',true) end end,
        hide=function() if NS.PreviewEllesmereFrameOverlay then NS.PreviewEllesmereFrameOverlay('drainSoul',false) end end}
    Row(master,blank)
    local glow=NS.EllesmereGlowRow and NS.EllesmereGlowRow(NAME,function() return Settings(true) end,Sync,{prefix='glow',host='bar',disabled=Off,why=NAME,
        tooltip='A glow on the line while the target\'s health bar is at or below it (read from the bar itself, so it works in combat). None by default; Match Action Bars follows the Ellesmere action bars proc glow.'})
    if glow then Row(glow,blank) end
    -- The health, shards rule, size, color, opacity and glow back; whether it is on stays as it is.
    return function()
        local s=Settings(true)
        local on=s.enabled
        for k in pairs(s) do s[k]=nil end
        s.enabled=on
        local saved=type(_G.FHKEllesmereDB)=='table' and _G.FHKEllesmereDB.hunterColors
        if type(saved)=='table' then saved[TOKEN]=nil end
        if NS.InvalidateSettings then NS.InvalidateSettings(KEY) end
        Sync()
    end
end

NS.RegisterEllesmereTargetMark({key='drainSoul',label=NAME,
    Settings=function() return Settings() end,Colour=Token,Pct=function() return Settings().pct end,
    Active=Active,Wanted=Wanted,Enabled=Enabled,Row=Rows})
