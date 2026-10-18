if EUI_CLIENT_BLOCKED then return end
-- Hunter warnings (F1.4, 2026-10-08; AGENTS.md P8: "class specific files should be class specific").
-- Moved out of Warnings.lua as they were: the Cheetah / Pack combat warning, Pet Food and Feed Pet,
-- Pet Level and the Frenzy (Tranquilizing Shot) warning. They plug into the warning lane engine
-- (Warnings.lua, NS.EllesmereWarnings.RegisterFeature): same settings keys (warnings.aspects,
-- .petFood, .petFoodLow, .feed, .feedContent, .petLevel, .petLevelGap, .tranq), lanes and rows. The
-- warnings several classes share (ammo, talents, missing pet, Pet On Passive) stay in Warnings.lua.
-- Other classes load nothing. The Mend Range Warning is retired (H-57 Amendment A, F4.H6a): pet health
-- is secret on Forever 70338; the Pet Health Cue shows a far, low pet on the element.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
local W=NS and NS.EllesmereWarnings
if not EUI or not W or not W.RegisterFeature or not W.kit then return end -- F8.RR-01 (F1 SAFE RS-04): no kit, no hunter part
do
    local ok,_,class=pcall(UnitClass,'player')
    if ok and type(class)=='string' and class~='HUNTER' then return end
end
local K=W.kit
local Read,Public,Number,Show,Hide,AwayFor,PetAlive,Hunter=K.Read,K.Public,K.Number,K.Show,K.Hide,K.AwayFor,K.PetAlive,K.Hunter
local RED,AMBER=K.RED,K.AMBER

-------------------------------------------------------------------------------
-- Aspects: never infer a warning from restricted or missing reads.
-------------------------------------------------------------------------------
local function PlayerAura(id)
    local aura=Read(C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID,id)
    return type(aura)=='table'
end
-- Cheetah / Pack Combat Warning (bug 2026-10-07, "No Cheetah warning when in combat"). It stood
-- down whenever the Aspect Element was on, but a Mouseover element is invisible in combat, so
-- nothing warned. It now stands down only while the element shows the danger itself
-- (AspectBar.lua A.CoversCombatWarning), and reads the aspect through the element's tracker:
-- by name for every rank, the last readable aspect kept through a restricted (secret) combat
-- read, a successful aspect cast taken as the switch. Combat follows the REGEN events, which
-- fire before InCombatLockdown() turns true.
local aspectTrack
local aspectCombat=nil
local function AspectCombat()
    if aspectCombat~=nil then return aspectCombat end
    return Read(InCombatLockdown)==true
end
local function ElementCovers()
    local A=NS.AspectAdvisor
    if type(A)~='table' or type(A.CoversCombatWarning)~='function' then return false end
    local ok,v=pcall(A.CoversCombatWarning)
    return ok and v==true
end
local function TravelAspect()
    local A=NS.AspectAdvisor
    if type(A)=='table' and type(A.Track)=='function' and type(A.NewTracker)=='function' then
        aspectTrack=aspectTrack or A.NewTracker()
        local ok,key,ready=pcall(A.Track,aspectTrack,AspectCombat())
        return ok and ready and key or nil
    end
    -- Without the element module (stripped installs, tests): the base spell IDs.
    if PlayerAura(13159) then return 'pack' elseif PlayerAura(5118) then return 'cheetah' end
end
local function CheckAspects()
    local s=NS.EllesmereWarningSettings()
    if not s.aspects or not Hunter() or ElementCovers() then Hide('aspects');return end
    -- Read out of combat too: the read a restricted combat read keeps.
    local key=TravelAspect()
    if not AspectCombat() then Hide('aspects');return end
    if key=='pack' then Show('aspects','Aspect of the Pack - Combat',RED,nil,true)
    elseif key=='cheetah' then Show('aspects','Aspect of the Cheetah - Combat',RED,nil,true)
    else Hide('aspects') end
