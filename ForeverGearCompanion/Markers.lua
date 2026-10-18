-- Forever Gear Companion: optional overlays on public Blizzard frames, held outside those frames.
-- Adapted from AutoGear; CC BY-NC-SA 4.0. See LICENSE.md.
if EUI_CLIENT_BLOCKED then return end
local _,ns=...
local S=ns.Safe
-- Marker identities (their colours come from markerColours or these defaults; text colours are tokens, ns.Colour).
local GREEN,GOLD={0.25,1,0.35},{1,0.78,0.2}
-- An upgrade once you reach its level (review R4-2): the upgrade shape in the Level and Skill Notes color.
local LATER={1,0.78,0.2}
local marks=setmetatable({},{__mode='k'})
local bags=setmetatable({},{__mode='k'})
-- Bag positions holding an upgrade (key bag * 1000 + slot, 0.6.0 E26), from the last marker pass; read
-- by the Ellesmere overlay painter.
local upgradeAt={}
local function Key(bag,slot) return bag*1000+slot end
-- Ellesmere bag buttons its overlay painter has handed us (weak keys; nothing is stored on them).
local overlayHosts=setmetatable({},{__mode='k'})
local WHITE='Interface\\Buttons\\WHITE8X8'
-- Icon styles sit in a corner of the slot; border styles surround it. Pixel Border (0.6.0, E6) is four
-- square edges just outside the slot, for Ellesmere's square skins; Native Border is Blizzard's glow.
local ICON_STYLES={arrow=true,diamond=true,plus=true,coin=true}
ns.MARKER_ICON_STYLES=ICON_STYLES
local textures={pixel=WHITE,border='Interface\\Buttons\\UI-ActionButton-Border',arrow='Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up',
    diamond='Interface\\TargetingFrame\\UI-RaidTargetingIcon_3',plus='Interface\\Buttons\\UI-PlusButton-Up',coin='Interface\\MoneyFrame\\UI-GoldIcon'}
local ANCHORS={TOPLEFT=true,TOPRIGHT=true,BOTTOMLEFT=true,BOTTOMRIGHT=true,CENTER=true}
-- The four Pixel Border edges, created once per marked button (never in combat) and reused.
local EDGE_POINTS={
    {'BOTTOMLEFT','TOPLEFT',-1,0,'BOTTOMRIGHT','TOPRIGHT',1,0},
    {'TOPLEFT','BOTTOMLEFT',-1,0,'TOPRIGHT','BOTTOMRIGHT',1,0},
    {'TOPRIGHT','TOPLEFT',0,0,'BOTTOMRIGHT','BOTTOMLEFT',0,0},
    {'TOPLEFT','TOPRIGHT',0,0,'BOTTOMLEFT','BOTTOMRIGHT',0,0}}
-- GV-5 (F6.GV3): n physical pixels in the button's units: n * EllesmereUI.PP.perfect / GetEffectiveScale (style guide
-- 5c). Without Ellesmere's PP the earlier n units; a missing or zero scale counts as 1.
local NO_EUI={}
local function PhysicalPixels(button,n)
    local EUI=rawget(_G,'EllesmereUI');if type(EUI)~='table' then EUI=NO_EUI end
    local pp=EUI.PP
    local perfect=S.Table(pp) and pp.perfect
    if not (S.Number(perfect) and perfect>0) then return n end
    local scale=S.Read(button.GetEffectiveScale,button)
    if not (S.Number(scale) and scale>0) then scale=1 end
    return n*perfect/scale
end
local function HideEdges(record)
    local e=record.edges
    if e then for i=1,4 do S.Call('marker edge hide',e[i].Hide,e[i]) end end
