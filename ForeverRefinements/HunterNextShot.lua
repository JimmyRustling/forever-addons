if EUI_CLIENT_BLOCKED then return end
-- Next Shot Advisor, phase 1 (hunter: G-NEW-22, scopes/G-NEW-22-hunter-next-cast.md with the lead's G22R-1..12,
-- ROADMAP F7.G22). Lights the hunter button to press next on Ellesmere's action bars (the shared glow path,
-- ActionButtons.lua, priority 40 under the reactive, class and pet glows) and, if chosen, one centre icon.
-- Phase 1: the opener (Hunter's Mark first on a new target, the aspect the Aspect Element advises, send the pet:
-- centre icon only) and the ranged priority: Summon Hawk (fewer than 2 of your hawks out) or Arcane Shot, with
-- Serpent Sting (when it pays) ahead of them only when its rate is higher, else in a GCD while their shared
-- cooldown runs (G22AR-4), then Aimed Shot or Multi-Shot only when the cast fits before the next Auto Shot.
-- Nothing lit means Auto Shot is doing the work. Melee weave (phase 2), the Multi-Target count and the low
-- health layer (phase 3) are not built.
-- Amendment A, part A-1 (F7.G22A; the scope's Amendment A with G22AR-1..19 binding), each row off by default:
--   Melee Mode Off / In Melee (A3.3 decision table with the Melee Mode axis, G22AR-1): in melee range (the range
--   backend's swing range or Ellesmere's 5 yd rung, never a melee spell's own range check, G22A-13) the melee
--   pick: Raptor Strike on the next swing (not while queued, C_Spell.IsCurrentSpell, G22AR-14), Intimidation
--   with the mob on you (or unknown), Lacerate on longer fights, Summon Hawk with a free slot; in the dead
--   zone Summon Hawk, else Intimidation with the mob on you. No step-in, dart or back-out (Dart In and its
--   value test are part A-2; Kiting is parked, G22AR-9). Unknown aggro counts as "on you" (A20 q3).
--   Proc Queue (A5, G22AR-2): Mongoose Bite and Counterattack take the front in melee only after a usability
--   edge in combat (false with enough mana, then true); a mana recovery is no edge (B7R-06).
--   Threat Guard (A4, G22AR-5/-13): with your pet tanking and you not, at 80 % scaled threat or more, or with
--   an unreadable threat read, Aimed Shot and Multi-Shot stay unlit; instants stay. Nothing against players.
--   Expected Damage (A7.1, G22AR-10/-11): a bar under the centre icon from the s4.4 rank tables (and the
--   weapon damage read out of combat), with a runner-up tick only where value decided the pick; repainted
--   only when the pick changes. Weave Margin (A2.3, step 1, G22AR-15): the Auto Shot window margin.
-- What it reads (s4.1-4.2; all documented, secret or missing values are unknown and the rule is skipped):
--   UNIT_SPELLCAST_SUCCEEDED spell ids (plain in combat, P22-2) for your own Mark, Sting and hawk casts (every
--   rank; an id outside the rank lists through its base spell, or for Summon Hawk its client name: F4.BUG-HAWKID);
--   each spell's real-cooldown state cached from SPELL_UPDATE_COOLDOWN only (G22R-2: isActive with isOnGCD,
--   which the docs trust only inside that event): a spell held only by the global cooldown counts as ready,
--   so the pick stays lit through the GCD; C_Spell.IsSpellUsable (mana) and IsSpellInRange (P22-5);
--   UnitGUID('target') to key your own Mark and Sting per target (plain on an NPC in combat, P22-4; secret:
--   one record that becomes unknown after a target change in combat); the swing clocks for the Auto Shot
--   window. Target auras only out of combat. No mana, health or aura guess in combat.
-- F7.G22 fixes (Amendment B G22B-1, -2, -3, -5 with the review's G22BR-2, -4, -8): the cast window starts at the end
-- of your own GCD; a hawk gives way to Arcane Shot in a normal fight's known last seconds when it beats the dive
-- with your attack power; a seen Mark keeps its own expiry; the Mark aura is read on target and aura changes out of
-- combat (UNIT_AURA 'target' registered only then), not per evaluation.
-- Amendment B part B-1 (F7.G22B; the review G22BR-1..18 binding; A1 superseded for the centre icon only, G22B-10),
-- each new row off by default, on the centre icon only (the button highlight stays on the one pick):
--   the queue strip (B2): the pick, then up to 2 smaller, dimmer forecast icons from the same rule function as the
--   pick (Ranged over a simulated view, G22BR-3), from plain data only (the cooldown cache with your own cast
--   stamps, your hawks and Sting, your GCD, the Auto Shot clock); an unknown cooldown end stops the forecast;
--   Show Auto Shot (B3): the next Auto Shot in time order with a sweep over a learned interval (G22BR-5), no
--   countdown numbers or end flash (G22BR-6), its edge in the Auto Shot Color while it aims or is late ("due");
--   instants sit before it, Aimed Shot and Multi-Shot only after it; with nothing to press it is the big icon;
--   the Mark check (B4, G22B-4 with G22BR-7): present, missing (lit) or uncertain (a grey half-size Mark in front,
--   never lit); uncertain only with a secret GUID, after a reload in combat, in a group, or with an unreadable aura;
--   the public default place (170, 0), growing right (G22B-9, G22BR-11); the CENTER ICON section (B6).
-- Stand-down (s3.3): quiet while Blizzard's assistant is available (C_AssistedCombat.IsAvailable) and its
-- highlight is on (C_CVar assistedCombatHighlight), which is when Ellesmere's Action Bars draw it.
-- Off: no event, no job, no swing clock use, no frame (the glow owner is a table entry holding no names).
-- Tier A/B only: our frames, the shared glow path, public Ellesmere calls. Hunters only (P8).
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS or not NS.RegisterEllesmereButtonGlow then return end
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='HUNTER' then return end
end
local X={};NS.NextShot=X
-- Amendment B part B-1 (the strip, the Auto slot, the CENTER ICON section) keeps its names in one table, so the
-- main chunk stays inside Lua 5.1's 200 locals.
local Q={};X.Q=Q

local KEY='nextShot'                    -- profile key (Profiles.lua PROFILE_KEYS) and event hub key
local LEARNED='nextShotLearned'         -- per character (NS.EllesmereCharacterKeys): average fight length
local GLOW='hunterNextShot'
local TOKEN='nextShot'                  -- saved in hunterColors (the highlight tint)
local ICON_KEY='FHKEllesmereNextShotIcon' -- Unlock Mode element
local RANGE_JOB='nextShot.range'
local DISPLAYS={button='Button Highlight',icon='Center Icon',both='Both'}
local DISPLAY_ORDER={'button','icon','both'}
local STINGS={long='Long Fights Only',always='Always',never='Never'}
local STING_ORDER={'long','always','never'}
local HAWKS={free='When A Slot Is Free',never='Never'}
local HAWK_ORDER={'free','never'}
-- Melee Mode: Dart In While Pet Tanks is absent until part A-2 builds its value test (as the scope's phase rows,
-- s5: "absent (not greyed) until built"). Expected Damage: None / Bar / Bar and Number.
local MELEES={off='Off',melee='In Melee'}
local MELEE_ORDER={'off','melee'}
local EXPECTS={none='None',bar='Bar',number='Bar and Number'}
local EXPECT_ORDER={'none','bar','number'}
-- Off for every player (P4). Under the off master the look and rule choices take the scope's defaults (s5).
-- Amendment A rows (melee, guard, procs, expected) default off; margin 200 ms is phase 1's 0.2 s.
-- Amendment B (B6): Queue Length 1 (Off) / 2 / 3, Queue Size (% of Icon Size), Queue Opacity, Growth, Show Auto Shot.
Q.QUEUES,Q.QUEUE_ORDER={[1]='Off',[2]='2',[3]='3'},{1,2,3}
Q.GROWS,Q.GROW_ORDER={right='Right',left='Left'},{'right','left'}
local DEFAULTS={enabled=false,display='button',style='assisted',sting='long',hawk='free',opener=true,
    alpha=1,size=40,iconAlpha=1,labels=false,melee='off',guard=false,procs=false,expected='none',margin=200,barHeight=4,
    queue=1,queueScale=70,queueAlpha=.7,grow='right',auto=false}
local LIMITS={alpha={0,1},size={24,64},iconAlpha={0,1},margin={0,500},barHeight={2,12},queueScale={50,100},queueAlpha={0,1}}
local CHOICES={display=DISPLAYS,sting=STINGS,hawk=HAWKS,style={assisted=true,glow=true},melee=MELEES,expected=EXPECTS,
    queue={[1]=true,[2]=true,[3]=true},grow=Q.GROWS}
-- Each section's own keys (its own Reset, G22BR-12). NEXT SHOT also drops its glow keys and the highlight color;
-- CENTER ICON also the icon place and the Auto Shot Color.
local MELEE_KEYS={melee=true,guard=true}
X.KEYS={next={display=true,style=true,sting=true,hawk=true,opener=true,alpha=true,procs=true,margin=true},
    icon={size=true,iconAlpha=true,labels=true,queue=true,queueScale=true,queueAlpha=true,grow=true,auto=true,
        expected=true,barHeight=true},
    melee=MELEE_KEYS}
-- G22B-9 / G22BR-11 (Amendment B, B5): CENTER (170, 0), growing right. Clear of Ellesmere 9.4.1's default unit
-- frames (all at y -152.5 or lower, EllesmereUIUnitFrames.lua:1307-1315: target 317,-201, targettarget 383,-152.5),
-- its centre bars (cast bar 0,-54 and below, EllesmereUIResourceBars.lua:1405-1572), its default party column on the
-- left (EUI_RaidFrames_Lifecycle.lua:96-99, x 400 from LEFT, 125 wide) and its Healer Mana spot (320, 0,
-- EUI_RaidFrames_Extras.lua:80): at Queue Length 3 with the Auto slot the strip reaches about x 286.
local ICON_SPOT={point='CENTER',relPoint='CENTER',x=170,y=0}
local POINTS={CENTER=true,TOP=true,BOTTOM=true,LEFT=true,RIGHT=true,TOPLEFT=true,TOPRIGHT=true,BOTTOMLEFT=true,BOTTOMRIGHT=true}

local function Validate(t)
    for k,r in pairs(LIMITS) do
        local v=rawget(t,k)
        if v~=nil and (NS.IsSecret(v) or type(v)~='number' or v~=v or v<r[1] or v>r[2]) then t[k]=nil end
    end
    for k,set in pairs(CHOICES) do local v=rawget(t,k);if v~=nil and not set[v] then t[k]=nil end end
    for _,k in ipairs({'enabled','opener','labels','guard','procs','auto'}) do local v=rawget(t,k);if v~=nil and type(v)~='boolean' then t[k]=nil end end
    local p=rawget(t,'point')
    if p~=nil and not (POINTS[p] and POINTS[rawget(t,'relPoint')] and NS.SafeNumber(rawget(t,'x')) and NS.SafeNumber(rawget(t,'y'))) then
        t.point,t.relPoint,t.x,t.y=nil,nil,nil,nil
    end
end
local function Settings() return NS.Settings(KEY,DEFAULTS,Validate) end
X.Settings,X.DEFAULTS=Settings,DEFAULTS
local function On() return Settings().enabled==true end
local function ButtonPart() local d=Settings().display;return d=='button' or d=='both' end
local function IconPart() local d=Settings().display;return d=='icon' or d=='both' end
local function MeleeOn() return Settings().melee=='melee' end
local function ProcsOn() return MeleeOn() and Settings().procs==true end
local function ValueOn() return IconPart() and Settings().expected~='none' end
-- G-NEW-33 2.1 (G33R-1, -5): Show Auto Shot stands down while another home draws the Auto Shot clock (Hunter
-- Swing States on the Ranged row, or Cursor Swing Rings with the Auto Shot ring; SwingCursor.lua
-- NS.EllesmereAutoShotHome names it). The saved choice stays; this one effective value feeds every Auto use.
function Q.AutoHome() local f=NS.EllesmereAutoShotHome;return f and f() or nil end
function Q.AutoEff(s) return s.auto==true and Q.AutoHome()==nil end
-- The strip (B2/B3): Queue Length above Off or Show Auto Shot on, with the centre icon. Off: the A-1 single icon.
function Q.StripOn() local s=Settings();return IconPart() and (s.queue>1 or Q.AutoEff(s)) end
function Q.AutoOn() return IconPart() and Q.AutoEff(Settings()) end
-- G-NEW-33 2.4 (G33R-6): the Hunter's Mark Cue (HunterCues.lua) goes quiet while the advisor and its centre icon are on.
function X.MarkHome() return On() and IconPart() end

-- Safe reads: pcall at the API boundary, a secret result is nil (unknown).
local function Read(fn,...)
    if type(fn)~='function' then return nil end
    local ok,a,b=pcall(fn,...)
    if not ok then return nil end
    if NS.IsSecret(a) then a=nil end
    if NS.IsSecret(b) then b=nil end
    return a,b
end
local function Number(v) return NS.SafeNumber(v)~=nil end
local function Now() local t=Read(GetTime);return Number(t) and t or 0 end
local function SpellName(id) return NS.SafeString(Read(C_Spell and C_Spell.GetSpellName,id)) end
local function SpellTexture(id)
    local t=Read(C_Spell and C_Spell.GetSpellTexture,id)
    return (type(t)=='number' or type(t)=='string') and t or nil
end
local function Known(id) return Read(C_SpellBook and C_SpellBook.IsSpellKnown,id)==true end

-------------------------------------------------------------------------------
-- Spells (client tables at 70291, coverage/class-mechanics-70291.json; s4.4): rank ids, values and mana.
-------------------------------------------------------------------------------
local RANKS={
    mark={1130,14323,14324,14325},
    sting={1978,13549,13550,13551,13552,13553,13554,13555,25295},
    arcane={3044,14281,14282,14283,14284,14285,14286,14287},
    hawk={1293241,1293525,1293526,1293527},
    multi={2643},
    aimed={19434,20900,20901,20902,20903,20904},
    -- Melee Mode (A3.4) and Proc Queue (A5): resolved only while Melee Mode is on (otherwise no rank, no read).
    raptor={2973,14260,14261,14262,14263,14264,14265,14266},   -- next swing, 6 s, gcdMs 0
    mongoose={1495,14269,14270,14271},                          -- GCD instant, 5 s, reactive (dodge)
    counter={19306,1242634,20909,20910},                        -- GCD instant, 5 s, reactive (parry; talent)
    lacerate={24118,24119,24120,1299332},                       -- 21 s bleed, 7 ticks
    intim={19577},                                              -- 60 s, pet stun (talent)
}
local ORDER={'mark','sting','arcane','hawk','multi','aimed','raptor','mongoose','counter','lacerate','intim'}
local MELEE={raptor=true,mongoose=true,counter=true,lacerate=true,intim=true}
local PROCS={'mongoose','counter'}
local STING_TICK={2,6,12,22,34,48,64,83,111}       -- per 3 s tick, 5 ticks
local STING_MANA={15,30,50,80,115,150,190,230,250}
local ARCANE_DMG={20,26,39,65,94,134,170,217}
local ARCANE_MANA={25,35,50,80,105,135,160,190}
-- Expected Damage (A7.1) values from the client tables (s4.4): the hawk's dive, the Aimed Shot and Raptor Strike
-- bonuses on weapon damage, the Lacerate tick (x7). Mongoose Bite and Counterattack use normalized weapon damage,
-- which no readable value gives: unknown, no bar.
local HAWK_DIVE={32,47,85,108}
local AIMED_BONUS={20,34,55,89,125,166}
local RAPTOR_BONUS={5,11,21,30,35,40,55,70}
local LACERATE_TICK={17,28,40,58}
local SHARED={arcane='hawk',hawk='arcane',multi='aimed',aimed='multi'} -- categories 1173 and 2
local COOLDOWN=6        -- Arcane Shot, Summon Hawk, Multi-Shot, Aimed Shot (own-cast estimate, re-read at its end)
-- Own-cast cooldown estimates (client tables), re-read from the spell at their end.
local CD={arcane=COOLDOWN,hawk=COOLDOWN,multi=COOLDOWN,aimed=COOLDOWN,raptor=6,mongoose=5,counter=5,intim=60}
local STING_TIME,HAWK_TIME,MARK_TIME,LACERATE_TIME=15,18,120,21
local CAST={multi=.5,aimed=2}
local GCD=1.5           -- the global cooldown of your own casts (G22B-1)
-- G22B-1 / G22BR-4: own casts with no GCD (gcdMs 0 in class-mechanics-70291.json; Auto Shot 75 and the melee Attack
-- 6603 are auto-repeat). Every other own cast starts a GCD.
local NO_GCD={[75]=true,[6603]=true,[3045]=true,[5384]=true,[19574]=true,[19263]=true}
for _,id in ipairs(RANKS.raptor) do NO_GCD[id]=true end
local MARK_WORTH=9      -- a Mark on a normal mob pays when the fight has this many seconds left
-- G22B-2 / G22BR-2 (s4.4 "the target is expected to live long enough for the assault"): in a normal fight's known
-- last 6 s a hawk lands little beyond its dive (its table value plus 5 % of ranged attack power).
local HAWK_WORTH,HAWK_AP=6,.05
local LACERATE_WORTH=9  -- Lacerate pays when the fight has three of its 3 s ticks left (or an elite)
local PRIOR_FIGHT=20    -- the average fight before the first one is learned (s)
local BY_ID={}
for key,list in pairs(RANKS) do for _,id in ipairs(list) do BY_ID[id]=key end end
local rank,ids,names,textures={}, {}, {}, {}
local aspectNames,aspectTextures={}, {}
Q.AUTO_ICON='Interface\\Icons\\Ability_Whirlwind' -- Auto Shot 75 (the strip's Auto slot)
Q.autoTex=Q.AUTO_ICON
function X.RefreshKnown()
    Q.autoTex=SpellTexture(75) or Q.AUTO_ICON
    local melee=MeleeOn()
    for _,key in ipairs(ORDER) do
        rank[key],ids[key],names[key],textures[key]=0,nil,nil,nil
        local list=RANKS[key]
        for i=#list,(MELEE[key] and not melee) and #list+1 or 1,-1 do -- Melee Mode off: no melee rank is read
            if Known(list[i]) then
                rank[key],ids[key]=i,list[i]
                names[key]=SpellName(list[i]);textures[key]=SpellTexture(list[i])
                break
            end
        end
        if not names[key] then ids[key]=nil;rank[key]=0 end
    end
    local L=NS.AspectLogic
    if L and type(L.SPELLS)=='table' then
        for k,id in pairs(L.SPELLS) do aspectNames[k]=SpellName(id);aspectTextures[k]=SpellTexture(id) end
    end
end
X.rank,X.ids=rank,ids

-------------------------------------------------------------------------------
-- State: cooldown cache, own casts, per-target records, hawks, the fight clock. No table per event.
-------------------------------------------------------------------------------
local cd,cdEnd={}, {}   -- key -> false (ready, or only the GCD), true (own cooldown); nil unknown
local gcdEnd            -- G22B-1: when the GCD of your last own cast ends (its timings are secret); nil unknown
local hawkAt={-1e9,-1e9} -- your last two Summon Hawk casts (none yet)
local RING=4
-- Per target: mark = when the Mark ends (G22B-3: the aura's own expiry, or your cast + 120 s; 0 = seen missing;
-- false = seen with an unreadable expiry, uncertain; nil = no record); sting and lacerate = your cast times.
local ring={}
for i=1,RING do ring[i]={guid=nil,mark=nil,sting=nil,lacerate=nil} end
local ringNext=1
local anon={mark=nil,sting=nil,lacerate=nil,unknown=false} -- the target's record while its GUID is secret
local combat,combatAt=false,nil
-- G22BR-7: the advisor went live in combat (a reload or a login in a fight): a target with no record is uncertain
-- until the fight ends.
Q.blind=false
-- uncertain: the Mark check is uncertain for this target (the grey marker); autoEdge: the Auto slot aims or is due;
-- stripPaints and sweeps count the strip's repaints and its SetCooldown calls (the tests).
local state={pick=nil,name=nil,step=nil,texture=nil,label=nil,standDown=false,evaluations=0,edgeAt=nil,
    runner=nil,value=nil,valuePaints=0,aspect=nil,uncertain=false,autoEdge=false,stripPaints=0,sweeps=0}
-- Amendment A reads (A3.1, A3.2, A4), refreshed on the range job and on target and threat changes, only while
-- Melee Mode or Threat Guard is on. zone: 'melee', 'close' (dead zone), 'shoot', nil (unknown); aggro: 'you',
-- 'pet', 'unknown'; hold: Threat Guard holds the cast-time shots.
local sense={zone=nil,aggro='unknown',hold=false,reads=0}
-- Proc Queue edges (G22AR-2): the last usability read, its insufficientPower, and the armed edge, per strike.
local procWas,procPower,procArmed={}, {}, {}
-- Weapon damage for Expected Damage: averages read out of combat only (the reads are stats-restricted in combat).
-- rap: ranged attack power for the hawk's dive (G22BR-2), read out of combat only; nil unknown.
local weapon={ranged=nil,melee=nil,rap=nil}
X.state,X.cd,X.ring,X.anon,X.hawkAt,X.sense,X.procArmed,X.weapon=state,cd,ring,anon,hawkAt,sense,procArmed,weapon

local function TargetGUID()
    if type(UnitGUID)~='function' then return nil,true end
    local ok,g=pcall(UnitGUID,'target')
    if not ok or NS.IsSecret(g) then return nil,true end
    return type(g)=='string' and g or nil,false
end
-- The current target's record: (record or nil, known). known=false: the GUID is secret and the records are
-- no longer trusted (a target change in combat). create adds a ring entry for a plain GUID.
local function Rec(create)
    local g,secret=TargetGUID()
    if g then
        for i=1,RING do if ring[i].guid==g then return ring[i],true end end
        if not create then return nil,true end
        local r=ring[ringNext];ringNext=ringNext%RING+1
        r.guid,r.mark,r.sting,r.lacerate=g,nil,nil,nil
        return r,true
    end
    if secret then if anon.unknown then return nil,false end;return anon,true end
    return nil,false
end
X.Rec=Rec
local function HawksAt(a,b,t)
    local n=0
    if t-a<HAWK_TIME then n=n+1 end
    if t-b<HAWK_TIME then n=n+1 end
    return n
end
X.Hawks=function(now) return HawksAt(hawkAt[1],hawkAt[2],now) end
local function Learned()
    local db=type(FHKEllesmereDB)=='table' and rawget(FHKEllesmereDB,LEARNED)
    return type(db)=='table' and db or nil
end
local function AverageFight()
    local db=Learned()
    local v=db and db.fight
    return Number(v) and v>0 and v or PRIOR_FIGHT
end
-- Seconds the fight is expected to last from now: the learned average less the time already fought; 0 once the
-- fight has outlasted the average (unknown, never negative: G22BR-2).
local function Remaining(now)
    local avg=AverageFight()
    if combat and combatAt then local r=avg-(now-combatAt);return r>0 and r or 0 end
    return avg
end
local BIG={elite=true,rareelite=true,worldboss=true}
local function Big() return BIG[Read(UnitClassification,'target')]==true end

-- Cooldowns (G22R-2). Inside SPELL_UPDATE_COOLDOWN: isActive and isOnGCD decide; anywhere else only a plain
-- isActive=false (ready) is taken, so an evaluation outside the event never mistakes the GCD for a cooldown.
local function ReadCooldown(key,inEvent)
    local id=ids[key]
    if not id then cd[key]=nil;return end
    local info=Read(C_Spell and C_Spell.GetSpellCooldown,id)
    if type(info)~='table' then cd[key]=nil;return end
    local active=info.isActive
    if NS.IsSecret(active) or type(active)~='boolean' then cd[key]=nil;return end
    if active==false then cd[key]=false;cdEnd[key]=nil;return end
    if not inEvent then return end
    local gcd=info.isOnGCD
    if NS.IsSecret(gcd) then cd[key]=nil
    elseif gcd==true then cd[key]=false;return true -- held by the GCD alone
    elseif gcd==false then cd[key]=true
    else cd[key]=nil end
end
X.ReadCooldown=ReadCooldown
local function ReadCooldowns(inEvent)
    local onGcd=false
    for _,key in ipairs(ORDER) do if ReadCooldown(key,inEvent) then onGcd=true end end
    return onGcd
end
-- RP-B9-01: SPELL_UPDATE_COOLDOWN names its spell (SpellBookDocumentation.lua:925-936: spellID, base or override;
-- baseSpellID for an override; nil = every cooldown). One of ours: that spell and its shared-cooldown partner
-- only. Another spell: no read. nil (or secret): every spell, at most once per frame (GetTime is one value per
-- frame). The reads stay inside the event (G22R-2). Allocates nothing.
local fullReadAt
local function OnCooldownEvent(spellID,baseID)
    if NS.IsSecret(spellID) then spellID=nil end
    if NS.IsSecret(baseID) then baseID=nil end
    if spellID==nil then
        local now=Now()
        if fullReadAt==now then return end
        fullReadAt=now
        -- G22BR-4, the second GCD source: a ready key held by the GCD in a nil-spell event, when no own-cast stamp
        -- is running (UNIT_SPELLCAST_SUCCEEDED is the primary one; P22-19 records which arrives first).
        if ReadCooldowns(true) and not (gcdEnd and gcdEnd>now) then gcdEnd=now+GCD end
        return
    end
    local key=BY_ID[spellID] or (baseID and BY_ID[baseID])
    if not key then return end
    ReadCooldown(key,true)
    local p=SHARED[key]
    if p then ReadCooldown(p,true) end
end
-- Usability and range (G22BR-9): inside an evaluation each key is read at most once and the answer is shared by the
-- pick and the forecast (reused tables and a generation stamp; read lazily, only what the rules ask for).
local memo={gen=0,on=false,ug={},u={},rg={},r={}}
local function Usable(key)
    if memo.on and memo.ug[key]==memo.gen then return memo.u[key] end
    local v=(Read(C_Spell and C_Spell.IsSpellUsable,ids[key]))==true
    if memo.on then memo.ug[key],memo.u[key]=memo.gen,v end
    return v
end
local function InRange(key)
    if memo.on and memo.rg[key]==memo.gen then return memo.r[key] end
    local v=Read(C_Spell and C_Spell.IsSpellInRange,ids[key],'target')==true
    if memo.on then memo.rg[key],memo.r[key]=memo.gen,v end
    return v
end
-- G22BR-3: the rules read one state view. LV (live): now, the cooldown cache, your hawks, the target's Sting record,
-- your GCD and the Auto Shot window (close = the next Auto Shot). SV (the forecast): a time ahead, each key's ready
-- time (at), the simulated hawks, Sting and GCD, and the window after the next Auto Shot (open .. close). Made once,
-- filled in place.
local LV={sim=false,t=0,h1=0,h2=0,sting=nil,stingKnown=true,gcd=nil,open=nil,close=nil}
local SV={sim=true,t=0,h1=0,h2=0,sting=nil,stingKnown=true,gcd=nil,open=nil,close=nil,at={}}
-- G22A-13: the range gate is the spell's own IsSpellInRange, right for the ranged shots only. A melee pick never
-- uses it (MeleeReady): Raptor Strike answers "in range" at 25-35 yd (B7R-02); melee picks are gated on the
-- melee zone (the swing range or the 5 yd rung) instead. Live: the cooldown cache; forecast: the key's ready time
-- (nil = unknown, never forecast).
local function Ready(V,key)
    if ids[key]==nil or MELEE[key] then return false end
    if V.sim then local r=V.at[key];if not r or r>V.t+1e-6 then return false end
    elseif cd[key]~=false then return false end
    return Usable(key) and InRange(key)
end
X.Ready=function(key) return Ready(LV,key) end
local function MeleeReady(key) return ids[key]~=nil and cd[key]==false and Usable(key) end
local function PetAlive() return Read(UnitExists,'pet')==true and Read(UnitIsDeadOrGhost,'pet')==false end

-- Out of combat the target's auras are plain (B6-17): any hunter's Mark counts (never overwrite a partner's).
-- Returns present (nil unknown) and, when present, its expirationTime: a secret, missing or 0 expiry is nil
-- (G22BR-8: P22-21, the expiry's plainness, is still open).
local function MarkAura()
    local get=C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if type(get)~='function' or not names.mark then return nil end
    local ok,v=pcall(get,'target',names.mark,'HARMFUL')
    if not ok or NS.IsSecret(v) then return nil end
    if v==nil then return false end
    local e=type(v)=='table' and NS.SafeNumber(v.expirationTime) or nil
    return true,(e and e>0) and e or nil
end

-------------------------------------------------------------------------------
-- The rules (s4.4 as amended by G22R-1, -7, -8, -9).
-------------------------------------------------------------------------------
-- The Mark pays: elites always, other mobs while the fight has MARK_WORTH seconds left.
function Q.MarkWorth(now) return ids.mark~=nil and (Big() or Remaining(now)>=MARK_WORTH) end
-- The Mark check (B4 with G22BR-7), from the record (G22B-5: the aura is read on target and aura changes out of
-- combat, ReadMark, not here): 'present', 'missing' (lit) or 'uncertain' (the grey marker, never lit).
-- No record: out of combat the aura could not be read: uncertain; in combat solo: missing (G22R-1 step 6, the
-- re-Mark on tab); with a secret GUID, after a reload in combat or in a group: uncertain. A seen Mark with an
-- unreadable expiry: uncertain. 0 or a passed expiry: missing. Your group (a partner may have marked it):
-- UnitInParty / UnitInRaid on 'player' (documented, UnitDocumentation.lua:1637, :1683); secret or missing: solo.
local function MarkState(now)
    local r,known=Rec(false)
    if not known then return 'uncertain' end
    local m=r and r.mark
    if m==nil then
        if not combat or r==anon or Q.blind then return 'uncertain' end
        if Read(_G.UnitInParty,'player')==true or Number(Read(_G.UnitInRaid,'player')) then return 'uncertain' end
        return 'missing'
    end
    if m==false then return 'uncertain' end
    if now>=m then return 'missing' end
    return 'present'
end
X.MarkState=MarkState
-- Serpent Sting pays (G22R-9): with your known ranks, a full Sting must out-damage one Arcane Shot and match it
-- per mana (rank 1 never does, G22S-3); then Long Fights Only asks for an elite target or a fight expected to
-- last past the ticks that beat one Arcane Shot. Assumes instant shots do not delay Auto Shot (P22-2 checks it).
local function StingWorth(now,mode)
    local r=rank.sting or 0
    if r==0 or mode=='never' then return false end
    local tick,need=STING_TICK[r],9
    local a=rank.arcane or 0
    if a>0 then
        if tick*5<ARCANE_DMG[a] or tick*5*ARCANE_MANA[a]<ARCANE_DMG[a]*STING_MANA[r] then return false end
        need=3*math.ceil(ARCANE_DMG[a]/tick)
    end
    if mode=='always' or Big() then return true end
    return Remaining(now)>=need
end
X.StingWorth=StingWorth
-- Order when Serpent Sting and the shared-cooldown shot are both ready (G22AR-4, lead sign-off 2026-10-12; this
-- supersedes s4.4's "Serpent Sting first on a fresh target" and the G22R-1 opener order after the Mark and aspect
-- steps): the higher rate goes first. The cooldown shot is worth its value over its 6 s cooldown (Summon Hawk is
-- counted at Arcane Shot's value, the least it is worth), the Sting its tick over the 3 s tick. A tie goes to the
-- cooldown shot. Sting first wins at levels 26-27, 34-35, 42-43 and 60 with the tables above. In integers:
-- tick/3 > dmg/6 is tick*6 > dmg*3. No Arcane Shot known: nothing to weigh, the Sting first (the s4.4 order).
local function StingFirst()
    local r,a=rank.sting or 0,rank.arcane or 0
    if r==0 then return false end
    return STING_TICK[r]*COOLDOWN>(a>0 and ARCANE_DMG[a] or 0)*3
end
X.StingFirst=StingFirst
X.STING_TICK,X.ARCANE_DMG=STING_TICK,ARCANE_DMG -- read by the tests (a tie needs a value the tables never hold)
local function StingStale(V)
    if not V.stingKnown then return false end
    local st=V.sting
    return not (st and V.t-st<STING_TIME)
end
local function StaleOn(field,time,now)
    local r,known=Rec(false)
    if not known then return false end
    return not (r and r[field] and now-r[field]<time)
end
-- The Auto Shot window (G22R-7, window only): a cast-time shot only while Auto Shot is on and the cast ends the
-- Weave Margin (default 200 ms, phase 1's 0.2 s) before the next Auto Shot. Aimed Shot (2 s) fits only with a
-- ranged speed above 2 s plus the margin. Latency is not added in A-1 (A2.3's GetNetStats part is A-2, P22-10).
local function WindowEnd(key)
    local auto=NS.GetAttackState and NS.GetAttackState()
    if auto~=true or not NS.GetWeaveCycle then return nil end
    local _,finish=NS.GetWeaveCycle()
    if not Number(finish) then return nil end
    return finish-CAST[key]-Settings().margin/1000
end
-- G22B-1: a pick lit during your GCD is pressed when it ends, so the cast starts at the later of now and the GCD's
-- end (dated from your own cast; unknown: now, the old test). A press landing after the next Auto Shot waits for
-- that shot (PLAYER_SWING re-evaluates on the new cycle). The view's window: live, the next Auto Shot (close); the
-- forecast, the cycle after the next Auto Shot (open .. close): a cast-time shot is forecast only after it (B3).
local function Fits(V,key)
    if V.moving then return false end -- G-NEW-22C Part 2: a cast-time shot cannot start while you move
    local close=V.close
    if not close then return false end
    local start=(V.gcd and V.gcd>V.t) and V.gcd or V.t
    if V.open and start<V.open then return false end
    return start<close-CAST[key]-Settings().margin/1000
end
-- G-NEW-22C Part 2 (F7.G22C), outcome B of P70425-1, answered by the kit record of 2026-10-16 22:32:59 (19 stops,
-- scopes/H-NEW-9-auto-shot-plant-bar.md s4): no Auto Shot cast start arrives while you move; the shot waits for the
-- plant. From the clocks' one movement tracker (CoreSwingClocks NS.GetPlayerMovement, in combat only): while moving
-- the next Auto Shot is unknown (nil); after a stop in this cycle the window closes at the plain sum, the later of the
-- swing end and the stop, plus the plant (the game's 0.5 s plus latency, NS.GetPlantSeconds, the same number the
-- cursor ring draws, never an advice setting; the model of the H-NEW-8 review SR-H8-3: the later-of rule landed early
-- on 6 of the kit's 7 stops). Unknown movement reads as standing (today's behaviour).
local function Movement()
    if not NS.GetPlayerMovement then return false,nil end
    local moving,stop=NS.GetPlayerMovement()
    return moving==true,Number(stop) and stop or nil
end
X.Movement=Movement
local function WindowClose(finish,at,now)
    local moving,stop=Movement()
    if moving then return nil end
    if stop and Number(at) and stop>at and NS.GetPlantSeconds then return math.max(finish,stop)+NS.GetPlantSeconds(now) end
    return finish
end
-- The live view, once per evaluation.
local function FillLive(now)
    LV.t,LV.h1,LV.h2,LV.gcd=now,hawkAt[1],hawkAt[2],gcdEnd
    local r,known=Rec(false)
    LV.stingKnown,LV.sting=known,r and r.sting or nil
    LV.open,LV.close=nil,nil
    LV.moving=Movement()
    local auto=NS.GetAttackState and NS.GetAttackState()
    if auto==true and NS.GetWeaveCycle then
        local at,finish=NS.GetWeaveCycle()
        if Number(finish) then LV.close=WindowClose(finish,at,now) end
    end
end
-- The aspect step: the Aspect Element's own advice (AspectBar.lua A.Advice), never a second aspect model,
-- and only while that element is on; only when it says the aspect is wrong now.
local function AspectStep(now)
    local A=NS.AspectAdvisor
    if not (A and type(A.Advice)=='function' and NS.EllesmereAspectSettings) then return nil end
    if NS.EllesmereAspectSettings().enabled~=true then return nil end
    local ok,key,tier=pcall(A.Advice,now)
    if not ok or (tier~='action' and tier~='danger') then return nil end
    return key
end
-- Send the pet (centre icon only; the glow path cannot light the pet Attack command). Deferred to the Pet
-- Idle Cue when it is on. Unknown (secret) pet target: quiet.
local PET_ICON='Interface\\Icons\\Ability_GhoulFrenzy'
local function PetStep()
    local cues=NS.EllesmereHunterCueSettings and NS.EllesmereHunterCueSettings()
    if cues and cues.petIdle==true then return false end
    if Read(UnitExists,'pet')~=true or Read(UnitIsDeadOrGhost,'pet')~=false then return false end
    return Read(UnitExists,'pettarget')==false
end
local function HostileTarget()
    return Read(UnitExists,'target')==true and Read(UnitCanAttack,'player','target')==true and Read(UnitIsDead,'target')==false
end
-- Blizzard's assistant live with its highlight on: stand down (s3.3).
local function StandDown()
    local AC=_G.C_AssistedCombat
    if type(AC)~='table' or Read(AC.IsAvailable)~=true then return false end
    return Read(C_CVar and C_CVar.GetCVarBool,'assistedCombatHighlight')==true
end
X.StandDown=StandDown

-------------------------------------------------------------------------------
-- Amendment A reads (A-1): range zone, aggro, Threat Guard. Secret, nil or contradictory = unknown.
-------------------------------------------------------------------------------
-- The sections below keep their file-only locals in do blocks, so the main chunk keeps headroom under Lua 5.1's
-- 200 locals (ARCH 360 A360-01); a name used after its block is declared just before it.
local Sensing,Sense
do -- the Amendment A reads (A360-01)
-- A3.2: the range backend's class (RangeBackend.lua NS.GetTargetRange: C_SwingTimer swing range, Auto Shot's own
-- range and Ellesmere's item ladder; no melee spell probes since F4.BUG-MELEEPROBE). This advisor never calls
-- C_SwingTimer.EnableRangeCheck (G22A-8). Read on the 0.5 s range job, never per evaluation (G22R-6).
local ZONES={melee='melee',close='close',shoot='shoot'}
local function ReadZone()
    local get=NS.GetTargetRange
    if type(get)~='function' then return nil end
    local ok,r=pcall(get)
    if not ok or type(r)~='table' then return nil end
    local st=r.state
    if NS.IsSecret(st) then return nil end
    return ZONES[st]
end
-- UnitDetailedThreatSituation(unit, 'target') (UnitDocumentation.lua:1086-1105, SecretWhenUnitThreatValuesRestricted,
-- MayReturnNothing): isTanking and scaledPercentage, each nil when secret or missing.
local function Threat(unit)
    local f=_G.UnitDetailedThreatSituation
    if type(f)~='function' then return nil,nil end
    local ok,tanking,_,scaled=pcall(f,unit,'target')
    if not ok then return nil,nil end
    if NS.IsSecret(tanking) or type(tanking)~='boolean' then tanking=nil end
    if NS.IsSecret(scaled) or type(scaled)~='number' or scaled~=scaled then scaled=nil end
    return tanking,scaled
end
-- A3.1: on you = targettarget is you, or you are tanking; on the pet = targettarget is the pet, or the pet tanks
-- while you do not (UnitThreatSituation's status is not used, G22A-3). Both or neither: unknown.
local function ReadAggro(meTank,petTank)
    local you=Read(UnitIsUnit,'targettarget','player')
    local pet=Read(UnitIsUnit,'targettarget','pet')
    local onYou=you==true or meTank==true
    local onPet=pet==true or (petTank==true and meTank==false)
    if onYou==onPet then return 'unknown' end
    return onYou and 'you' or 'pet'
end
-- A4 / G22AR-5 / G22AR-13: hold the cast-time shots while your pet tanks and you do not, at 80 % scaled threat or
-- more; an unreadable or missing read holds too. Never against a player (no threat table), never without a pet.
local GUARD_PCT=80
local function Hold(meTank,petTank,scaled)
    if Read(UnitIsPlayer,'target')==true or not PetAlive() then return false end
    if meTank==true or (meTank==false and petTank==false) then return false end
    if meTank==false and petTank==true and scaled then return scaled>=GUARD_PCT end
    return true
end
X.Hold=Hold
function Sensing() local s=Settings();return s.melee=='melee' or s.guard==true end
function Sense()
    local s=Settings()
    local melee,guard=s.melee=='melee',s.guard==true
    sense.zone,sense.aggro,sense.hold=nil,'unknown',false
    if not (melee or guard) then return end
    sense.reads=sense.reads+1
    local meTank,scaled=Threat('player')
    local petTank=Threat('pet')
    if melee then sense.zone=ReadZone();sense.aggro=ReadAggro(meTank,petTank) end
    if guard then sense.hold=Hold(meTank,petTank,scaled) end
end
X.Sense=Sense
end
-- G22AR-2: an edge counts only when the last read was false with enough mana, this read is true, and you are in
-- combat in melee range. Unusable disarms; a cast disarms (OwnCast). A secret or missing read is no edge.
local function ProcScan()
    for i=1,#PROCS do
        local key=PROCS[i]
        local usable,noMana
        if ids[key] then usable,noMana=Read(C_Spell and C_Spell.IsSpellUsable,ids[key]) end
        if usable~=true then procArmed[key]=false
        elseif procWas[key]==false and procPower[key]==false and combat and sense.zone=='melee' then procArmed[key]=true end
        procWas[key],procPower[key]=usable,noMana
    end
end
local function ProcReset() for i=1,#PROCS do local k=PROCS[i];procWas[k],procPower[k],procArmed[k]=nil,nil,false end end

-------------------------------------------------------------------------------
-- The pick (s4.4 with G22R-1..12, G22AR-4; Amendment A-1's decision table A3.3 with the Melee Mode axis).
-------------------------------------------------------------------------------
local Choose
do -- the pick and the queue strip (A360-01)
local function HawkFree(V,s) return s.hawk~='never' and Ready(V,'hawk') and HawksAt(V.h1,V.h2,V.t)<2 end
-- G22B-2 / G22BR-2: on a normal target with the fight's known remainder under HAWK_WORTH (0 = outlasted the average,
-- unknown), Arcane Shot over a hawk when it beats the dive with 5 % of your ranged attack power. Unknown attack
-- power keeps the hawk (the s4.4 default). Level 25 at 400 attack power: 32 + 20 = 52 over 39, the hawk stays.
local function HawkLate(now)
    local a,hk,rap=rank.arcane or 0,rank.hawk or 0,weapon.rap
    if a==0 or hk==0 or not rap then return false end
    local left=Remaining(now)
    if left<=0 or left>=HAWK_WORTH or Big() then return false end
    return ARCANE_DMG[a]>HAWK_DIVE[hk]+rap*HAWK_AP
end
X.HawkLate=HawkLate
-- Intimidation: with the mob on you (unknown counts as on you, A3.3) and your pet alive.
local function IntimReady() return sense.aggro~='pet' and MeleeReady('intim') and PetAlive() end
-- A3.4, in melee range whoever holds the mob: Raptor Strike (not while already queued for the next swing),
-- Intimidation, Lacerate (none of yours on the target within 21 s, the fight lasting), Summon Hawk (a free slot).
local function MeleePick(now,s)
    if MeleeReady('raptor') and Read(C_Spell and C_Spell.IsCurrentSpell,ids.raptor)==false then return 'raptor' end
    if IntimReady() then return 'intim' end
    if MeleeReady('lacerate') and StaleOn('lacerate',LACERATE_TIME,now) and (Big() or Remaining(now)>=LACERATE_WORTH) then return 'lacerate' end
    if HawkFree(LV,s) then return 'hawk' end
end
-- The ranged priority (phase 1; also Melee Mode Off, and the shoot and unknown zones): the one rule function the
-- pick and the forecast share (G22BR-3), over a view (live or simulated). Returns the shot and the runner-up a value
-- comparison beat (G22AR-11).
local function Ranged(V,s)
    local now=V.t
    -- G22R-8: a third hawk replacing the oldest is unverified, so with two out Arcane Shot takes the cooldown.
    local shot
    if HawkFree(V,s) then shot='hawk' end
    if (not shot or HawkLate(now)) and Ready(V,'arcane') then shot='arcane' end -- G22B-2: the fight's last seconds
    -- G22AR-4: the Sting goes first only when it is the higher rate (StingFirst); else it fills a GCD while the
    -- shared cooldown runs.
    if Ready(V,'sting') and StingWorth(now,s.sting) and StingStale(V) and (not shot or StingFirst()) then return 'sting' end
    -- G22AR-11: Summon Hawk over a ready Arcane Shot is a value call (the hawk counted at least at Arcane's value).
    if shot=='hawk' then return 'hawk',Ready(V,'arcane') and 'arcane' or nil end
    if shot then return shot end
    if s.guard==true and sense.hold then return nil end -- Threat Guard: no cast-time burst
    if Ready(V,'aimed') and Fits(V,'aimed') then
        return 'aimed',(Ready(V,'multi') and Fits(V,'multi')) and 'multi' or nil -- Aimed over Multi on value
    end
    if Ready(V,'multi') and Fits(V,'multi') then return 'multi' end
end
-- The pick: a spell key (or 'aspect:<key>'), first known, ready, usable and in range in priority order.
-- The second return is the aspect key; the third the runner-up a value comparison beat (G22AR-11).
function Choose(now,s)
    FillLive(now)
    local melee=s.melee=='melee'
    local zone=melee and sense.zone or nil
    -- A5: an armed reactive strike takes the front in melee (Proc Queue).
    if zone=='melee' and s.procs==true then
        for i=1,#PROCS do local k=PROCS[i];if procArmed[k] and MeleeReady(k) then return k end end
    end
    if s.opener~=false then
        -- B4: only a missing Mark is lit; an uncertain one is the grey marker on the centre icon.
        if Q.MarkWorth(now) and MarkState(now)=='missing' and Ready(LV,'mark') then return 'mark' end
        local a=AspectStep(now)
        if a then return 'aspect',a end
    end
    if zone=='melee' then return MeleePick(now,s) end
    if zone=='close' then
        -- Dead zone: Summon Hawk (0-35 yd), else Intimidation with the mob on you; with it on the pet, nothing
        -- (the outward chevron needs A6's numbers, part A-2).
        if HawkFree(LV,s) then return 'hawk',nil,Ready(LV,'arcane') and 'arcane' or nil end
        if IntimReady() then return 'intim' end
        return nil
    end
    local shot,runner=Ranged(LV,s)
    return shot,nil,runner
end
X.Choose=Choose

-------------------------------------------------------------------------------
-- The queue strip (Amendment B, B2/B3, G22BR-3/-5/-10). Slot 1 is Choose's own pick, never recomputed. The forecast
-- runs Ranged over SV from plain data only: each key's ready time (ready now, or your own cast's cooldown end; an
-- unknown one stops the forecast), your hawks and Sting, the GCD after each press, and the Auto Shot clock. Steps:
-- the next press at the later of the last cast's end and the GCD; nothing ready: the earliest change within 6 s.
-- Cast-time shots only in the cycle after the next Auto Shot, and never past the one after it. The Mark, the
-- aspect, procs and melee picks are never forecast; the melee and dead zones, a proc in slot 1 and a Threat Guard
-- hold show slot 1 alone. Fixed arrays (key, time, kind 'now' / 'next' / 'auto'); nothing is made per evaluation.
-------------------------------------------------------------------------------
Q.key,Q.at,Q.kind,Q.n={}, {}, {}, 0
Q.FORECAST={'sting','arcane','hawk','multi','aimed'}
Q.HORIZON=6
-- The Auto Shot clock (G22BR-5): the gaps between your plain PLAYER_SWING stamps against the payload duration, from
-- 3 samples (the payload duration until then); a pause or a missed shot is no sample. Session only.
Q.learn={n=0,ratio=1,last=nil}
function Q.LearnAuto()
    if not NS.GetWeaveCycle then return end
    local at,_,dur=NS.GetWeaveCycle()
    local L=Q.learn
    if not (Number(at) and Number(dur)) or dur<=0 or at==L.last then return end
    local last=L.last;L.last=at
    if not last then return end
    local r=(at-last)/dur
    if r<.95 or r>1.6 then return end
    L.n=L.n+1
    L.ratio=L.ratio+(r-L.ratio)/math.min(L.n,16)
end
-- The last Auto Shot, the next one (the payload's finish moved by the learned lateness) and the payload duration;
-- nil while Auto Shot is off or the clock is unknown. G-NEW-22C Part 2 (outcome B, scope review SR-22C-1): while you
-- move the next one is due (at: no sweep, the shot waits for you); after a stop the sweep runs to the swing end and
-- the slot then holds at due until the shot lands (PLAYER_SWING), never a predicted plant time.
function Q.AutoClock()
    local on=NS.GetAttackState and NS.GetAttackState()
    if on~=true or not NS.GetWeaveCycle then return nil end
    local at,finish,dur=NS.GetWeaveCycle()
    if not (Number(at) and Number(finish) and Number(dur)) or dur<=0 then return nil end
    local L=Q.learn
    if Movement() then return at,at,dur end
    return at,finish+(L.n>=3 and dur*(L.ratio-1) or 0),dur
end
function Q.Apply(key,t)
    local c=CAST[key] or 0
    SV.gcd=t+GCD
    if CD[key] then
        SV.at[key]=t+c+CD[key]
        local p=SHARED[key]
        if p and ids[p] then SV.at[p]=t+c+COOLDOWN end
    end
    if key=='hawk' then if SV.h1<=SV.h2 then SV.h1=t+c else SV.h2=t+c end
    elseif key=='sting' then SV.sting,SV.stingKnown=t+c,true end
    return t+c
end
-- The earliest change after t (a ready time, a hawk or the Sting running out, the GCD, the next Auto Shot), up to
-- the limit; nil = none.
function Q.NextChange(t,limit)
    local m
    for i=1,#Q.FORECAST do local r=SV.at[Q.FORECAST[i]];if r and r>t and (not m or r<m) then m=r end end
    local e=SV.h1+HAWK_TIME;if e>t and (not m or e<m) then m=e end
    e=SV.h2+HAWK_TIME;if e>t and (not m or e<m) then m=e end
    if SV.stingKnown and SV.sting then e=SV.sting+STING_TIME;if e>t and (not m or e<m) then m=e end end
    if SV.gcd and SV.gcd>t and (not m or SV.gcd<m) then m=SV.gcd end
    if SV.close and SV.open>t and (not m or SV.open<m) then m=SV.open end
    if m and m<=limit then return m end
end
function Q.Push(key,t,kind) local n=Q.n+1;Q.n=n;Q.key[n],Q.at[n],Q.kind[n]=key,t,kind end
function Q.Forecast(now,s,pick)
    Q.n=0
    local t1=(gcdEnd and gcdEnd>now) and gcdEnd or now
    if pick then Q.Push(pick,t1,'now') end
    local at,nxt,dur=Q.AutoClock()
    local auto=Q.AutoEff(s) -- G-NEW-33: Show Auto Shot, stood down while its home draws
    state.autoNext=nil
    -- Forecasts follow a pick, or the Auto Shot as slot 1; nothing lit and no Auto slot: nothing shows.
    local want=(pick or (auto and at)) and s.queue-1 or 0
    local ranged=s.melee~='melee' or sense.zone=='shoot' or sense.zone==nil
    if want>0 and ranged and not (s.guard==true and sense.hold) and not (pick and (MELEE[pick] or pick=='mongoose' or pick=='counter')) then
        local ok=true
        for i=1,#Q.FORECAST do
            local k=Q.FORECAST[i]
            if ids[k] then
                if cd[k]==false then SV.at[k]=now
                elseif cd[k]==true and cdEnd[k] then SV.at[k]=cdEnd[k]
                else ok=false end -- an unknown cooldown end stops the forecast (B7)
            else SV.at[k]=nil end
        end
        if ok then
            SV.h1,SV.h2,SV.gcd=hawkAt[1],hawkAt[2],(gcdEnd and gcdEnd>now) and gcdEnd or nil
            local r,known=Rec(false)
            SV.stingKnown,SV.sting=known,r and r.sting or nil
            SV.open,SV.close=nil,nil
            local stop=now+Q.HORIZON
            if nxt and nxt>now then
                SV.open,SV.close=nxt,nxt+dur
                local second=nxt+(nxt-at)
                if second<stop then stop=second end
            end
            local t=t1
            if pick=='mark' or pick=='aspect' then SV.gcd=t1+GCD;t=SV.gcd
            elseif pick then t=Q.Apply(pick,t1);if SV.gcd>t then t=SV.gcd end end
            for _=1,want do
                local key
                for _=1,12 do
                    if not t or t>stop then t=nil;break end
                    SV.t=t
                    key=Ranged(SV,s)
                    if key then break end
                    t=Q.NextChange(t,stop)
                end
                if not (key and t) then break end
                Q.Push(key,t,'next')
                t=Q.Apply(key,t)
                if SV.gcd>t then t=SV.gcd end
            end
        end
    end
    -- The Auto Shot (B3), with Show Auto Shot: after slot 1 in time order (due: next); with no pick, slot 1.
    if auto and at then
        local when=nxt>now and nxt or now
        state.autoNext=nxt>now and nxt or nil
        local p=pick and 2 or 1
        if pick then while p<=Q.n and Q.at[p]<when do p=p+1 end end
        for i=Q.n,p,-1 do Q.key[i+1],Q.at[i+1],Q.kind[i+1]=Q.key[i],Q.at[i],Q.kind[i] end
        Q.key[p],Q.at[p],Q.kind[p]='auto',when,'auto'
        Q.n=Q.n+1
        local cue=NS.GetAutoShotCue and NS.GetAutoShotCue()
        state.autoEdge=cue=='cast' or nxt<=now
    else state.autoEdge=false end
    for i=Q.n+1,4 do Q.key[i],Q.at[i],Q.kind[i]=nil,nil,nil end
end
end

-- Expected Damage values (A7.1) from the rank tables; the weapon part from the out-of-combat read; nil = unknown.
local function Value(key)
    local r=key and rank[key] or 0
    if r==0 then return nil end
    if key=='arcane' then return ARCANE_DMG[r]
    elseif key=='sting' then return STING_TICK[r]*5
    elseif key=='hawk' then local a=(rank.arcane or 0)>0 and ARCANE_DMG[rank.arcane] or 0;return math.max(HAWK_DIVE[r],a)
    elseif key=='lacerate' then return LACERATE_TICK[r]*7
    elseif key=='aimed' then return weapon.ranged and weapon.ranged+AIMED_BONUS[r] or nil
    elseif key=='multi' then return weapon.ranged
    elseif key=='raptor' then return weapon.melee and weapon.melee+RAPTOR_BONUS[r] or nil end
    return nil
end
X.Value=Value
local function Average(lo,hi) if Number(lo) and Number(hi) and hi>=lo and lo>=0 then return (lo+hi)/2 end end
-- UnitRangedDamage / UnitDamage (UnitDocumentation.lua:2962-2980, :1047-1066; SecretWhenUnitStatsRestricted): read
-- out of combat only, kept through the fight.
local function ReadWeapon()
    local ok,_,lo,hi=pcall(_G.UnitRangedDamage,'player')
    if ok then weapon.ranged=Average(lo,hi) end
    local ok2,mlo,mhi=pcall(_G.UnitDamage,'player')
    if ok2 then weapon.melee=Average(mlo,mhi) end
end
-- UnitRangedAttackPower (UnitDocumentation.lua:2944, SecretWhenUnitStatsRestricted): out of combat only, while the
-- hawk rule needs it (G22BR-2). Secret or missing parts: unknown.
local function ReadAttackPower()
    local f=_G.UnitRangedAttackPower
    if type(f)~='function' then weapon.rap=nil;return end
    local ok,base,pos,neg=pcall(f,'player')
    base,pos,neg=NS.SafeNumber(base),NS.SafeNumber(pos,0),NS.SafeNumber(neg,0)
    weapon.rap=(ok and base) and math.max(0,base+pos+neg) or nil
end

-------------------------------------------------------------------------------
-- Display: the shared glow path (buttons) and the centre icon.
-------------------------------------------------------------------------------
local lit={} -- the one names set handed to the glow path (reused)
local litName
local shipped={1,1,1} -- the ring's own colors (no tint)
local function Colour(token)
    local saved=type(FHKEllesmereDB)=='table' and FHKEllesmereDB.hunterColors
    local own=type(saved)=='table' and saved[token or TOKEN]
    if type(own)=='table' and Number(own[1]) and Number(own[2]) and Number(own[3]) then return own end
    return shipped
end
X.Colour=Colour
-- The Auto Shot Color (B6): saved in hunterColors like the highlight tint, white by default.
Q.AUTO_TOKEN='nextShotAuto'
local function Tint() local c=Colour();return c[1],c[2],c[3],Settings().alpha end
local function Host()
    if Settings().style=='assisted' and NS.EllesmereAssistedHighlightAvailable and NS.EllesmereAssistedHighlightAvailable() then return 'assisted' end
    return nil
end
X.Host=Host
local function Register()
    NS.RegisterEllesmereButtonGlow(GLOW,{settings=Settings,prefix='nextShotGlow',host=Host(),fallback=true,priority=40,tint=Tint})
end
Register()
local function Light(name,restyle)
    if name==litName and not restyle then return end
    litName=name
    for k in pairs(lit) do lit[k]=nil end
    if name then lit[name]=true end
    NS.SetEllesmereButtonGlow(GLOW,(On() and ButtonPart()) and lit or nil,restyle)
end

local icon -- {frame, tex, label}
local function IconSpot()
    local s=Settings()
    if rawget(s,'point') then return s.point,s.relPoint,s.x,s.y end
    return ICON_SPOT.point,ICON_SPOT.relPoint,ICON_SPOT.x,ICON_SPOT.y
end
-- One strip slot: a plain frame with its icon texture and the Ellesmere frame border (B6: our own frames, Tier A).
function Q.Slot()
    local f=CreateFrame('Frame',nil,UIParent)
    if f.EnableMouse then f:EnableMouse(false) end
    if f.SetFrameStrata then f:SetFrameStrata('MEDIUM') end
    f.tex=f:CreateTexture(nil,'ARTWORK');f.tex:SetAllPoints(f)
    if f.tex.SetTexCoord then f.tex:SetTexCoord(.08,.92,.08,.92) end
    f.border=NS.AddEllesmereFrameBorder and NS.AddEllesmereFrameBorder(f) or nil
    f:Hide()
    return f
end
-- The strip's frames (B2): two forecast slots, the Auto slot with its sweep and the pet prefix, made once, the first
-- time Queue Length is above Off or Show Auto Shot is on. The sweep: no countdown numbers, no end flash, no edge
-- line (G22BR-6, as SwingCursor.lua). Seeded once from the clock when made mid-cycle (G22BR-16).
function Q.MakeStrip()
    if Q.strip then return end
    local st={slot={Q.Slot(),Q.Slot()},auto=Q.Slot(),pet=Q.Slot()}
    local cd=CreateFrame('Cooldown',nil,st.auto,'CooldownFrameTemplate')
    cd:SetAllPoints(st.auto)
    if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
    if cd.SetDrawBling then cd:SetDrawBling(false) end
    if cd.SetDrawEdge then cd:SetDrawEdge(false) end
    if cd.EnableMouse then cd:EnableMouse(false) end
    st.auto.cd=cd
    st.pet.tex:SetTexture(PET_ICON)
    Q.strip=st
    Q.Sweep()
end
-- The Auto slot's sweep from the last Auto Shot to the next (the learned interval). Called only from the swing
-- callback (PLAYER_SWING, a haste change) and once when the slot is made, never per evaluation.
function Q.Sweep()
    local st=Q.strip
    if not st then return end
    local at,nxt=Q.AutoClock()
    if at and nxt>at then
        st.auto.cd:SetCooldown(at,nxt-at);state.sweeps=state.sweeps+1;st.auto.cd:Show()
    else
        if st.auto.cd.Clear then st.auto.cd:Clear() end
        st.auto.cd:Hide()
    end
end
local function PlaceIcon()
    if not icon then return end
    local p,rp,x,y=IconSpot()
    icon.frame:ClearAllPoints();icon.frame:SetPoint(p,UIParent,rp,x,y)
    Q.painted.n=-1 -- the strip re-anchors on its next paint
end
local function LayoutIcon()
    if not (On() and IconPart()) then
        if icon then icon.frame:Hide();icon.mark:Hide() end
        if Q.strip then Q.HideStrip() end
        return
    end
    local s=Settings()
    if not icon then
        local f=CreateFrame('Frame',nil,UIParent)
        if f.EnableMouse then f:EnableMouse(false) end
        if f.SetFrameStrata then f:SetFrameStrata('MEDIUM') end
        local tex=f:CreateTexture(nil,'ARTWORK');tex:SetAllPoints(f)
        if tex.SetTexCoord then tex:SetTexCoord(.08,.92,.08,.92) end
        if NS.AddEllesmereFrameBorder then NS.AddEllesmereFrameBorder(f) end
        local label=f:CreateFontString(nil,'OVERLAY')
        label:SetPoint('TOP',f,'BOTTOM',0,-2)
        -- B4: the uncertain Mark, a grey half-size Hunter's Mark in front of the icon (never lit).
        local mark=Q.Slot()
        if mark.tex.SetDesaturated then mark.tex:SetDesaturated(true) end
        icon={frame=f,tex=tex,label=label,mark=mark}
        f:Hide()
    end
    local font=Read(EUI.GetFontPath,'extras') or 'Fonts\\FRIZQT__.TTF'
    icon.label:SetFont(font,12,'OUTLINE')
    icon.frame:SetSize(s.size,s.size);icon.frame:SetAlpha(s.iconAlpha)
    -- Expected Damage (A7.1): one bar, one tick and one number, made once when first wanted, in the Highlight
    -- Color at the icon's opacity (G22AR-10); a bar height from the cog.
    if ValueOn() and not icon.bar then
        local bar=CreateFrame('Frame',nil,icon.frame)
        local bg=bar:CreateTexture(nil,'BACKGROUND');bg:SetAllPoints(bar)
        if bg.SetColorTexture then bg:SetColorTexture(0,0,0,.5) end
        local fill=bar:CreateTexture(nil,'ARTWORK')
        local tick=bar:CreateTexture(nil,'OVERLAY')
        if tick.SetColorTexture then tick:SetColorTexture(1,1,1,1) end
        local num=bar:CreateFontString(nil,'OVERLAY')
        num:SetPoint('TOP',bar,'BOTTOM',0,-1)
        bar:Hide()
        icon.bar,icon.fill,icon.tick,icon.num=bar,fill,tick,num
    end
    if icon.bar then
        local b=icon.bar
        b:ClearAllPoints();b:SetPoint('TOPLEFT',icon.frame,'BOTTOMLEFT',0,-1);b:SetSize(s.size,s.barHeight)
        icon.fill:SetHeight(s.barHeight);icon.tick:SetSize(2,s.barHeight+2)
        icon.num:SetFont(font,11,'OUTLINE')
        if not ValueOn() then b:Hide() end
    end
    if Q.StripOn() then Q.MakeStrip() elseif Q.strip then Q.HideStrip() end
    PlaceIcon()
end
X.Icon=function() return icon end
local LABELS={mark='Mark',aspect='Aspect',pet='Pet'}
local PaintIcon
do -- the value bar and the icon paint (A360-01)
-- The bar: the pick's value over the larger of it and the runner-up (G22AR-11: full width = the larger); the tick
-- only with a runner-up. Painted only when the pick or the runner-up changes (A7.1), or on a restyle.
local paintedPick,paintedRunner
local function PaintValue(force)
    if not (icon and icon.bar) then return end
    -- With the strip the pet step is a prefix, so slot 1 keeps the pick (G22BR-10).
    local pick,runner=(state.step==nil or (Q.StripOn() and Q.strip~=nil)) and state.pick or nil,state.runner
    if not force and pick==paintedPick and runner==paintedRunner then return end
    paintedPick,paintedRunner=pick,runner
    state.valuePaints=state.valuePaints+1
    local v=ValueOn() and Value(pick) or nil
    state.value=v
    if not v or v<=0 or not icon.frame:IsShown() then icon.bar:Hide();return end
    local s=Settings()
    local other=runner and Value(runner) or nil
    local top=other and other>v and other or v
    local c=Colour()
    if icon.fill.SetColorTexture then icon.fill:SetColorTexture(c[1],c[2],c[3],1) end
    icon.fill:ClearAllPoints();icon.fill:SetPoint('LEFT',icon.bar,'LEFT',0,0)
    icon.fill:SetWidth(math.max(1,s.size*v/top))
    if other then
        icon.tick:ClearAllPoints();icon.tick:SetPoint('CENTER',icon.bar,'LEFT',s.size*other/top,0);icon.tick:Show()
    else icon.tick:Hide() end
    if s.expected=='number' then icon.num:SetFormattedText('%d',v);icon.num:Show() else icon.num:Hide() end
    icon.bar:Show()
end
-- The strip's painted state: repainted only when the keys, kinds, prefixes or the Auto slot's edge change, or on a
-- restyle (B2 "paint only on a change").
Q.painted={n=-1,key={},kind={},edge=nil,pre=nil}
Q.order={}
Q.GAP=4
function Q.HideStrip()
    local st=Q.strip
    if st then st.slot[1]:Hide();st.slot[2]:Hide();st.auto:Hide();st.pet:Hide() end
    Q.painted.n=-1
end
-- The Auto Shot slot's edge: the Auto Shot Color while it aims or is due, else the frame's black.
function Q.Edge(f,on)
    local b=f.border
    if not (b and b.SetColor) then return end
    if on then local c=Colour(Q.AUTO_TOKEN);b:SetColor(c[1],c[2],c[3],1) else b:SetColor(0,0,0,1) end
end
-- The prefix (the uncertain Mark, the pet): half the Icon Size, in front of slot 1 (the side away from Growth).
function Q.Prefix(f,anchor,s,right)
    local half=math.floor(s.size/2+.5)
    f:SetSize(half,half);f:SetAlpha(s.iconAlpha)
    f:ClearAllPoints()
    if right then f:SetPoint('RIGHT',anchor,'LEFT',-Q.GAP,0) else f:SetPoint('LEFT',anchor,'RIGHT',Q.GAP,0) end
    f:Show()
    return f
end
function Q.Texture(key)
    if key=='auto' then return Q.autoTex end
    if key=='aspect' then return aspectTextures[state.aspect] end
    return textures[key]
end
function Q.PaintStrip(restyle)
    local P,s=Q.painted,Settings()
    local pre=(state.uncertain and 1 or 0)+(state.step=='pet' and 2 or 0)
    if not restyle and P.n==Q.n and P.edge==state.autoEdge and P.pre==pre then
        local same=true
        for i=1,Q.n do if P.key[i]~=Q.key[i] or P.kind[i]~=Q.kind[i] then same=false;break end end
        if same then return end
    end
    P.n,P.edge,P.pre=Q.n,state.autoEdge,pre
    for i=1,4 do P.key[i],P.kind[i]=Q.key[i],Q.kind[i] end
    state.stripPaints=state.stripPaints+1
    local st=Q.strip
    icon.frame:Hide();icon.mark:Hide();Q.HideStrip();P.n=Q.n
    if Q.n==0 then return end
    local right=s.grow~='left'
    local small=math.floor(s.size*s.queueScale/100+.5)
    local used,prev=0,nil
    for i=1,Q.n do
        local key,f=Q.key[i],nil
        if key=='auto' then
            f=st.auto;f.tex:SetTexture(Q.autoTex);Q.Edge(f,state.autoEdge)
            local size=i==1 and s.size or small
            f:SetSize(size,size);f:SetAlpha(s.iconAlpha)
        elseif i==1 then
            f=icon.frame;icon.tex:SetTexture(Q.Texture(key))
            local word=s.labels==true and LABELS[key] or nil
            if word then icon.label:SetText(word);icon.label:Show() else icon.label:Hide() end
        else
            used=used+1;f=st.slot[used];f.tex:SetTexture(Q.Texture(key))
            f:SetSize(small,small);f:SetAlpha(s.iconAlpha*s.queueAlpha) -- a forecast: smaller and dimmer
        end
        f:ClearAllPoints()
        if not prev then local p,rp,x,y=IconSpot();f:SetPoint(p,UIParent,rp,x,y)
        elseif right then f:SetPoint('LEFT',prev,'RIGHT',Q.GAP,0)
        else f:SetPoint('RIGHT',prev,'LEFT',-Q.GAP,0) end
        f:Show();prev=f;Q.order[i]=f
    end
    local lead=Q.order[1]
    if state.step=='pet' then lead=Q.Prefix(st.pet,lead,s,right) end
    if state.uncertain then icon.mark.tex:SetTexture(textures.mark);Q.Prefix(icon.mark,lead,s,right) end
end
function PaintIcon(restyle)
    if not icon then return end
    if not (On() and IconPart()) then icon.frame:Hide();icon.mark:Hide();if Q.strip then Q.HideStrip() end;PaintValue(restyle);return end
    if Q.StripOn() and Q.strip then Q.PaintStrip(restyle);PaintValue(restyle);return end
    -- Queue Length Off and Show Auto Shot off: the A-1 single icon (the pet step replaces it), with the uncertain
    -- Mark in front. G-NEW-33: a home that starts drawing between syncs leaves no strip slot behind.
    if Q.painted.n~=-1 then Q.HideStrip() end
    icon.mark:Hide()
    if not state.texture then icon.frame:Hide();PaintValue(restyle);return end
    icon.tex:SetTexture(state.texture)
    local word=Settings().labels==true and state.label or nil
    if word then icon.label:SetText(word);icon.label:Show() else icon.label:Hide() end
    icon.frame:Show()
    if state.uncertain then
        icon.mark.tex:SetTexture(textures.mark);Q.Prefix(icon.mark,icon.frame,Settings(),Settings().grow~='left')
    end
    PaintValue(restyle)
end
end

-------------------------------------------------------------------------------
-- Evaluation: one per frame at most, on events, the swing callback, the range job and one decision-edge
-- timer (never a ticker). Allocates nothing.
-------------------------------------------------------------------------------
local live,queued,previewOn=false,false,false
local Queue,edgeAt
do -- the evaluation (A360-01)
local Evaluate
local function Flush() queued=false;Evaluate() end
function Queue()
    if not live or queued then return end
    queued=true
    if C_Timer and C_Timer.After then C_Timer.After(0,Flush) else Flush() end
end
X.Queue=Queue
local function OnEdge()
    local now=Now()
    if not edgeAt or now<edgeAt-.01 then return end
    edgeAt=nil;state.edgeAt=nil
    for _,key in ipairs(ORDER) do
        local e=cdEnd[key]
        if e and now>=e-.01 then
            ReadCooldown(key,false)
            if cd[key]==true then cdEnd[key]=now+.5 end -- still cooling: look again shortly
        end
    end
    Queue()
end
local function Edge(t,now) if t and t>now and (not edgeAt or t<edgeAt or edgeAt<=now) then return t end end
local function ArmEdge(now)
    local nxt
    for _,key in ipairs(ORDER) do local e=cdEnd[key];if e and e>now and (not nxt or e<nxt) then nxt=e end end
    for i=1,2 do local e=hawkAt[i]+HAWK_TIME;if e>now and (not nxt or e<nxt) then nxt=e end end
    local r=Rec(false)
    if r and r.sting then local e=r.sting+STING_TIME;if e>now and (not nxt or e<nxt) then nxt=e end end
    if r and r.lacerate then local e=r.lacerate+LACERATE_TIME;if e>now and (not nxt or e<nxt) then nxt=e end end
    if state.pick=='aimed' or state.pick=='multi' then
        local e=WindowEnd(state.pick);if e and e>now and (not nxt or e<nxt) then nxt=e end
    end
    -- The Auto slot turns "due" when its projected Auto Shot passes without a PLAYER_SWING (B3, G22B-11).
    local due=state.autoNext;if due and due>now and (not nxt or due<nxt) then nxt=due end
    nxt=Edge(nxt,now)
    if nxt and C_Timer and C_Timer.After then
        edgeAt=nxt;state.edgeAt=nxt
        C_Timer.After(nxt-now+.02,OnEdge)
    end
end
Evaluate=function()
    if not live then return end
    state.evaluations=state.evaluations+1
    local now=Now()
    local s=Settings()
    local pick,aspect,step,runner
    if ProcsOn() then ProcScan() end
    if not combat and ValueOn() then ReadWeapon() end
    if not combat and (rank.hawk or 0)>0 and (rank.arcane or 0)>0 then ReadAttackPower() end
    memo.gen=memo.gen+1;memo.on=true
    local active=not state.standDown and HostileTarget() and not (NS.EllesmereAway and NS.EllesmereAway('act'))
    local uncertain=false
    if active then
        pick,aspect,runner=Choose(now,s)
        if s.opener~=false and IconPart() and PetStep() then step='pet' end
        -- B4: an uncertain Mark is a grey marker on the centre icon, never lit (Opener Steps on, the Mark worth it).
        uncertain=s.opener~=false and IconPart() and pick~='mark' and Q.MarkWorth(now) and MarkState(now)=='uncertain'
    end
    Q.n=0;state.autoEdge=false;state.autoNext=nil
    if active and Q.StripOn() then Q.Forecast(now,s,pick) end
    memo.on=false
    state.uncertain,state.aspect=uncertain==true,aspect
    local name,tex
    if pick=='aspect' then name,tex=aspectNames[aspect],aspectTextures[aspect]
    elseif pick then name,tex=names[pick],textures[pick] end
    state.pick,state.name,state.step,state.runner=pick,name,step,runner
    if step=='pet' then state.texture,state.label=PET_ICON,LABELS.pet
    else state.texture,state.label=tex,pick and LABELS[pick] or nil end
    Light(name)
    PaintIcon()
    ArmEdge(now)
end
X.Evaluate=function() if live then Evaluate() end end
end

-------------------------------------------------------------------------------
-- Events (Bootstrap kit hub, key 'nextShot'), only while on.
-------------------------------------------------------------------------------
do -- the events and the sync (A360-01)
-- G22B-5: the target's Mark aura is read out of combat only on a target change, UNIT_AURA 'target', the end of
-- combat, a sync and a spell change, never per evaluation; the ring caches it. G22B-3: a seen Mark keeps its own
-- expiry (0 = none on the target; false = present with an unreadable expiry). An unknown read keeps the record.
local function ReadMark()
    if combat or not ids.mark or Settings().opener==false or not HostileTarget() then return end
    local marked,expires=MarkAura()
    if marked==nil then return end
    local r=Rec(true)
    if not r then return end
    if not marked then r.mark=0 else r.mark=expires or false end
end
X.ReadMark=ReadMark
local function OnAura() ReadMark();Queue() end
-- UNIT_AURA 'target' only out of combat with Opener Steps on (G22BR-8).
local function AuraEvent(on)
    if on and not combat and Settings().opener~=false then NS.On('UNIT_AURA',KEY,OnAura,'target') else NS.Off('UNIT_AURA',KEY) end
end
-- F4.BUG-HAWKID: an own cast id outside RANKS (an override, or a rank a later client build adds) is matched once and
-- cached: by its base spell (C_SpellBook.FindBaseSpellByID), else as Summon Hawk when its client name is rank 1's
-- (C_Spell.GetSpellName, so any locale). Own cast ids are plain (P22-2) and a secret one never gets here; an
-- unreadable name stays unmatched and uncached. At most 64 ids are cached; past that each is resolved again.
local KEY_OF_CAST,castN={},0
local function CastKey(id)
    local key=BY_ID[id]
    if key then return key end
    local c=KEY_OF_CAST[id]
    if c~=nil then return c or nil end
    local base=Read(C_SpellBook and C_SpellBook.FindBaseSpellByID,id)
    key=Number(base) and BY_ID[base] or nil
    if not key then
        local hawk,name=SpellName(RANKS.hawk[1]),SpellName(id)
        if not hawk or not name then return nil end
        if name==hawk then key='hawk' end
    end
    if castN<64 then castN=castN+1;KEY_OF_CAST[id]=key or false end
    return key
end
X.CastKey=CastKey
local function OwnCast(id,now)
    local key=CastKey(id)
    -- G22B-1 / G22BR-4: any own cast but the no-GCD set starts the GCD. It runs from the cast's start, so our
    -- cast-time shots take off their cast; another spell's cast time is unknown and stamps late (conservative).
    if not NO_GCD[id] then local e=now+GCD-(key and CAST[key] or 0);if e>now then gcdEnd=e end end
    if not key then return end
    if key=='mark' then
        local r=Rec(true)
        if r then r.mark=now+MARK_TIME end -- G22B-3: your own Mark, known to the end of its 120 s
    elseif key=='sting' or key=='lacerate' then
        local r=Rec(true)
        if r then r[key]=now end
    elseif key=='hawk' then
        -- A third hawk replaces the oldest (cap 2): keep the newest two casts.
        if hawkAt[1]<=hawkAt[2] then hawkAt[1]=now else hawkAt[2]=now end
    end
    if key=='mongoose' or key=='counter' then procArmed[key]=false end
    if CD[key] then
        cd[key]=true;cdEnd[key]=now+CD[key]
        local p=SHARED[key]
        if p and ids[p] then cd[p]=true;cdEnd[p]=now+COOLDOWN end
    end
end
local function Learn(seconds)
    if not Number(seconds) or seconds<2 or seconds>600 then return end
    if type(FHKEllesmereDB)~='table' then return end
    local db=Learned()
    if not db then db={};rawset(FHKEllesmereDB,LEARNED,db) end
    local old=NS.SafeNumber(db.fight)
    db.fight=old and (old*.8+seconds*.2) or seconds
    db.fights=(NS.SafeNumber(db.fights) or 0)+1
end
X.Learn=Learn
-- The 0.5 s range job: with Melee Mode or Threat Guard on it also refreshes the zone, aggro and threat reads.
local function Tick() if Sensing() then Sense() end;Queue() end
local function RangeJob(on)
    if on then if not NS.DriverHas(RANGE_JOB) then NS.Driver(RANGE_JOB,Tick,.5) end
    else NS.Driver(RANGE_JOB,nil) end
end
-- The swing clocks' callback. With the strip on: PLAYER_SWING feeds the learned Auto Shot interval and sets the Auto
-- slot's sweep (the only SetCooldown calls, with a haste change, G22BR-16); the Auto Shot cast cue events repaint the
-- aim edge; STOP_AUTOREPEAT_SPELL ends the interval run.
local function OnSwing(event)
    -- G-NEW-22C Part 2: a movement edge re-evaluates once (and re-sweeps the Auto slot); nothing per frame.
    if event=='PLAYER_STARTED_MOVING' or event=='PLAYER_STOPPED_MOVING' then
        if Q.StripOn() then Q.Sweep() end
        Queue();return
    end
    if Q.StripOn() then
        if event=='PLAYER_SWING' then Q.LearnAuto();Q.Sweep()
        elseif event=='UNIT_ATTACK_SPEED' then Q.Sweep()
        elseif event=='STOP_AUTOREPEAT_SPELL' then Q.learn.last=nil;Q.Sweep() end
        if event=='UNIT_SPELLCAST_START' or event=='UNIT_SPELLCAST_SUCCEEDED' or event=='UNIT_SPELLCAST_INTERRUPTED' then Queue() end
    end
    if event=='PLAYER_SWING' or event=='START_AUTOREPEAT_SPELL' or event=='STOP_AUTOREPEAT_SPELL' then Queue() end
end
local function OnEvent(event,a1,a2,a3)
    if event=='UNIT_SPELLCAST_SUCCEEDED' then
        if a1=='player' and Number(a3) then OwnCast(a3,Now()) end
    elseif event=='SPELL_UPDATE_COOLDOWN' then OnCooldownEvent(a1,a2)
    elseif event=='SPELLS_CHANGED' then X.RefreshKnown();ReadCooldowns(false);ReadMark()
    elseif event=='PLAYER_REGEN_DISABLED' then
        combat,combatAt=true,Now()
        ProcReset() -- a strike already usable at the pull is no edge (B7R-06)
        NS.UseSwingClocks(KEY,OnSwing,true) -- with the movement edges (G-NEW-22C Part 2)
        AuraEvent(false)
    elseif event=='PLAYER_REGEN_ENABLED' then
        if combatAt then Learn(Now()-combatAt) end
        combat,combatAt=false,nil
        Q.blind=false
        ProcReset()
        anon.unknown,anon.mark,anon.sting,anon.lacerate=false,nil,nil,nil
        NS.UseSwingClocks(KEY,nil)
        state.standDown=StandDown()
        AuraEvent(true);ReadMark()
    elseif event=='PLAYER_TARGET_CHANGED' then
        local _,secret=TargetGUID()
        if secret then
            anon.mark,anon.sting,anon.lacerate=nil,nil,nil
            if combat then anon.unknown=true end
        end
        RangeJob(HostileTarget())
        if Sensing() then Sense() end
        ReadMark()
    elseif event=='PLAYER_ENTERING_WORLD' then
        state.standDown=StandDown();X.RefreshKnown();ReadCooldowns(false);ReadMark()
    end
    Queue()
end
X.OnEvent=OnEvent
-- The mob turning (UNIT_TARGET on the target) and threat changes (A3.1): re-read, then evaluate.
local function OnSense() Sense();Queue() end
local EVENTS={'PLAYER_REGEN_DISABLED','PLAYER_REGEN_ENABLED','PLAYER_TARGET_CHANGED','PLAYER_ENTERING_WORLD',
    'SPELLS_CHANGED','SPELL_UPDATE_COOLDOWN','SPELL_UPDATE_USABLE'}
local registered=false
local function RegisterUnlock()
    if registered or not (EUI.MakeUnlockElement and EUI.RegisterUnlockElements) then return end
    registered=true
    EUI:RegisterUnlockElements({EUI.MakeUnlockElement({key=ICON_KEY,label='Next Shot Icon',group='Action Bars',order=650,noResize=true,
        getFrame=function() if IconPart() then LayoutIcon() end;return icon and icon.frame end,
        getSize=function() local s=Settings();return s.size,s.size end,
        isHidden=function() return not (On() and IconPart()) end,
        savePos=function(_,point,relPoint,x,y)
            if not (POINTS[point] and POINTS[relPoint] and NS.SafeNumber(x) and NS.SafeNumber(y)) then return end
            local s=Settings();s.point,s.relPoint,s.x,s.y=point,relPoint,x,y;PlaceIcon()
        end,
        loadPos=function() local p,rp,x,y=IconSpot();return {point=p,relPoint=rp,x=x,y=y} end,
        clearPos=function() local s=Settings();s.point,s.relPoint,s.x,s.y=nil,nil,nil,nil;PlaceIcon() end,
        applyPos=PlaceIcon})},'ForeverRefinements')
end
X.Registered=function() return registered end
local function IconNow() LayoutIcon();if On() and IconPart() then RegisterUnlock() end;PaintIcon(true) end
-- Every setter, profile switch (Profiles.lua) and login. Off releases everything and creates nothing.
function NS.SyncEllesmereNextShot()
    -- G-NEW-33 (G33R-6): the Hunter's Mark Cue re-checks its stand-down at once (X.MarkHome).
    local cues=NS.HunterCues
    if cues and cues.CheckMark then cues.CheckMark() end
    NS.OffAll(KEY)
    NS.UseSwingClocks(KEY,nil)
    RangeJob(false)
    Register()
    if not On() then
        live=false;queued=false;edgeAt=nil;state.edgeAt=nil;gcdEnd=nil
        state.pick,state.name,state.step,state.texture,state.label,state.runner=nil,nil,nil,nil,nil,nil
        sense.zone,sense.aggro,sense.hold=nil,'unknown',false
        ProcReset()
        Light(nil,true)
        NS.CancelAfterCombat(KEY..'.icon')
        Q.blind=false;Q.n=0;state.uncertain,state.autoEdge,state.autoNext=false,false,nil
        if icon then icon.frame:Hide();icon.mark:Hide() end
        if Q.strip then Q.HideStrip() end
        return
    end
    -- G22BR-7: live from a reload or login in combat: a target with no record is uncertain until the fight ends.
    if not live and NS.InCombat() then Q.blind=true end
    live=true
    for _,event in ipairs(EVENTS) do NS.On(event,KEY,OnEvent) end
    NS.On('UNIT_SPELLCAST_SUCCEEDED',KEY,OnEvent,'player')
    -- Amendment A events only while their row is on (A11).
    if MeleeOn() then NS.On('UNIT_TARGET',KEY,OnSense,'target') end
    if Sensing() then NS.On('UNIT_THREAT_SITUATION_UPDATE',KEY,OnSense,'player','pet') end
    combat=NS.InCombat()
    if combat then combatAt=combatAt or Now();NS.UseSwingClocks(KEY,OnSwing,true) end
    state.standDown=StandDown()
    X.RefreshKnown();ReadCooldowns(false)
    AuraEvent(true);ReadMark()
    ProcReset();Sense()
    RangeJob(HostileTarget())
    Light(litName,true) -- a changed style or display redraws
    NS.AfterCombat(KEY..'.icon',IconNow)
    if not IconPart() and icon then icon.frame:Hide();icon.mark:Hide();if Q.strip then Q.HideStrip() end end
    Queue()
end
end

-------------------------------------------------------------------------------
-- Header part (P5, N1-N9): four mock buttons with real icons (Hunter's Mark, Serpent Sting, Summon Hawk,
-- Arcane Shot), a fifth with Melee Mode on (Raptor Strike, or Mongoose Bite with Proc Queue on: the proc takes
-- the front) and the mock centre icon, with the Expected Damage bar under it (a runner-up tick on the Summon
-- Hawk sample, where value decides). The eye adds the highlight (N8); the sample pick changes per tab visit
-- (N7); master off: a dark "Disabled" overlay (N5). Made once per header box; repaints create nothing.
-- Amendment B (B6): the mock centre icon is a mock strip: two smaller, dimmer forecast slots (Arcane Shot,
-- Multi-Shot) per Queue Length, with Show Auto Shot an Auto Shot slot between them with a paused half sweep, and on
-- sample 1 (the Hunter's Mark sample) a grey half-size Mark in front: the uncertain Mark beside the Mark it stands for
-- (B6; the B-1 preview nit put it on the Serpent Sting sample).
-------------------------------------------------------------------------------
do -- the header part (A360-01)
local MOCK_IDS={1130,1978,1293241,3044,2973}
local MOCK_PROC=1495
-- Mock values for the bar: none for the Mark; the hawk sample shows Arcane Shot as its runner-up.
local MOCK_VALUE={false,110,80,65,60}
local MOCK_RUNNER={false,false,65,false,false}
local PREVIEW_MAP={buttons={'NEXT SHOT','Highlight Style'},icon={'CENTER ICON','Icon Size'},master={'NEXT SHOT','Next Shot Advisor'},
    melee={'MELEE AND THREAT','Melee Mode'},value={'CENTER ICON','Expected Damage'},strip={'CENTER ICON','Queue Length'},
    auto={'CENTER ICON','Show Auto Shot'}}
X.PREVIEW_MAP=PREVIEW_MAP
local pv={boxes=setmetatable({},{__mode='k'}),sample=0}
local MOCK=32
-- The mock strip (B6): [uncertain Mark] icon, forecast 1, Auto Shot, forecast 2 by Queue Length and Show Auto Shot;
-- mirrored for Growth Left. Returns its width.
function Q.PaintMockStrip(box,s,on,pre,x0)
    local ic,ms=box.icon,box.strip
    ms.q1:Hide();ms.q2:Hide();ms.auto:Hide();ms.pm:Hide()
    ic:ClearAllPoints()
    if not on then ic:SetPoint('LEFT',box,'LEFT',x0,0);return 0 end
    local big=MOCK+8
    local small,half=math.floor(big*s.queueScale/100+.5),math.floor(big/2+.5)
    local seq,n=ms.seq,0
    if pre then n=n+1;seq[n]=ms.pm end
    n=n+1;seq[n]=ic
    if s.queue>=2 then n=n+1;seq[n]=ms.q1 end
    if Q.AutoEff(s) then n=n+1;seq[n]=ms.auto end
    if s.queue>=3 then n=n+1;seq[n]=ms.q2 end
    local right=s.grow~='left'
    local x=x0
    for i=1,n do
        local f=right and seq[i] or seq[n+1-i]
        local size=(f==ic and big) or (f==ms.pm and half) or small
        f:SetSize(size,size);f:ClearAllPoints();f:SetPoint('LEFT',box,'LEFT',x,0)
        f:SetAlpha((f==ms.q1 or f==ms.q2) and s.iconAlpha*s.queueAlpha or s.iconAlpha)
        f:Show();x=x+size+Q.GAP
    end
    return x-x0
end
local function PaintPreview()
    local box=pv.box
    if not box then return 0 end
    local s=Settings()
    local on=s.enabled==true
    local show=on and previewOn
    local r,g,b,a=Tint()
    local count=MeleeOn() and 5 or 4
    if pv.sample>count then pv.sample=1 end -- the melee sample went with Melee Mode
    for i,m in ipairs(box.mocks) do
        local id=(i==5 and ProcsOn()) and MOCK_PROC or MOCK_IDS[i]
        m.tex:SetTexture(SpellTexture(id))
        if i<=count then m:Show() else m:Hide() end
        local want=show and ButtonPart() and i==pv.sample
        local hf=m.assisted
        if hf then
            if want and Host()=='assisted' then
                hf.Flipbook:SetVertexColor(r,g,b);hf:SetAlpha(a);hf:Show()
                if hf.Flipbook.Anim then hf.Flipbook.Anim:Play() end
            else
                if hf.Flipbook.Anim then hf.Flipbook.Anim:Stop() end
                hf:Hide()
            end
        end
        -- LT-060 (N4): the glow styles draw on the mock's own wrapper at the Highlight Opacity, as the live path does
        -- (ActionButtons.lua Start: the wrapper's alpha, then the glow on it; Ellesmere's engine owns its host's alpha).
        local glow=want and Host()~='assisted'
        local gw=m.glowWrap
        if glow then gw:SetAlpha(a);gw:Show() end
        if m.glowOn or glow then
            m.glowOn=glow or nil
            if NS.ApplyEllesmereGlow then NS.ApplyEllesmereGlow(gw,s,'nextShotGlow',MOCK,MOCK,glow) end
        end
        if not glow then gw:Hide() end
    end
    local ic=box.icon
    local x0=count*(MOCK+8)+16
    local w=Q.PaintMockStrip(box,s,show and IconPart(),pv.sample==1,x0)
    box:SetWidth(x0+math.max(w,MOCK+8))
    local bar=ic.bar
    if show and IconPart() then
        ic:SetSize(MOCK+8,MOCK+8);ic:SetAlpha(s.iconAlpha)
        ic.tex:SetTexture(SpellTexture((pv.sample==5 and ProcsOn()) and MOCK_PROC or MOCK_IDS[pv.sample]))
        if s.labels==true and pv.sample==1 then ic.label:SetText(LABELS.mark);ic.label:Show() else ic.label:Hide() end
        ic:Show()
        local v=ValueOn() and MOCK_VALUE[pv.sample] or nil
        if v then
            local w,other=MOCK+8,MOCK_RUNNER[pv.sample] or nil
            local top=(other and other>v) and other or v
            local c=Colour()
            bar:SetSize(w,s.barHeight);bar.fill:SetHeight(s.barHeight)
            if bar.fill.SetColorTexture then bar.fill:SetColorTexture(c[1],c[2],c[3],1) end
            bar.fill:SetWidth(w*v/top)
            if other then bar.tick:ClearAllPoints();bar.tick:SetPoint('CENTER',bar,'LEFT',w*other/top,0);bar.tick:SetSize(2,s.barHeight+2);bar.tick:Show()
            else bar.tick:Hide() end
            if s.expected=='number' then bar.num:SetText(tostring(v));bar.num:Show() else bar.num:Hide() end
            bar:Show()
        else bar:Hide() end
    else ic:Hide();bar:Hide() end
    if on then box.off:Hide() else box.off:Show() end
    local owner=pv.owner
    if owner and NS.PreviewPaintBegin then
        NS.PreviewPaintBegin(owner,box:GetParent())
        for i,m in ipairs(box.mocks) do
            if i<=count then NS.PreviewHit(owner,m,on and (i==5 and 'melee' or 'buttons') or 'master',i) end
        end
        if ic:IsShown() then NS.PreviewHit(owner,ic,'icon') end
        local ms=box.strip
        if ms.pm:IsShown() then NS.PreviewHit(owner,ms.pm,'icon') end
        if ms.q1:IsShown() then NS.PreviewHit(owner,ms.q1,'strip',1) end
        if ms.q2:IsShown() then NS.PreviewHit(owner,ms.q2,'strip',2) end
        if ms.auto:IsShown() then NS.PreviewHit(owner,ms.auto,'auto') end
        if bar:IsShown() then NS.PreviewHit(owner,bar,'value') end
        NS.PreviewPaintEnd(owner)
    end
    pv.lit=show and pv.sample or nil -- read by the tests
    return MOCK+40
end
X.PaintPreview=PaintPreview
X.Preview=function() return pv end
function NS.BuildEllesmereNextShotPreview(parent,width)
    if (EUI.IsSearchPrebuild and EUI.IsSearchPrebuild()) or type(parent)~='table' or not parent.CreateTexture then return 0 end
    local box=pv.boxes[parent]
    if not box then
        box=CreateFrame('Frame',nil,parent)
        if box.EnableMouse then box:EnableMouse(false) end
        box:SetSize(4*MOCK+3*8+MOCK+24,MOCK+16)
        box.mocks={}
        for i=1,5 do
            local m=CreateFrame('Frame',nil,box)
            m:SetSize(MOCK,MOCK);m:SetPoint('LEFT',box,'LEFT',(i-1)*(MOCK+8),0)
            m.tex=m:CreateTexture(nil,'ARTWORK');m.tex:SetAllPoints(m)
            if m.tex.SetTexCoord then m.tex:SetTexCoord(.08,.92,.08,.92) end
            if NS.AddEllesmereFrameBorder then NS.AddEllesmereFrameBorder(m) end
            local gw=CreateFrame('Frame',nil,m);gw:SetAllPoints(m) -- LT-060: the glow wrapper, made once
            if gw.EnableMouse then gw:EnableMouse(false) end
            if gw.SetFrameLevel and m.GetFrameLevel then gw:SetFrameLevel((NS.SafeNumber(m:GetFrameLevel()) or 1)+2) end
            gw:Hide();m.glowWrap=gw
            if NS.EllesmereAssistedHighlightAvailable and NS.EllesmereAssistedHighlightAvailable() then
                local ok,hf=pcall(CreateFrame,'Frame',nil,m,'ActionBarButtonAssistedCombatHighlightTemplate')
                if ok and type(hf)=='table' and hf.Flipbook then
                    hf:SetPoint('CENTER',m,'CENTER',0,0);hf:SetSize(MOCK,MOCK);hf.Flipbook:SetSize(MOCK*66/45,MOCK*66/45);hf:Hide()
                    m.assisted=hf
                end
            end
            box.mocks[i]=m
        end
        local ic=CreateFrame('Frame',nil,box)
        ic:SetPoint('LEFT',box,'LEFT',4*(MOCK+8)+16,0)
        ic.tex=ic:CreateTexture(nil,'ARTWORK');ic.tex:SetAllPoints(ic)
        if ic.tex.SetTexCoord then ic.tex:SetTexCoord(.08,.92,.08,.92) end
        if NS.AddEllesmereFrameBorder then NS.AddEllesmereFrameBorder(ic) end
        ic.label=ic:CreateFontString(nil,'OVERLAY');ic.label:SetPoint('TOP',ic,'BOTTOM',0,-2)
        ic.label:SetFont(Read(EUI.GetFontPath,'extras') or 'Fonts\\FRIZQT__.TTF',11,'OUTLINE')
        local bar=CreateFrame('Frame',nil,ic);bar:SetPoint('TOPLEFT',ic,'BOTTOMLEFT',0,-1)
        local bg=bar:CreateTexture(nil,'BACKGROUND');bg:SetAllPoints(bar)
        if bg.SetColorTexture then bg:SetColorTexture(0,0,0,.5) end
        bar.fill=bar:CreateTexture(nil,'ARTWORK');bar.fill:SetPoint('LEFT',bar,'LEFT',0,0)
        bar.tick=bar:CreateTexture(nil,'OVERLAY')
        if bar.tick.SetColorTexture then bar.tick:SetColorTexture(1,1,1,1) end
        bar.num=bar:CreateFontString(nil,'OVERLAY');bar.num:SetPoint('TOP',bar,'BOTTOM',0,-1)
        bar.num:SetFont(Read(EUI.GetFontPath,'extras') or 'Fonts\\FRIZQT__.TTF',10,'OUTLINE')
        bar:Hide();ic.bar=bar
        ic:Hide()
        box.icon=ic
        -- The mock strip (B6), made once per box: Arcane Shot and Multi-Shot forecasts, the Auto Shot slot with a
        -- paused half sweep (Cooldown:Pause), the grey uncertain Mark.
        local function Mock(tex)
            local m=CreateFrame('Frame',nil,box)
            m.tex=m:CreateTexture(nil,'ARTWORK');m.tex:SetAllPoints(m);m.tex:SetTexture(tex)
            if m.tex.SetTexCoord then m.tex:SetTexCoord(.08,.92,.08,.92) end
            if NS.AddEllesmereFrameBorder then NS.AddEllesmereFrameBorder(m) end
            m:Hide()
            return m
        end
        local ms={q1=Mock(SpellTexture(3044)),q2=Mock(SpellTexture(2643)),auto=Mock(Q.autoTex),pm=Mock(SpellTexture(1130)),seq={}}
        if ms.pm.tex.SetDesaturated then ms.pm.tex:SetDesaturated(true) end
        local cd=CreateFrame('Cooldown',nil,ms.auto,'CooldownFrameTemplate');cd:SetAllPoints(ms.auto)
        if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
        if cd.SetDrawBling then cd:SetDrawBling(false) end
        if cd.SetDrawEdge then cd:SetDrawEdge(false) end
        local now=Now()
        cd:SetCooldown(now-1,2)
        if cd.Pause then cd:Pause() end
        ms.cd=cd
        box.strip=ms
        local off=CreateFrame('Frame',nil,box);off:SetAllPoints(box)
        if off.SetFrameLevel and box.GetFrameLevel then off:SetFrameLevel((NS.SafeNumber(box:GetFrameLevel()) or 1)+10) end
        local shade=off:CreateTexture(nil,'OVERLAY');shade:SetAllPoints(off)
        if shade.SetColorTexture then shade:SetColorTexture(0,0,0,.6) end
        local text=off:CreateFontString(nil,'OVERLAY');text:SetPoint('CENTER',off,'CENTER',0,0)
        -- One Disabled overlay across the suite (G-NEW-32 VC-2): size 11 and Ellesmere's word (UnitPreview_Options.lua:1489-1492).
        local word=Read(EUI.L,'Disabled')
        text:SetFont(Read(EUI.GetFontPath,'extras') or 'Fonts\\FRIZQT__.TTF',11,'OUTLINE');text:SetText(type(word)=='string' and word or 'Disabled')
        box.off=off
        pv.boxes[parent]=box
    end
    box:ClearAllPoints();box:SetPoint('TOP',parent,'TOP',0,-12);box:Show()
    pv.box=box
    pv.sample=pv.sample%(MeleeOn() and 5 or 4)+1 -- N7: a new sample per tab visit, never per setting change
    pv.owner=NS.PreviewOwner and NS.PreviewOwner('nextShot','mocks',PREVIEW_MAP) or nil
    local h=PaintPreview()
    return h,type(width)=='number' and width or 300,PaintPreview
end
function X.SetPreview(on)
    previewOn=on==true
    if NS.QueueEllesmereRefresh then NS.QueueEllesmereRefresh() end
end
end

-------------------------------------------------------------------------------
-- Options: Hunter > Cues > NEXT SHOT, CENTER ICON and MELEE AND THREAT (RefinementOptions.lua). Phase 2/3 rows and
-- Dart In (part A-2) are absent until built.
-------------------------------------------------------------------------------
do -- the options (A360-01)
local WHY='Next Shot Advisor'
local WHY_ICON='This option requires Display set to Center Icon or Both.'
local WHY_HAWK='This option requires Summon Hawk to be learned.' -- LT-058: a whole sentence (N26), never wrapped
local WHY_MELEE='This option requires Melee Mode set to In Melee.'
local ASSISTED=-2 -- the Highlight Style value for Blizzard's ring (Ellesmere's own glow types are 0 and up, Match -1)
-- NEXT SHOT's Reset (G22BR-12: its own keys): the display, highlight style, glow keys, color and opacity, the rule
-- choices, Proc Queue and Weave Margin. The centre icon (CENTER ICON) and Melee and Threat keep theirs.
-- F4.R360-RESETS (AGENTS P4): the section Resets keep the switches (Opener Steps, Proc Queue, Show Auto Shot) and the
-- Unlock Mode position of the center icon.
local SWITCHES={opener=true,procs=true,auto=true}
function X.Reset()
    local s=Settings()
    for k in pairs(X.KEYS.next) do if not SWITCHES[k] then s[k]=nil end end
    local drop={}
    for k in pairs(s) do if type(k)=='string' and k:find('^nextShotGlow') then drop[#drop+1]=k end end
    for _,k in ipairs(drop) do s[k]=nil end
    local saved=type(FHKEllesmereDB)=='table' and FHKEllesmereDB.hunterColors
    if type(saved)=='table' then saved[TOKEN]=nil end
    NS.SyncEllesmereNextShot()
end
-- CENTER ICON's Reset (B6): the icon size, opacity and labels, the strip, the Auto Shot color, Expected Damage and Bar
-- Height; Show Auto Shot and the place stay.
function X.ResetIcon()
    local s=Settings()
    for k in pairs(X.KEYS.icon) do if not SWITCHES[k] then s[k]=nil end end
    local saved=type(FHKEllesmereDB)=='table' and FHKEllesmereDB.hunterColors
    if type(saved)=='table' then saved[Q.AUTO_TOKEN]=nil end
    NS.SyncEllesmereNextShot()
end
function Q.Refresh() if NS.QueueEllesmereRefresh then NS.QueueEllesmereRefresh() end end
function Q.Put(k,v) Settings()[k]=v;NS.SyncEllesmereNextShot();Q.Refresh() end
function Q.Pct(label,k,tip)
    return {type='slider',label=label,min=0,max=100,step=1,tooltip=tip,get=function() return math.floor(Settings()[k]*100+.5) end,
        set=function(v) v=NS.SafeNumber(v);if v and v>=0 and v<=100 then Q.Put(k,v/100) end end}
end
function NS.AddEllesmereNextShotOptions(Row)
    local Put,Pct,Refresh=Q.Put,Q.Pct,Q.Refresh
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    local function Off() return not On() end
    -- LT-059 (N28/N32): the button-side controls grey while Display is Center Icon, as the icon side does under Button
    -- Highlight. The Highlight Color also fills the Expected Damage bar, so its swatch stays live while that bar shows.
    local WHY_BUTTON='This option requires Display set to Button Highlight or Both.'
    local WHY_COLOR='This option requires Display set to Button Highlight or Both, or Expected Damage on the Center Icon.'
    local function NoButton() return Off() or not ButtonPart() end
    local function ButtonWhy() return Off() and WHY or WHY_BUTTON end
    local function NoColor() return Off() or not (ButtonPart() or ValueOn()) end
    local function ColorWhy() return Off() and WHY or WHY_COLOR end
    local master={type='toggle',text='Next Shot Advisor',
        tooltip='Lights the hunter button to press next: Hunter\'s Mark first on a new target, the aspect your Aspect Element asks for, then Summon Hawk or Arcane Shot with Serpent Sting when it pays, and Aimed Shot or Multi-Shot when the cast fits before your next Auto Shot. Nothing lit means Auto Shot is doing the work. It never sees target health, mana or auras in combat.',
        getValue=function() return On() end,setValue=function(v) Put('enabled',v==true) end}
    master.preview={tip='Preview the highlight in the header',disabled=Off,disabledTooltip=WHY,
        show=function() X.SetPreview(true) end,hide=function() X.SetPreview(false) end}
    local sw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(TOKEN,'Highlight Color')
    if sw then
        local set=sw.setValue
        sw.getValue=function() local c=Colour();return c[1],c[2],c[3],1 end
        sw.setValue=function(...) set(...);NS.SyncEllesmereNextShot();Refresh() end
        sw.disabled,sw.disabledTooltip=NoColor,ColorWhy
        master.swatches={sw}
    end
    master.cog={title='Next Shot Advisor',disabled=NoButton,disabledTooltip=ButtonWhy,rows={
        Pct('Highlight Opacity','alpha','The opacity of the highlight on the button.')}}
    local display={type='dropdown',text='Display',values=DISPLAYS,order=DISPLAY_ORDER,disabled=Off,disabledTooltip=WHY,
        tooltip='Where the next shot shows: on its action button, as an icon near the center of the screen, or both. Sending the pet, the shots coming next, the Auto Shot and a Hunter\'s Mark the advisor is unsure about show on the icon only.',
        getValue=function() return Settings().display end,setValue=function(v) if DISPLAYS[v] then Put('display',v) end end}
    Row(master,display)
    -- Highlight Style: Blizzard's suggestion ring (where the client has it), else Ellesmere's glow row (G22R-4).
    local style=NS.EllesmereGlowRow and NS.EllesmereGlowRow('Next Shot',Settings,function() NS.SyncEllesmereNextShot();Refresh() end,
        {prefix='nextShotGlow',disabled=NoButton,why=ButtonWhy,tooltip='How the next button is lit. Assisted is Blizzard\'s suggestion ring; Match Action Bars follows the Ellesmere action bars proc glow; any other style is your own, with its color and Pixel Glow settings beside it.'})
    if style then
        style.text='Highlight Style'
        local ring=NS.EllesmereAssistedHighlightAvailable and NS.EllesmereAssistedHighlightAvailable()
        if ring then
            style.values[ASSISTED]='Assisted'
            table.insert(style.order,1,ASSISTED)
            local get,set=style.getValue,style.setValue
            style.getValue=function() if Settings().style=='assisted' then return ASSISTED end;return get() end
            style.setValue=function(v)
                if v==ASSISTED then Put('style','assisted');return end
                Settings().style='glow';set(v)
            end
            local site=style.glowSite
            if type(site)=='table' then
                local dis=site.disabled
                site.disabled=function() return Settings().style=='assisted' or (type(dis)=='function' and dis()) end
            end
        end
    else
        style={type='dropdown',text='Highlight Style',values={assisted='Assisted',glow='Proc Glow'},order={'assisted','glow'},
            disabled=NoButton,disabledTooltip=ButtonWhy,tooltip='How the next button is lit.',
            getValue=function() return Settings().style end,setValue=function(v) if CHOICES.style[v] then Put('style',v) end end}
    end
    local margin={type='slider',text='Weave Margin',min=0,max=500,step=1,disabled=Off,disabledTooltip=WHY,
        tooltip='Aimed Shot and Multi-Shot light only when the cast ends at least this many milliseconds before your next Auto Shot, so they never delay it.',
        getValue=function() return Settings().margin end,
        setValue=function(v) v=NS.SafeNumber(v);if v and v>=0 and v<=500 then Put('margin',math.floor(v+.5)) end end}
    -- B6: Highlight Style | Weave Margin (moved from row 5; Icon Size and Expected Damage moved to CENTER ICON).
    Row(style,margin)
    local sting={type='dropdown',text='Serpent Sting',values=STINGS,order=STING_ORDER,disabled=Off,disabledTooltip=WHY,
        tooltip='Long Fights Only: Serpent Sting lights on elites, rare elites and bosses, and on other mobs when your usual fight lasts long enough for the Sting to beat an Arcane Shot. Never at rank 1 (it loses to Arcane Shot). With Summon Hawk or Arcane Shot also ready, the Sting comes first only at ranks where its ticks out-damage that shot over time; otherwise it fills the next global cooldown while their cooldown runs. It lights again only after your Sting on that target has run out.',
        getValue=function() return Settings().sting end,setValue=function(v) if STINGS[v] then Put('sting',v) end end}
    local function NoHawk() return Off() or (rank.hawk or 0)==0 end
    local hawk={type='dropdown',text='Summon Hawk',values=HAWKS,order=HAWK_ORDER,disabled=NoHawk,
        disabledTooltip=function() return Off() and WHY or WHY_HAWK end,
        tooltip='When A Slot Is Free: Summon Hawk takes the shared cooldown from Arcane Shot while fewer than two of your hawks are out. Never: Arcane Shot always.',
        getValue=function() return Settings().hawk end,setValue=function(v) if HAWKS[v] then Put('hawk',v) end end}
    Row(sting,hawk)
    -- Amendment A (A-1) row: Proc Queue beside Opener Steps (A10 row 4).
    local function NoMelee() return Off() or not MeleeOn() end
    local procs={type='toggle',text='Proc Queue',disabled=NoMelee,disabledTooltip=function() return Off() and WHY or WHY_MELEE end,
        tooltip='In melee, Mongoose Bite and Counterattack go first once they become usable during the fight (after a dodge or a parry). Mana coming back does not count. Needs Melee Mode.',
        getValue=function() return Settings().procs==true end,setValue=function(v) Put('procs',v==true) end}
    Row({type='toggle',text='Opener Steps',disabled=Off,disabledTooltip=WHY,
        tooltip='Before the shots: Hunter\'s Mark first on a new target (elites always, other mobs on longer fights), the aspect your Aspect Element asks for (with it on), and on the center icon, sending your pet in (unless the Pet Idle Cue is on). Off also hides the grey Hunter\'s Mark on the center icon.',
        getValue=function() return Settings().opener~=false end,setValue=function(v) Put('opener',v==true) end},procs)
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Next Shot',X.Reset,
        'Restores the display, highlight style, color and opacity, the Serpent Sting and Summon Hawk choices and Weave Margin. Next Shot Advisor, Opener Steps, Proc Queue, the Center Icon and the Melee and Threat settings stay as they are.',
        {'Next Shot Advisor','Opener Steps','Proc Queue'})
    if reset then reset.solo=true end
    Row(reset or blank,blank)
end
-- Hunter > Cues > CENTER ICON (Amendment B, B6): its own element section after NEXT SHOT. Every half is greyed with
-- the master's name while it is off, and with WHY_ICON while Display is Button Highlight.
function NS.AddEllesmereNextShotIconOptions(Row)
    local Put,Pct,Refresh=Q.Put,Q.Pct,Q.Refresh
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    local function NoIcon() return not On() or not IconPart() end
    local function IconWhy() return not On() and WHY or WHY_ICON end
    -- RU-B10-05 (N26, N28, N32): a control that needs a second choice names it once the Display reason is met.
    local function NoQueue() local q=Settings().queue;return NoIcon() or not (q==2 or q==3) end
    local function QueueWhy() return NoIcon() and IconWhy() or 'This option requires Queue Length set to 2 or 3.' end
    local size={type='slider',text='Icon Size',min=24,max=64,step=1,disabled=NoIcon,disabledTooltip=IconWhy,
        tooltip='The size of the center icon, in pixels. A small grey Hunter\'s Mark in front of it means the advisor cannot tell whether your target is marked (in a group, after a reload in a fight, or when the mark cannot be read); it is never lit, and Opener Steps off hides it. Move it in Unlock Mode (Next Shot Icon).',
        getValue=function() return Settings().size end,
        setValue=function(v) v=NS.SafeNumber(v);if v and v>=24 and v<=64 then Put('size',math.floor(v+.5)) end end}
    size.cog={title='Center Icon',disabled=NoIcon,disabledTooltip=IconWhy,rows={
        Pct('Icon Opacity','iconAlpha','The opacity of the center icon.'),
        {type='toggle',label='Step Labels',tooltip='One word under the icon for the opener steps: Mark, Aspect, Pet.',
            get=function() return Settings().labels==true end,set=function(v) Put('labels',v==true) end}}}
    size.move={title='Center Icon Position',disabled=NoIcon,disabledTooltip=IconWhy,rows={},footer={unlockKey=ICON_KEY}}
    local queue={type='dropdown',text='Queue Length',values=Q.QUEUES,order=Q.QUEUE_ORDER,disabled=NoIcon,disabledTooltip=IconWhy,
        tooltip='The first icon is what to press now; 2 or 3 add smaller, dimmer icons after it for what is likely to come next. They can change as the fight does, and they do not know your mana. Only the first is lit on your bars. Off shows one icon.',
        getValue=function() return Settings().queue end,setValue=function(v) if Q.QUEUES[v] then Put('queue',v) end end}
    queue.cog={title='Queue',disabled=NoQueue,disabledTooltip=QueueWhy,rows={
        {type='slider',label='Queue Size',min=50,max=100,step=1,tooltip='The size of the icons after the first, as a share of the Icon Size.',
            get=function() return Settings().queueScale end,
            set=function(v) v=NS.SafeNumber(v);if v and v>=50 and v<=100 then Put('queueScale',math.floor(v+.5)) end end},
        Pct('Queue Opacity','queueAlpha','The opacity of the icons after the first.'),
        {type='dropdown',label='Growth',values=Q.GROWS,order=Q.GROW_ORDER,tooltip='The side the icons after the first grow to.',
            get=function() return Settings().grow end,set=function(v) if Q.GROWS[v] then Put('grow',v) end end}}}
    Row(size,queue)
    -- G-NEW-33 (G33R-1): greyed while its home draws the Auto Shot, with that home's label; the saved choice stays.
    local function NoAuto() return NoIcon() or Q.AutoHome()~=nil end
    local function AutoWhy() return NoIcon() and IconWhy() or 'This option requires '..tostring(Q.AutoHome())..' to be disabled' end
    local auto={type='toggle',text='Show Auto Shot',disabled=NoAuto,disabledTooltip=AutoWhy,
        tooltip='An Auto Shot icon in the order of your presses. It fills up towards your next Auto Shot, and its edge takes the Auto Shot Color while the shot aims or is late. Instant shots sit before it; Aimed Shot and Multi-Shot only after it. With nothing to press it is the big icon.',
        getValue=function() return Settings().auto==true end,setValue=function(v) Put('auto',v==true) end}
    local asw=NS.EllesmereColorSwatch and NS.EllesmereColorSwatch(Q.AUTO_TOKEN,'Auto Shot Color')
    if asw then
        local set=asw.setValue
        asw.getValue=function() local c=Colour(Q.AUTO_TOKEN);return c[1],c[2],c[3],1 end
        asw.setValue=function(...) set(...);NS.SyncEllesmereNextShot();Refresh() end
        asw.disabled=function() return NoAuto() or Settings().auto~=true end
        asw.disabledTooltip=function() return NoAuto() and AutoWhy() or 'Show Auto Shot' end
        auto.swatches={asw}
    end
    local expected={type='dropdown',text='Expected Damage',values=EXPECTS,order=EXPECT_ORDER,disabled=NoIcon,disabledTooltip=IconWhy,
        tooltip='A thin bar under the center icon for the damage the pick is expected to deal, from your spell ranks and your weapon damage (read out of combat). A tick marks the other shot where damage decided the pick: Summon Hawk over Arcane Shot, Aimed Shot over Multi-Shot. Bar and Number adds the number. It never says whether the shot kills.',
        getValue=function() return Settings().expected end,setValue=function(v) if EXPECTS[v] then Put('expected',v) end end}
    expected.cog={title='Expected Damage',disabled=function() return NoIcon() or Settings().expected=='none' end,
        disabledTooltip=function() return NoIcon() and IconWhy() or 'This option requires Expected Damage set to Bar or Bar and Number.' end,rows={
        {type='slider',label='Bar Height',min=2,max=12,step=1,tooltip='The height of the bar, in pixels.',
            get=function() return Settings().barHeight end,
            set=function(v) v=NS.SafeNumber(v);if v and v>=2 and v<=12 then Put('barHeight',math.floor(v+.5)) end end}}}
    Row(auto,expected)
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('Center Icon',X.ResetIcon,
        'Restores the icon size, opacity, step labels, Queue Length, Queue Size, Queue Opacity, Growth, the Auto Shot color, Expected Damage and Bar Height. Show Auto Shot, the icon position and the other Next Shot settings stay as they are.',
        {'Show Auto Shot'})
    if reset then reset.solo=true end
    Row(reset or blank,blank)
end
-- Hunter > Cues > MELEE AND THREAT (G22AR-8): Melee Mode | Threat Guard. Both are switches, so the section has no Reset
-- (toggle-only, H-41 s5; F4.R360-RESETS): the Hunter row's Reset covers it.
function NS.AddEllesmereNextShotMeleeOptions(Row)
    local function Off() return not On() end
    local function Put(k,v) Settings()[k]=v;NS.SyncEllesmereNextShot();if NS.QueueEllesmereRefresh then NS.QueueEllesmereRefresh() end end
    local mode={type='dropdown',text='Melee Mode',values=MELEES,order=MELEE_ORDER,disabled=Off,disabledTooltip=WHY,
        tooltip='In Melee: when the target is in melee range (your swing range), the melee strike to press next: Raptor Strike for your next swing, Intimidation when the mob is on you, Lacerate on longer fights, Summon Hawk when a slot is free. Between 5 and 8 yards: Summon Hawk, else Intimidation when the mob is on you. It never asks you to step in or out. Off: shots only.',
        getValue=function() return Settings().melee end,setValue=function(v) if MELEES[v] then Put('melee',v) end end}
    local guard={type='toggle',text='Threat Guard',disabled=Off,disabledTooltip=WHY,
        tooltip='While your pet holds the mob and your threat reaches 80% of what would pull it, or your threat cannot be read, Aimed Shot and Multi-Shot stay unlit so you do not pull the mob off your pet. Instant shots still light. Does nothing against players.',
        getValue=function() return Settings().guard==true end,setValue=function(v) Put('guard',v==true) end}
    Row(mode,guard)
end
end

NS.On('PLAYER_LOGIN','nextShot.boot',function() NS.Off('PLAYER_LOGIN','nextShot.boot');NS.SyncEllesmereNextShot() end)