end
-- A successful aspect cast while the read is restricted (UNIT_SPELLCAST_SUCCEEDED, player).
local function AspectCast(spellID)
    local A=NS.AspectAdvisor
    if not aspectTrack or type(A)~='table' or type(A.TrackCast)~='function' then return false end
    local ok,changed=pcall(A.TrackCast,aspectTrack,spellID)
    return ok and changed==true
end

-- No / Low Pet Food (plan 10.3 item 5): out of combat, from PetFood.lua's cached edible count.
-- H-NEW-7 (F5.H7): it settles after a short notice (K.Settle) and the Pet Food Button's count carries the state:
-- caution below the threshold, worry at zero (H7R-1, -5: the editable Colours tokens). No Pet Food never settles
-- while the button is not shown. Buying back to the threshold clears the settled state.
local Settle,Unsettle=K.Settle,K.Unsettle
local function ButtonShown()
    local f=NS.EllesmerePetFoodSettings
    return type(f)=='function' and type(f())=='table' and f().button==true
end
function NS.EllesmerePetFoodTone()
    local s=NS.EllesmereWarningSettings()
    if s.petFood~=true or not NS.EllesmerePetFoodCount then return nil end
    local count=NS.EllesmerePetFoodCount()
    if not Number(count) then return nil end
    if count==0 then return 'worry' end
    if Number(s.petFoodLow) and count<s.petFoodLow then return 'caution' end
    return nil
end
local lastTone
local function CheckPetFood()
    local s=NS.EllesmereWarningSettings()
    local tone=NS.EllesmerePetFoodTone()
    if tone~=lastTone then lastTone=tone;if NS.RepaintEllesmerePetFoodButton then NS.RepaintEllesmerePetFoodButton() end end
    if s.petFood~=true then Unsettle('petFood') end
    -- F4.CUT-1 (cut list H11, F8.TOF-4): ToppedOff Forever reminds about pet food out of combat; ours stands down while it is loaded.
    if s.petFood~=true or not Hunter() or Read(InCombatLockdown)~=false or not PetAlive() or not NS.EllesmerePetFoodCount or AwayFor('bought') or (NS.EllesmereToppedOffLoaded and NS.EllesmereToppedOffLoaded()) then Hide('petFood');return end
    if NS.HunterTalents and Read(NS.HunterTalents.Has,'loneWolf')==true then Hide('petFood');return end
    if Read(C_SpellBook and C_SpellBook.IsSpellKnown,6991)~=true and Read(_G.IsPlayerSpell,6991)~=true then Hide('petFood');return end
    local count=NS.EllesmerePetFoodCount()
    if count==0 then
        if not ButtonShown() then Unsettle('petFood');Show('petFood','No Pet Food',AMBER)
        elseif Settle('petFood','none') then Show('petFood','No Pet Food',AMBER) else Hide('petFood') end
    elseif Number(s.petFoodLow) and count<s.petFoodLow then
        if Settle('petFood','low') then Show('petFood','Low Pet Food ('..count..')',AMBER) else Hide('petFood') end
    else Unsettle('petFood');Hide('petFood') end