end
local function PixelEdges(record,button,px,r,g,b,a)
    local e=record.edges
    if not e then
        if S.Read(InCombatLockdown)==true then return false end
        e={}
        for i=1,4 do
            local t=S.Read(button.CreateTexture,button,nil,'OVERLAY')
            if not t then return false end
            S.Call('marker edge',t.SetTexture,t,WHITE)
            -- GEAR3R-4: Gear sizes these itself, so pixel snapping is off (style guide 5c).
            if t.SetSnapToPixelGrid then S.Call('marker edge snap',t.SetSnapToPixelGrid,t,false) end
            if t.SetTexelSnappingBias then S.Call('marker edge bias',t.SetTexelSnappingBias,t,0) end
            e[i]=t
        end
        record.edges=e
    end
    for i=1,4 do
        local t,p=e[i],EDGE_POINTS[i]
        if t.ClearAllPoints then S.Call('marker edge anchors',t.ClearAllPoints,t) end
        S.Call('marker edge size',t.SetSize,t,px,px)
        S.Call('marker edge a',t.SetPoint,t,p[1],button,p[2],p[3]*px,p[4])
        S.Call('marker edge b',t.SetPoint,t,p[5],button,p[6],p[7]*px,p[8])
        S.Call('marker edge colour',t.SetVertexColor,t,r,g,b,a)
        S.Call('marker edge show',t.Show,t)
    end
    return true
end
local function Paint(button,kind,colour)
    if not button then return end
    local record=marks[button]
    if not record then
        if not colour or S.Read(InCombatLockdown)==true then return end
        local texture=S.Read(button.CreateTexture,button,nil,'OVERLAY')
        if not texture then return end
        record={texture=texture,kind=kind};marks[button]=record
        S.Call('marker blend',texture.SetBlendMode,texture,'ADD')
    end
    -- Remembered, so a look change repaints the marks in place without a bag scan (0.6.0, E24).
    record.colour=colour
    local texture=record.texture
    if colour and S.Read(button.IsShown,button)==true then
        local c=ns.Char();local greed=colour==GOLD
        local style=greed and c.greedMarkerStyle or c.markerStyle
        if not textures[style] then style='border' end
        local size=S.Number(c.markerSize) and math.max(8,math.min(48,c.markerSize)) or 18
        local custom=c.markerColours[greed and 'greed' or 'upgrade']
        local rgb=colour
        if colour==LATER then rgb={ns.Colour('skill')}
        elseif S.Table(custom) and S.Number(custom[1]) and S.Number(custom[2]) and S.Number(custom[3]) then rgb=custom end
        local alpha=S.Number(c.markerOpacity) and math.max(0.1,math.min(1,c.markerOpacity)) or 1
        if style=='pixel' then
            S.Call('marker hide',texture.Hide,texture)
            -- One physical pixel of edge per 9 of marker size: 2 at the default 18 (GV-5).
            PixelEdges(record,button,PhysicalPixels(button,math.max(1,math.floor(size/9+0.5))),rgb[1],rgb[2],rgb[3],alpha)
            return
        end
        HideEdges(record)
        local anchor=style=='border' and 'CENTER' or c.markerPosition
        if not ANCHORS[anchor] then anchor='TOPRIGHT' end
        local x,y=S.Number(c.markerOffsetX) and c.markerOffsetX or 0,S.Number(c.markerOffsetY) and c.markerOffsetY or 0
        S.Call('marker texture',texture.SetTexture,texture,textures[style])
        S.Call('marker size',texture.SetSize,texture,style=='border' and size*2.3 or size,style=='border' and size*2.3 or size)
        if texture.ClearAllPoints then S.Call('marker anchors',texture.ClearAllPoints,texture) end
        S.Call('marker anchor',texture.SetPoint,texture,anchor,button,anchor,x,y)
        S.Call('marker colour',texture.SetVertexColor,texture,rgb[1],rgb[2],rgb[3],alpha)
        S.Call('marker show',texture.Show,texture)
    else S.Call('marker hide',texture.Hide,texture);HideEdges(record) end
end
local function Clear(kind)
    for _,record in pairs(marks) do
        if not kind or record.kind==kind then record.colour=nil;S.Call('marker hide',record.texture.Hide,record.texture);HideEdges(record) end
    end