end
NS.CheckEllesmerePetFood=CheckPetFood
local feedQueued,feedEpoch=false,0
local FEED_KEY='warnings.feed'
-- G-NEW-33 (DD:96): Pet Happiness Bar Color on Ellesmere's pet frame carries happiness; without UnitRefinements no home.
local function BarHome() local f=NS.EllesmerePetMoodBarHome;return f and f()==true or false end
local function CheckPetFeed()
    local s=NS.EllesmereWarningSettings()
    -- F4.CUT-1 (cut list H11, F8.TOF-4): the same for Feed Pet.
    if s.feed~=true or not Hunter() or Read(InCombatLockdown)~=false or not PetAlive() or (NS.EllesmereToppedOffLoaded and NS.EllesmereToppedOffLoaded()) or
        Read(UnitIsDeadOrGhost,'player')~=false or Read(IsMounted)~=false or Read(UnitOnTaxi,'player')~=false or
        Read(UnitHasVehicleUI,'player')~=false then Hide('feed');return end
    if NS.HunterTalents and Read(NS.HunterTalents.Has,'loneWolf')==true then Hide('feed');return end
    if Read(C_SpellBook and C_SpellBook.IsSpellKnown,6991)~=true and Read(_G.IsPlayerSpell,6991)~=true then Hide('feed');return end
    local mood=Read(C_PetInfo and C_PetInfo.GetPetHappiness)
    -- G-NEW-33 2.3: the pet bar colour is the glance home (DD:96, UnitRefinements.lua) and the Pet Food Button's
    -- Hunger Glow the act-now while it would light (G33R-2, PetFood.lua); asked only when a line would show.
    local F=NS.PetFood
    if Number(mood) and (mood==1 or mood==2 and s.feedContent==true) and (BarHome() or F and F.HungerGlowCovers and F.HungerGlowCovers()) then Hide('feed')
    elseif Number(mood) and mood==1 then Show('feed','Feed Pet (Unhappy)',RED,true)
    elseif Number(mood) and mood==2 and s.feedContent==true then Show('feed','Feed Pet (Content)',AMBER,true)
    else Hide('feed') end
end
NS.CheckEllesmerePetFeed=CheckPetFeed -- G-NEW-33: PetFood.lua re-checks it when the food or the Hunger Glow changes
local function FeedRefresh(token) if token==feedEpoch then feedQueued=false;CheckPetFeed() end end
local function FeedEvent(_,unit)
    if not Public(unit) or unit and unit~='player' and unit~='pet' or feedQueued then return end
    feedQueued=true;local token=feedEpoch
    if C_Timer and C_Timer.After then C_Timer.After(0,function() FeedRefresh(token) end) else FeedRefresh(token) end
end
local function SyncPetFeed()
    feedEpoch=feedEpoch+1;feedQueued=false
    NS.OffAll(FEED_KEY)
    if NS.EllesmereWarningSettings().feed==true and Hunter() then
        for _,event in ipairs({'UNIT_HAPPINESS','UNIT_FLAGS'}) do NS.On(event,FEED_KEY,FeedEvent,'pet','player') end
        NS.On('UNIT_PET',FEED_KEY,FeedEvent,'player')
        for _,event in ipairs({'PLAYER_ENTERING_WORLD','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED','SPELLS_CHANGED',
            'PLAYER_MOUNT_DISPLAY_CHANGED','PLAYER_CONTROL_GAINED','PLAYER_CONTROL_LOST'}) do
            if not C_EventUtils or Read(C_EventUtils.IsEventValid,event)==true then NS.On(event,FEED_KEY,FeedEvent) end
        end
    end
    CheckPetFeed()
end

-- Pet level behind yours (review H6): out of combat, from public unit levels only.
-- A 10 s notice (review S14) on login, a new pet and your level-up: the gap is a state that
-- only clears as the pet levels, so it is news only then. The pet XP tooltip keeps it after.
local LEVEL_NOTICE=10
local levelUntil,levelToken,levelKey=nil,0,nil
local CheckPetLevel
-- Once per pet and player level (review R2-17): a loading screen with the same pet is not news.
-- newLevel: PLAYER_LEVEL_UP's own argument (UnitLevel can still be the old level then).
local function PetLevelNotice(newLevel)
    local guid=Read(UnitGUID,'pet')
    if type(guid)~='string' then guid=Read(UnitName,'pet') end
    local mine=Number(newLevel) and newLevel or Read(UnitLevel,'player')
    local key=tostring(guid)..':'..tostring(mine)
    if key==levelKey then return end
    levelKey=key
    local now=GetTime and GetTime() or 0
    levelUntil=now+LEVEL_NOTICE;levelToken=levelToken+1
    local token=levelToken
    if C_Timer and C_Timer.After then C_Timer.After(LEVEL_NOTICE,function() if token==levelToken then levelUntil=nil;CheckPetLevel() end end) end
end
NS.EllesmerePetLevelNotice=PetLevelNotice
CheckPetLevel=function()
    local s=NS.EllesmereWarningSettings()
    local now=GetTime and GetTime() or 0
    if s.petLevel~=true or not Hunter() or Read(InCombatLockdown)~=false or not PetAlive() or not levelUntil or now>=levelUntil or AwayFor('bought') then Hide('petLevel');return end
    local pet,mine=Read(UnitLevel,'pet'),Read(UnitLevel,'player')
    if not Number(pet) or not Number(mine) or pet<=0 or mine<=0 then Hide('petLevel');return end
    local behind=mine-pet
    if behind>=s.petLevelGap then
        Show('petLevel','Pet Level '..pet..' ('..behind..(behind==1 and ' Level' or ' Levels')..' Below You)',AMBER,true)
    else Hide('petLevel') end
end

-- Frenzy on an enemy target is a Tranquilizing Shot call (Magmadar, Flamegor,
-- Chromaggus, Huhuran, Gluth). Quiet until the spell is known; restricted aura
-- reads never produce a warning. H-RET-1 (F4.H3r, HRETR-2): kept until the dev kit probes the boss
-- Frenzy auras on an NPC target in combat (B6 covered only the hunter's own auras and CC).
local function FrenzyAura(aura)
    if type(aura)~='table' then return false end
    local name,dispel=aura.name,aura.dispelName
    return (Public(name) and name=='Frenzy') or (Public(dispel) and dispel=='Enrage')
end
-- R3-5 (/fdk all, live 70338): in combat a by-index read raises an error for addon code on a
-- restricted aura ("Auras cannot be accessed when secret while tainted"). hiddenAt is
-- C_Secrets.ShouldUnitAuraIndexBeSecret: a slot it calls secret is skipped unread (that buff stays
-- unknown, so no warning from it); the others are read. A readable empty slot ends the list.
local function ScanFrenzy(byIndex,hiddenAt)
    for i=1,40 do
        local hidden=hiddenAt and hiddenAt('target',i,'HELPFUL')
        if not hiddenAt or Public(hidden) and hidden==false then
            local aura=byIndex('target',i,'HELPFUL')
            if not Public(aura) or type(aura)~='table' then return false end
            if FrenzyAura(aura) then return true end
        end
    end
    return false
end
local function CheckFrenzy()
    local s=NS.EllesmereWarningSettings()
    if not s.tranq or not Hunter() or not InCombatLockdown() or
        Read(C_SpellBook and C_SpellBook.IsSpellKnown,19801)~=true or Read(UnitCanAttack,'player','target')~=true then
        Hide('tranq');return
    end
    local byIndex=C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    local hiddenAt=C_Secrets and C_Secrets.ShouldUnitAuraIndexBeSecret
    if type(hiddenAt)~='function' then hiddenAt=nil end
    -- One guarded pass over the target's buffs (C29: no pcall per index); an error or a secret
    -- answer ends the pass quietly. Without the slot predicate, restricted auras are not read at all.
    if type(byIndex)=='function' and (hiddenAt or not K.AuraHidden()) then
        local ok,frenzy=pcall(ScanFrenzy,byIndex,hiddenAt)
        if ok and frenzy then Show('tranq','Tranquilizing Shot - Frenzy',RED,nil,true);return end
    end
    Hide('tranq')
end


-------------------------------------------------------------------------------
-- Into the lane engine (Warnings.lua): checks, events, previews and rows.
-------------------------------------------------------------------------------
local ASPECT_EVENTS={'PLAYER_ENTERING_WORLD','UNIT_AURA','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED','UNIT_SPELLCAST_SUCCEEDED'}
local FOOD_EVENTS={'PLAYER_ENTERING_WORLD','BAG_UPDATE_DELAYED','UNIT_PET','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED',
    'MERCHANT_SHOW','MERCHANT_CLOSED','PLAYER_UPDATE_RESTING'} -- the last three: H-NEW-7 (the settle)
local TRANQ_EVENTS={'PLAYER_TARGET_CHANGED','UNIT_AURA','SPELLS_CHANGED','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED'}
local LEVEL_EVENTS={'PLAYER_ENTERING_WORLD','UNIT_PET','UNIT_LEVEL','PLAYER_LEVEL_UP','PLAYER_REGEN_ENABLED','PLAYER_REGEN_DISABLED'}
-- The target's auras (Frenzy) use their own key, so the main key's UNIT_AURA stays player and pet.
local TARGET_KEY='warnings.target'
W.RegisterFeature({
    checks={petFood=CheckPetFood,aspects=CheckAspects,petLevel=CheckPetLevel,frenzy=CheckFrenzy},
    targetAura={frenzy=true},
    Events=function(s,Add)
        if not Hunter() then return false end
        if s.aspects and not ElementCovers() then Add(ASPECT_EVENTS) end
        if s.tranq then Add(TRANQ_EVENTS) end
        if s.petFood then Add(FOOD_EVENTS) end
        if s.petLevel==true then Add(LEVEL_EVENTS) end
        -- Pet food and pet level follow the away policy (review R2-8).
        return s.petFood==true or s.petLevel==true
    end,
    Sync=function(s)
        NS.OffAll(TARGET_KEY)
        if s.tranq and Hunter() then W.Register(TARGET_KEY,'UNIT_AURA','target') end
        SyncPetFeed()
    end,
    OnEvent=function(event,unit,spellID)
        if event=='PLAYER_REGEN_DISABLED' then aspectCombat=true elseif event=='PLAYER_REGEN_ENABLED' then aspectCombat=false
        elseif event=='PLAYER_ENTERING_WORLD' then aspectCombat=nil end
        -- Aspect casts re-check only when they move the restricted aspect read.
        if event=='UNIT_SPELLCAST_SUCCEEDED' then
            if unit=='player' and AspectCast(spellID) then return 'queue' end
            return 'skip'
        end
    end,
    AfterEvent=function(event,unit)
        if (event=='PLAYER_ENTERING_WORLD' or event=='PLAYER_LEVEL_UP' or event=='UNIT_PET' and unit=='player') and
            NS.EllesmereWarningSettings().petLevel==true then PetLevelNotice(event=='PLAYER_LEVEL_UP' and unit or nil) end
        -- Pet food counts change only with the bags or the pet.
        if NS.PetFood and (event=='BAG_UPDATE_DELAYED' or event=='UNIT_PET' and unit=='player') then NS.PetFood.Invalidate(event=='UNIT_PET') end
    end,
    Preview=function(s)
        if s.aspects and not ElementCovers() then Show('aspects','Aspect of the Cheetah - Combat (Preview)',RED) end
        if s.feed==true then Show('feed','Feed Pet (Preview)',AMBER,true) end
        if s.petFood==true then Show('petFood','Low Pet Food (Preview)',AMBER) end
        if s.petLevel==true then Show('petLevel','Pet Level 18 (4 Levels Below You) (Preview)',AMBER,true) end
    end})
-- Talent-gated warnings re-check once the shared talent ranks settle.
if NS.HunterTalents then
    NS.HunterTalents.OnChange(function()
        CheckPetFeed()
        W.FlushSoon()
    end)
end

-- Hunter > Warnings > HUNTER WARNINGS: the hunter's own rows, built for NS.AddEllesmereWarningOptions
-- (s: the live warnings settings; Lane, On, Eye: that builder's row tools).
function NS.EllesmereHunterWarningRows(s,Lane,On,Eye)
    local r={}
    r.aspects=Lane({type='toggle',text='Cheetah / Pack Combat Warning',tooltip='Warns while either movement aspect is active in combat. When Aspect Element is on and visible in combat (Always, In Combat or Only When Wrong), its red edge shows this warning instead; with Mouseover this text warns.',
        getValue=function() return s.aspects end,setValue=function(v) s.aspects=v;NS.SyncEllesmereWarnings() end},'aspects',On('aspects'))
    -- Pet Level (review H6).
    local level={type='toggle',text='Pet Level Warning',tooltip='Out of combat: your pet is the set number of levels or more below you. A pet far behind earns less experience and holds threat poorly.',
        getValue=function() return s.petLevel==true end,setValue=function(v) s.petLevel=v==true;NS.SyncEllesmereWarnings() end}
    level.cog={title='Pet Level',disabled=function() return s.petLevel~=true end,disabledTooltip='Pet Level Warning',rows={
        {type='slider',label='Levels Below You',min=1,max=10,step=1,get=function() return s.petLevelGap end,
            set=function(v) if Number(v) and v>=1 and v<=10 then s.petLevelGap=math.floor(v);W.Flush() end end}}}
    level.preview={tip='Preview the warning',duration=3,hide=NS.EndEllesmereWarningPreviews,disabled=function() return s.petLevel~=true end,disabledTooltip='Pet Level Warning',
        show=function() NS.PreviewEllesmereWarning('petLevel','Pet Level 18 (4 Levels Below You)',AMBER,false,3) end}
    r.level=Lane(level,'petLevel',On('petLevel'))
    r.feed=Lane({type='toggle',text='Feed Pet Warning',tooltip='Out of combat: amber for a content pet and red for an unhappy pet. Quiet for Lone Wolf, missing/dead pets, travel, and unreadable happiness, and while the Pet Food Button\'s Hunger Glow shows it (a glow style picked and food your pet eats in your bags).',
        -- G-NEW-33 (DD:96): greyed while the pet bar colour shows happiness; the saved choice stays.
        disabled=BarHome,disabledTooltip='This option requires Pet Happiness Bar Color to be disabled',
        getValue=function() return s.feed==true end,setValue=function(v) s.feed=v;NS.SyncEllesmereWarnings() end},'feed',On('feed'))
    r.feed.tooltip=NS.EllesmereToppedOffTip and NS.EllesmereToppedOffTip(r.feed.tooltip) or r.feed.tooltip -- F4.CUT-1 (H11)
    r.content={type='toggle',text='Remind When Content',getValue=function() return s.feedContent==true end,setValue=function(v) s.feedContent=v;NS.SyncEllesmereWarnings() end,
        disabled=function() return s.feed~=true or BarHome() end,disabledTooltip=function() return BarHome() and 'This option requires Pet Happiness Bar Color to be disabled' or 'Feed Pet Warning' end}
    local food={type='toggle',text='Pet Food Warning',tooltip='Out of combat: No Pet Food when nothing in your bags is food your pet eats, Low Pet Food below the amount you set. It shows for a few seconds, then again at a vendor or when you enter a town.',
        getValue=function() return s.petFood==true end,setValue=function(v) s.petFood=v;NS.SyncEllesmereWarnings() end}
    food.cog={title='Pet Food Warning',disabled=function() return s.petFood~=true end,disabledTooltip='Pet Food Warning',rows={
        {type='slider',label='Low Pet Food Below',min=0,max=60,step=5,get=function() return s.petFoodLow end,set=function(v) s.petFoodLow=v;W.Flush() end}}}
    food.tooltip=NS.EllesmereToppedOffTip and NS.EllesmereToppedOffTip(food.tooltip) or food.tooltip -- F4.CUT-1 (H11)
    r.food=Lane(food,'petFood',On('petFood'))
    r.tranq=Lane({type='toggle',text='Frenzy Warning',tooltip='In combat, warns when your enemy target has a Frenzy effect. Quiet until you know Tranquilizing Shot. Forever hides most enemy auras from addons in combat, so it shows only for a Frenzy the client lets addons read; whether boss Frenzy effects are readable is still being checked in game.',
        getValue=function() return s.tranq end,setValue=function(v) s.tranq=v;NS.SyncEllesmereWarnings() end},'tranq',On('tranq'))
    Eye(r.aspects,'aspects',On('aspects'),'Aspect of the Cheetah - Combat',RED,true)
    Eye(r.feed,'feed',On('feed'),'Feed Pet',AMBER,false);Eye(r.food,'petFood',On('petFood'),'Low Pet Food',AMBER,false)
    Eye(r.tranq,'tranq',On('tranq'),'Tranquilizing Shot - Frenzy',RED,true)
    return r
end