end
-- A marker look changed (style, size, opacity, position, colors): repaint every shown mark in place.
-- No bag scan and no rescoring (0.6.0, E24); bounded by the marks Gear has drawn.
function ns.RepaintMarkers()
    for button,record in pairs(marks) do if record.colour then Paint(button,record.kind,record.colour) end end
end
local function Line(tooltip,key,text,token)
    local r,g,b=ns.Colour(token)
    S.Call(key,tooltip.AddLine,tooltip,text,r,g,b)
end
-- "+2.5 upgrade over Hunting Bow" (review G11: name what it replaces).
local function UpgradeText(delta,reason,replaced)
    if reason=='Fills an empty slot' then return reason end
    local text=('+%.1f upgrade'):format(delta)
    if replaced and S.Text(replaced.name) then text=text .. ' over ' .. replaced.name end
    -- With the Hunter model, scores are in Agility units: also say what that is in damage per second.
    local w=ns.Weights.Current()
    if S.Table(w) and S.Number(w.scale) and w.scale>0 then text=text .. (' (+%.1f DPS)'):format(delta/w.scale) end
    return text
end
local function LaterText(level,delta,reason,replaced) return ('Gear: upgrade at level %d (%s)'):format(level,UpgradeText(delta,reason,replaced)) end
local function ScoreText(worn,score) return ('Gear: %s, score %.1f'):format(worn and 'matches worn gear' or 'not an upgrade',score) end
local REPLACED_NOTE=' - replaced: sell'
local function SkillText(name,skill,cap,gain) return ('%s skill %d/%d: +%.1f more once trained'):format(name,skill,cap,gain) end
-- The lines Gear adds to an item's tooltip, as {key, text, token}; the second value says whether it is
-- an upgrade now. Colors stay tokens, so a color change needs no recompute.
local function Build(link,info)
    local out={}
    local function Add(key,text,token) out[#out+1]={key=key,text=text,token=token} end
    if info.classID==6 and ns.Engine.AmmoVerdict then
        local text,better=ns.Engine.AmmoVerdict(info)
        if text then Add('tooltip ammo','Gear: ' .. text,better and 'upgrade' or 'muted') end
        return out,false
    end
    if not ns.Engine.SLOTS[info.equipLoc] then return out,false end
    local set=ns.Engine.Equipped()
    local delta,target,reason,replaced=ns.Engine.Verdict(info,set)
    local score,known,uncertain=ns.Engine.Score(info)
    local text,colour
    -- The level it becomes usable at: its required level, or 40 for Mail or Plate your class learns then (R360-2).
    local at=ns.Engine.UsableAt(info) or 0
    local later=not delta and at>ns.Level() and (info.usable or info.levelOnly)
    if delta then text='Gear: ' .. UpgradeText(delta,reason,replaced);colour='upgrade'
    elseif later then
        -- Above your level (review G11): what it will be when you reach it, never "blocked".
        local d2,_,r2,rep2=ns.Engine.Verdict(info,set,at)
        if d2 then text=LaterText(at,d2,r2,rep2);colour='skill'
        else text=('Gear: usable at level %d, not an upgrade'):format(at);colour='muted' end
    elseif not info.usable then return out,false -- the client's own red text already says why (review G11: no "blocked" noise)
    else
        local worn=false;for _,entry in pairs(set) do if entry.link==link then worn=true end end
        text=S.Number(score) and ScoreText(worn,score) or 'Gear: score unavailable'
        if reason and reason~='No supported upgrade' then text=text .. ' (' .. reason .. ')' end
        -- Replaced Gear Note (0.5.7, gaps list E-4, off by default): worse than worn in every slot it fits.
        if not worn and ns.Char().markReplaced and ns.Engine.Replaced(info,set) then text=text .. REPLACED_NOTE end
        colour='muted'
    end
    if not known then text=text .. ' [estimate: ' .. (uncertain or 'ability context incomplete') .. ']' end
    -- Weapon skill below your cap: say so, and whether it becomes an upgrade once trained (it trains with use).
    local w=ns.Weights.Current()
    local skillLine
    if ns.HunterModel and S.Table(w) and w.scale and (ns.Engine.RANGED[info.equipLoc] or ns.Engine.MELEE[info.equipLoc]) then
        local slot=ns.Engine.RANGED[info.equipLoc] and 18 or (info.equipLoc=='INVTYPE_WEAPONOFFHAND' and 17 or 16)
        local note=ns.HunterModel.SkillNote(info,slot,w)
        if note and note.gain>0 then
            local itemScore=ns.Engine.Score(info,slot)
            local wornScore=set[slot] and set[slot].score or 0
            local after=S.Number(itemScore) and itemScore+note.gain>wornScore+0.0001
            skillLine=SkillText(note.name,note.skill,note.cap,note.gain)
            if not delta and after then skillLine=skillLine .. ' (upgrade then)' end
        end
    end
    if ns.Char().ignore[info.id] or ns.Char().ignoreLinks[link] then text='Gear: Never Equip' end
    local slots=ns.Engine.Slots(info,ns.Weights.Current())
    if slots then for _,slot in ipairs(slots) do if ns.Char().locked[slot] and #slots==1 then text='Gear: slot locked' end end end
    Add('tooltip line',text,colour)
    -- Applied weapon enchant (0.5.8; player: "state it on the tooltip of an upgrade, it may not be obvious
    -- at first glance"): what the hand's poison, imbue or stone is worth on this weapon, and whether it
    -- decides the comparison.
    if ns.Engine.MELEE[info.equipLoc] and ns.Engine.EnchantEffect and not later and info.usable then
        local hand=target
        if not hand then local _,best=ns.Engine.ScoreGap(info,set);hand=best end
        hand=hand or (info.equipLoc=='INVTYPE_WEAPONOFFHAND' and 17 or 16)
        local fx=ns.Engine.EnchantEffect(info,hand,set)
        if fx then
            local note=("Gear: includes %s at this weapon's speed (%+.1f)"):format(fx.name,fx.value)
            if not fx.wearing and delta and fx.without<=0.0000001 then note=note .. ' - an upgrade only with it re-applied'
            elseif not fx.wearing and not delta and S.Number(fx.without) and fx.without>0.0000001 then note=note .. ' - not an upgrade once it is re-applied' end
            Add('tooltip enchant line',note,'muted')
        end
    end
    if skillLine then Add('tooltip skill line','Gear: ' .. skillLine,'skill') end
    return out,delta~=nil
end
-- Tooltip memo (0.6.0, E25): a hovered bag item is set again every 0.2 s (TOOLTIP_UPDATE_TIME), so the
-- finished lines are kept per item link while nothing they depend on changed: the worn set, the
-- engine's generation (settings, equipment, enchants), the weights and item caches, your level and the
-- Replaced Gear Note toggle.
-- Skill-ups start it over (ns.InvalidateTooltips); a record also expires after a few seconds, and the
-- memo never holds more than a page of items.
local memo,memoCount,memoState={},0,{}
local MEMO_LIMIT,MEMO_TTL=64,5
function ns.InvalidateTooltips() memo,memoCount={},0 end
local function MemoFresh()
    local set=ns.Engine.Equipped()
    local gen,wv,iv,level=ns.Engine.Generation(),ns.Weights.version,ns.Items.version,ns.Level()
    local note=ns.Char().markReplaced==true
    local st=memoState
    if st.set~=set or st.gen~=gen or st.wv~=wv or st.iv~=iv or st.level~=level or st.note~=note then
        memo,memoCount={},0
        st.set,st.gen,st.wv,st.iv,st.level,st.note=set,gen,wv,iv,level,note
    end
end
-- The memo record for a link ({lines, upgrade}); nil and the item record while its data is loading.
local function Lookup(link)
    local info=ns.Items.Read(link)
    if not info then return nil end
    if info.missing then return nil,info end
    MemoFresh()
    local now=S.Time()
    local rec=memo[link]
    if rec and now-rec.time<=MEMO_TTL then return rec,info end
    local lines,upgrade=Build(link,info)
    if not rec then
        memoCount=memoCount+1
        if memoCount>MEMO_LIMIT then memo,memoCount={},1 end
    end
    rec={lines=lines,upgrade=upgrade,time=now}
    memo[link]=rec
    return rec,info
end
ns.TooltipRecord=Lookup
local function AddLine(tooltip,link)
    if not ns.Char().tooltip or not S.Text(link) then return end
    local rec,info=Lookup(link)
    if not rec then
        if info and info.missing then
            Line(tooltip,'tooltip pending','Gear: item data pending','muted')
            -- Once the item arrives, the tooltip is redrawn with the real line (review R4-14).
            if ns.Actions and info.id then ns.Actions.Wait('tooltip',function()
                if type(tooltip.RefreshData)=='function' and S.Read(tooltip.IsShown,tooltip)==true then S.Call('tooltip refresh',tooltip.RefreshData,tooltip) end
            end,nil,nil,{[info.id]=true}) end
        end
        return
    end
    for _,line in ipairs(rec.lines) do Line(tooltip,line.key,line.text,line.token) end
end
ns.AddTooltipLine=AddLine
-- The Markers page preview (0.6.0, E13): the tooltip lines Gear adds, from the same text code, with the
-- Replaced Gear Note when it is on. {text, token} each; colors are read live by the preview.
function ns.SampleTooltipLines()
    local replaced=ns.Char().markReplaced and REPLACED_NOTE or ''
    return {
        {text='Gear: ' .. UpgradeText(2.5,nil,{name='Hunting Bow'}),token='upgrade'},
        {text=ScoreText(false,11.5) .. replaced,token='muted'},
        {text=LaterText(30,1.8,nil,{name='Scout Vest'}),token='skill'},
        {text='Gear: ' .. SkillText('Bows',45,100,0.8),token='skill'}}
end
-- The options preview paints its sample icons with the same code and settings as real markers.
-- which: 'greed' (or true), 'later', else an upgrade.
function ns.PaintSample(button,which)
    Paint(button,'preview',(which==true or which=='greed') and GOLD or which=='later' and LATER or GREEN)
end
-- Comparison tooltips (review R4-13) and Gear's own hidden scanner (review R4-18) get no line.
local function Skip(tooltip)
    if not tooltip then return true end
    if tooltip==rawget(_G,'FHKGearScanTooltip') then return true end
    return tooltip==rawget(_G,'ShoppingTooltip1') or tooltip==rawget(_G,'ShoppingTooltip2')
end
ns.SkipTooltip=Skip
local installed
function ns.InstallMarkers()
    if installed then return end
    local api=TooltipDataProcessor
    if api and Enum and Enum.TooltipDataType and type(api.AddTooltipPostCall)=='function' then
        installed=S.Call('tooltip hook',api.AddTooltipPostCall,Enum.TooltipDataType.Item,function(tooltip)
            if not ns.Char().tooltip and not ns.Char().markBags or Skip(tooltip) then return end
            local _,link=S.Read(tooltip and tooltip.GetItem,tooltip)
            if ns.DiscoverBagButton then ns.DiscoverBagButton(tooltip,link) end
            AddLine(tooltip,link)
        end)
    elseif GameTooltip and type(GameTooltip.HookScript)=='function' then
        installed=S.Call('tooltip hook',GameTooltip.HookScript,GameTooltip,'OnTooltipSetItem',function(tooltip)
            if (ns.Char().tooltip or ns.Char().markBags) and not Skip(tooltip) then
                local _,link=S.Read(tooltip.GetItem,tooltip)
                if ns.DiscoverBagButton then ns.DiscoverBagButton(tooltip,link) end
                AddLine(tooltip,link)
            end
        end)
    end
end
local function VisitChoices(fn)
    local seen={}
    local function Visit(button) if button and not seen[button] and button.type=='choice' then seen[button]=true;fn(button) end end
    local rewards=QuestInfoFrame and QuestInfoFrame.rewardsFrame
    for _,button in pairs(rewards and rewards.RewardButtons or {}) do Visit(button) end
    for _,button in pairs(QuestInfoRewardsFrame and QuestInfoRewardsFrame.RewardButtons or {}) do Visit(button) end
    for i=1,10 do Visit(_G['QuestInfoItem' .. i]) end
end
function ns.ClearQuestMarks() Clear('quest') end
-- F10.UPM-REWARD (strip rule; coverage/UPSTREAM_REVIEW-9.5.5-752a91f2.md UR4-3): while Ellesmere's Most Valuable Reward
-- (Forever Essentials, WoW Forever only) is on, its money bag marks the choice that sells for most, so Gear's greed mark
-- on the vendor choice steps aside (one mark, not two); the upgrade and later-level marks and Auto-Pick stay. One plain
-- read of Ellesmere's account-wide saved key EllesmereUIDB.questRewards.enabled, the test its own feature kit applies
-- (Get("enabled")==true, EllesmereUIForeverEssentials.lua ns.Feature at 752a91f2; TIER_C.md section 6 R18). Fail-open:
-- Forever Essentials not loaded, the table or key missing (older Ellesmere), or anything but a plain true (a secret
-- value included) means Gear marks as today.
function ns.EllesmereMostValuableReward()
    if not ns.AddOnLoaded('EllesmereUIForeverEssentials') then return false end
    local db=rawget(_G,'EllesmereUIDB')
    if not S.Table(db) then return false end
    local cfg=db.questRewards
    if not S.Table(cfg) then return false end
    local on=cfg.enabled
    return S.Plain(on) and on==true
end
function ns.MarkQuestRewards(upgrades,vendor)
    if not ns.Char().markQuest then Clear('quest');return end
    if upgrades==nil then local _,_,_,u,v=ns.Engine.QuestChoice();upgrades,vendor=u,v end
    if vendor~=nil and ns.EllesmereMostValuableReward() then vendor=nil end
    VisitChoices(function(button)
        local id=S.Read(button.GetID,button)
        local up=upgrades and upgrades[id]
        Paint(button,'quest',up=='later' and LATER or up and GREEN or vendor==id and GOLD or nil)
    end)
end
-- An optional bag addon can register its public item buttons without exposing private fields.
function ns.RegisterBagButton(button,bag,slot)
    if not button or not S.Number(bag) or not S.Number(slot) then return false end
    bags[button]={bag=bag,slot=slot};return true
end
function ns.DiscoverBagButton(tooltip,link)
    if not ns.Char().markBags or not S.Text(link) then return false end
    local owner=S.Read(tooltip and tooltip.GetOwner,tooltip)
    -- Ellesmere bag slots are marked by its overlay painter on its overlay layer (review R4-15).
    if owner and overlayHosts[owner] then return false end
    local bag,slot=S.Read(owner and owner.GetBagID,owner),S.Read(owner and owner.GetID,owner)
    if not S.Number(bag) or not S.Number(slot) or bag<0 or bag>(NUM_BAG_SLOTS or 4) or slot<1 then return false end
    if S.Read(C_Container and C_Container.GetContainerItemLink,bag,slot)~=link then return false end
    ns.RegisterBagButton(owner,bag,slot)
    -- The tooltip memo's verdict (E25): the line below reuses the same record.
    local rec=Lookup(link)
    Paint(owner,'bag',rec and rec.upgrade and GREEN or nil)
    return true
end
function ns.MarkRoll(id,info,upgrade)
    if not ns.Char().markRoll then Clear('roll');return end
    -- On the item icon, not the middle of the roll frame (review GU11).
    for i=1,4 do local frame=_G['GroupLootFrame' .. i];if frame and S.Number(frame.rollID) and frame.rollID==id then
        local host=frame.IconFrame or frame
        Paint(host,'roll',info and (upgrade=='later' and LATER or upgrade and GREEN or GOLD) or nil)
        if marks[host] then marks[host].rollID=id end
    end end
end
function ns.ClearRollMark(id)
    for button,record in pairs(marks) do if record.kind=='roll' and (record.rollID==id or S.Number(button.rollID) and button.rollID==id) then record.colour=nil;S.Call('marker hide',record.texture.Hide,record.texture);HideEdges(record) end end
end
local characterSlots={[1]='Head',[2]='Neck',[3]='Shoulder',[5]='Chest',[6]='Waist',[7]='Legs',[8]='Feet',[9]='Wrist',[10]='Hands',
    [11]='Finger0',[12]='Finger1',[13]='Trinket0',[14]='Trinket1',[15]='Back',[16]='MainHand',[17]='SecondaryHand',[18]='Ranged'}
-- Bag buttons are pooled and reused for other slots (review GU2): read the slot live at paint time.
local function Where(button,stored)
    local bag=S.Read(button.GetBagID,button)
    if not S.Number(bag) then local parent=S.Read(button.GetParent,button);bag=S.Read(parent and parent.GetID,parent) end
    local slot=S.Read(button.GetID,button)
    if S.Number(bag) and bag>=0 and bag<=(NUM_BAG_SLOTS or 4) and S.Number(slot) and slot>0 then return bag,slot end
    if stored then return stored.bag,stored.slot end
end
-- Ellesmere's public overlay hook (review GU2) hands every painted slot with its live bag and slot,
-- grid and list view alike. Marks go on its overlay layer; nothing is stored on the button. One record
-- per host, reused on every render (0.6.0, E26: no table or string per slot per render).
local overlayButtons=setmetatable({},{__mode='k'})
local function OverlayPainter(btn,data)
    if type(data)~='table' or type(btn)~='table' then return end
    overlayHosts[btn]=true
    -- The overlay contract (EllesmereUIBags) names _textOverlay as the layer for third-party marks.
    local host=btn._textOverlay or btn
    local bag,slot=data.bag,data.slot
    if not (S.Number(bag) and S.Number(slot) and slot>0) then bag,slot=nil,nil end
    -- Only the slot from this render is kept: a reused host is always repainted by Ellesmere first.
    local at=overlayButtons[host]
    if not at then at={};overlayButtons[host]=at end
    at.bag,at.slot=bag,slot
    local on=bag and ns.Char().markBags and upgradeAt[Key(bag,slot)]
    if on or marks[host] then Paint(host,'bag',on and GREEN or nil) end
end
-- Ellesmere Bags is marked only through its public overlay painter (RegisterItemOverlayIcon, in 9.3.9
-- and 9.4). The old OnShow hook on its frame and the frame walk are gone (0.6.0, E21).
local overlayRegistered=false
local function SyncOverlay(on)
    local root=rawget(_G,'EUI_Bags')
    if type(root)~='table' or type(root.RegisterItemOverlayIcon)~='function' or overlayRegistered==on then return overlayRegistered end
    if on then
        overlayRegistered=S.Call('Ellesmere overlay',root.RegisterItemOverlayIcon,'ForeverGearCompanion',OverlayPainter) and true or false
        -- Bags already open when the marks turn on (2026-10-11 bag fix): Ellesmere calls painters only as it
        -- renders, so ask it for one repaint, the call its own Pawn bridge makes (EllesmereUIBags.lua,
        -- RefreshPawnArrows). Once per registration, out of combat, only while its bags are visible.
        if overlayRegistered and S.OutsideCombat() and S.Read(root.IsVisible,root)==true and type(root.RefreshInventory)=='function' then
            S.Call('Ellesmere bag repaint',root.RefreshInventory,root)
        end
    elseif type(root.UnregisterItemOverlayIcon)=='function' then S.Call('Ellesmere overlay off',root.UnregisterItemOverlayIcon,'ForeverGearCompanion');overlayRegistered=false end
    return overlayRegistered
end
-- Blizzard bags: the container enumerator covers combined and separate bags; old names are the fallback.
local function BlizzardBagButtons(visit)
    local enum=rawget(_G,'ContainerFrameUtil_EnumerateContainerFrames')
    local found=false
    if type(enum)=='function' then
        local ok,iter,state,start=pcall(enum)
        if ok and type(iter)=='function' then
            for _,frame in iter,state,start do
                if type(frame)=='table' and S.Read(frame.IsShown,frame)==true and type(frame.EnumerateValidItems)=='function' then
                    local fine,iter2,state2,start2=pcall(frame.EnumerateValidItems,frame)
                    if fine and type(iter2)=='function' then for _,button in iter2,state2,start2 do if button then found=true;visit(button) end end end
                end
            end
        end
    end
    if found then return end
    for i=1,13 do for j=1,36 do local button=_G['ContainerFrame' .. i .. 'Item' .. j];if button then visit(button) end end end
end
-- Markers off are cleared at once; the bag and character marks are drawn by the next bag pass, which
-- shares one bag scan with Upgrade Found, auto-equip and the Hunter model (0.6.0, E23) and waits for
-- combat to end (E27).
function ns.RefreshMarkers()
    local c=ns.Char()
    if not c.markQuest then Clear('quest') end
    if not c.markRoll then Clear('roll') end
    if not c.markBags then Clear('bag');upgradeAt={};SyncOverlay(false) end
    if not c.markCharacter then Clear('character') end
    if not c.markBags and not c.markCharacter then return end
    if ns.QueueBagPass then ns.QueueBagPass({markers=true}) end
end
-- GEAR-NEW-2s under ruling R-7 (lead, 2026-10-11): while Pawn's bag upgrade arrows are on, Gear's bag icons step
-- aside (one mark, not two). Exactly one read-only Pawn option field, PawnCommon.ShowBagUpgradeAdvisor, whose name
-- is taken from Ellesmere's own read (EllesmereUIBags.lua:1016, cite only); fail-open: anything but a plain true
-- (Pawn not loaded, the table or field missing, a secret value) means Gear marks as today.
function ns.PawnBagArrows()
    if not ns.AddOnLoaded('Pawn') then return false end
    local common=rawget(_G,'PawnCommon')
    if not S.Table(common) then return false end
    local on=common.ShowBagUpgradeAdvisor
    return S.Plain(on) and on==true
end
-- Tests only: the bag positions the last pass marked (read-only).
function ns.MarkersUpgradeAt() return upgradeAt end
-- The markers' part of a bag pass. upgrades: the pass's shared BagUpgrades (jobs, positions), or nil.
function ns.MarkersPass(upgrades)
    local settings=ns.Char();if not settings.markBags and not settings.markCharacter then return end
    local jobs,positions
    if type(upgrades)=='function' then jobs,positions=upgrades() else jobs,positions=ns.Engine.BagUpgrades() end
    jobs,positions=jobs or {},positions or {}
    local targets={}
    for _,job in ipairs(jobs) do if job.target then targets[job.target]=true end end
    -- Pawn's arrows own the bag marks (R-7); character slot marks are unchanged.
    if settings.markBags and ns.PawnBagArrows() then positions={} end
    upgradeAt=positions
    if settings.markBags then
        SyncOverlay(true)
        BlizzardBagButtons(function(button)
            if S.Read(button.IsShown,button)==true then local bag,slot=Where(button);if bag then ns.RegisterBagButton(button,bag,slot) end end
        end)
        for button,position in pairs(bags) do
            local bag,slot=Where(button,position)
            Paint(button,'bag',bag and positions[Key(bag,slot)] and GREEN or nil)
        end
        -- Ellesmere overlay hosts, at the slot each showed in its last render.
        for host,at in pairs(overlayButtons) do
            local on=at.bag and positions[Key(at.bag,at.slot)]
            if on or marks[host] then Paint(host,'bag',on and GREEN or nil) end
        end
    end
    if settings.markCharacter then
        for slot,name in pairs(characterSlots) do Paint(_G['Character' .. name .. 'Slot'],'character',targets[slot] and GREEN or nil) end
    end
end
