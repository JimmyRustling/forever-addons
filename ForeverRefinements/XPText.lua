if EUI_CLIENT_BLOCKED then return end
-- XP Text (player, 2026-10-06: "xp to level and xp at level it's two different metrics, and a %
-- full value or rounded"). Ellesmere's XP bar text slots show Current, Current %, Current / Max
-- (Remaining), but no XP To Level or % To Level on their own and no number format choice. This
-- draws our own text on the XP bar (Ellesmere's, else Blizzard's on Forever's default setup): up to three slots, each one metric, with Full,
-- Rounded or Ellesmere-style numbers (Rounded also rounds the percents). On Ellesmere's bar only XP
-- To Level and % To Level (STRIP S22, 2026-10-14: its own text items draw the rest). Each slot has its own
-- X / Y offset and the text its own color, like Ellesmere's own text slots; the color starts as
-- our palette's calm text token (Bootstrap Colours.text).
-- F5.XPT (STRIP S22 Amendment XPT, 2026-10-16): on Ellesmere's bar the slots take Ellesmere's XP
-- bar text look instead: its Action Bars font and outline (the public EllesmereUI.ApplyModuleFont,
-- as its own extra texts), its Text Size, its white, and its Text Background; our size, outline and
-- color then wait for Blizzard's bar. The Ellesmere and Full numbers and percents read as
-- Ellesmere's own (EUI_ActionBars_XPBar.lua FmtNum / FmtPct, 9.5.5).
-- Compliant with Ellesmere's plugin rules: it anchors to public frames (EllesmereEAB_XPBar_Bar,
-- or Blizzard's experience bar) and replaces nothing. One Tier B post-hook, on the XP bar's own
-- SetOrientation (one call per Ellesmere XP layout pass, the pass its text settings apply in),
-- repaints ours; it installs on first use and returns at once while XP Text is off.
-- Event driven (XP, level, rested, watched reputation); costs nothing while off. Secret XP values show nothing and
-- never reach arithmetic; the preview shows sample values when XP cannot be read.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local X={}
NS.XPText=X
local SLOTS={'left','center','right'}
local SLOT_NAMES={left='Left',center='Center',right='Right'}
local METRICS={none='None',thisLevel='XP This Level',toLevel='XP To Level',pctThisLevel='% This Level',
    pctToLevel='% To Level',thisMax='This Level / Max',rested='Rested XP',killsToLevel='Kills To Level'}
local METRIC_ORDER={'none','thisLevel','toLevel','pctThisLevel','pctToLevel','thisMax','rested','killsToLevel'}
-- STRIP S22 (2026-10-14): while Ellesmere's XP bar is the host, its own text items draw Current,
-- Current %, Current / Max and Rested, so ours offers only what they lack (STR-R-4: Blizzard's bar
-- keeps every metric). A saved stripped metric reads as None there and is not rewritten.
local STRIPPED={thisLevel=true,pctThisLevel=true,thisMax=true,rested=true}
local KEPT={none='None',toLevel='XP To Level',pctToLevel='% To Level',killsToLevel='Kills To Level'}
local KEPT_ORDER={'none','toLevel','pctToLevel','killsToLevel'}
local FORMATS={ellesmere='Ellesmere (17.6K)',full='Full (17,600)',round='Rounded (18K)'}
local FORMAT_ORDER={'ellesmere','full','round'}
-- The center stays None by default: Blizzard's bar and Ellesmere's both put their own text in the
-- middle (player's in-game test, tracker A2, 2026-10-07). The left is None too (STRIP S22).
local DEFAULTS={enabled=false,left='none',center='none',right='toLevel',format='full',size=11,outline='OUTLINE',
    leftX=0,leftY=0,centerX=0,centerY=0,rightX=0,rightY=0,leftPlace='on',centerPlace='on',rightPlace='on'}
-- Where a slot sits: on the bar, or just above or below it (move popup preset).
local PLACES={on='On Bar',above='Above Bar',below='Below Bar'}
local PLACE_ORDER={'on','above','below'}
local LIMITS={size={8,20},leftX={-100,100},centerX={-100,100},rightX={-100,100},leftY={-30,30},centerY={-30,30},rightY={-30,30}}
-- Sample values for the preview when XP cannot be read (max level, secret values).
local SAMPLE={xp=17600,max=25000,rested=4200,kills=14}
X.METRICS,X.FORMATS,X.SAMPLE,X.PLACES=METRICS,FORMATS,SAMPLE,PLACES
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Number(v) return Plain(v) and type(v)=='number' and v==v and v>-math.huge and v<math.huge end
local function Read(fn,...)
    if type(fn)~='function' then return end
    local ok,a,b=pcall(fn,...)
    if ok then return a,b end
end
local function Colour(c)
    return type(c)=='table' and Number(c[1]) and Number(c[2]) and Number(c[3]) and c or nil
end
-- Version 2 (tracker A2): the old default center text drew over the bar's own center text. F4.RF-MIG: a profile
-- migration on the runner (Bootstrap.lua 2b), which runs it on every store before any read; the marker stays.
NS.RegisterMigration{id='xpText.centerNone',scope='profile',run=function(data)
    local s=data.xpText
    if type(s)~='table' or s.version==2 then return end
    if s.center=='pctThisLevel' then s.center='none' end
    s.version=2
end}
function NS.EllesmereXPTextSettings()
    if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
    local s=FHKEllesmereDB.xpText
    if type(s)~='table' then s={};FHKEllesmereDB.xpText=s end
    -- The first build had one shared Y offset: each slot starts from it.
    if Number(s.y) then
        for _,slot in ipairs(SLOTS) do if s[slot..'Y']==nil then s[slot..'Y']=s.y end end
    end
    s.y=nil
    for k,v in pairs(DEFAULTS) do
        local x=s[k]
        if type(v)=='boolean' then if type(x)~='boolean' then s[k]=v end
        elseif LIMITS[k] then if not Number(x) or x<LIMITS[k][1] or x>LIMITS[k][2] then s[k]=v end
        elseif k=='format' then if not FORMATS[x] then s[k]=v end
        elseif k=='outline' then if x~='' and x~='OUTLINE' and x~='THICKOUTLINE' then s[k]=v end
        elseif PLACES[v] then if not PLACES[x] then s[k]=v end
        elseif not METRICS[x] then s[k]=v end
    end
    if s.color~=nil and not Colour(s.color) then s.color=nil end
    return s
end
-- The text color: the player's own, else our palette's calm text token.
function X.Color(s)
    local c=Colour(s and s.color) or Colour(NS.Colours and NS.Colours.text) or {1,1,1}
    return c[1],c[2],c[3]
end
-- Numbers: Ellesmere-style, every digit, or nearest thousand. Ellesmere-style is Ellesmere's own XP
-- text number (EUI_ActionBars_XPBar.lua:954-958, 9.5.5): every digit below 10,000 (6,811), then
-- its Forever abbreviation (17.6K) through the public EllesmereUI.ForeverAbbreviateLargeNumbers
-- (else the client's AbbreviateLargeNumbers), our own rounding only where neither exists.
local function Full(n) return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n) end
function X.Format(n,mode)
    if not Number(n) then return '' end
    n=math.floor(n+.5)
    if mode=='full' then
        return Full(n)
    elseif mode=='round' then
        if n<1000 then return tostring(n) end
        local k=math.floor(n/1000+.5)
        if k>=1000 then return (math.floor(k/100+.5)/10)..'M' end
        return k..'K'
    end
    if n<10000 then return Full(n) end
    local abbr=EUI.ForeverAbbreviateLargeNumbers or rawget(_G,'AbbreviateLargeNumbers')
    local t=Read(abbr,n)
    if Plain(t) and type(t)=='string' and t~='' then return t end
    if n<1000000 then return (math.floor(n/100+.5)/10)..'K' end
    return (math.floor(n/100000+.5)/10)..'M'
end
-- Percents: whole numbers when the format is Rounded; otherwise as Ellesmere's own (FmtPct,
-- EUI_ActionBars_XPBar.lua:961-965): one decimal, and none on a whole number (89.6%, 30%).
local function Percent(v,mode)
    if mode=='round' then return string.format('%d%%',math.floor(v+.5)) end
    local t=math.floor(v*10+.5)
    if t%10==0 then return string.format('%d%%',t/10) end
    return string.format('%.1f%%',t/10)
end
-- One metric's text from plain XP numbers; nil when the values are not readable.
function X.Text(metric,xp,max,rested,mode,kills)
    if metric=='none' or not Number(xp) or not Number(max) or max<=0 then return nil end
    -- Level-up event order can report XP above the new maximum for a moment (review R3-11).
    xp=math.max(0,math.min(max,xp))
    local left=max-xp
    if metric=='thisLevel' then return X.Format(xp,mode)
    elseif metric=='toLevel' then return X.Format(left,mode)..' to level'
    elseif metric=='pctThisLevel' then return Percent(xp/max*100,mode)
    elseif metric=='pctToLevel' then return Percent(left/max*100,mode)..' to level'
    elseif metric=='thisMax' then return X.Format(xp,mode)..' / '..X.Format(max,mode)
    elseif metric=='rested' then
        if not Number(rested) or rested<=0 then return nil end
        return X.Format(rested,mode)..' rested'
    elseif metric=='killsToLevel' then
        -- G-NEW-KTL: the "~" says the figure is an average (X.Kills); nothing while it is unknown.
        if not Number(kills) or kills<1 then return nil end
        kills=math.floor(kills)
        return '~'..Full(kills)..(kills==1 and ' kill' or ' kills')
    end
end
local host,texts,driver
local previewing=false
-- The bar we draw on, public frames only (no hooks):
--   Ellesmere's XP bar, EllesmereEAB_XPBar_Bar. Ellesmere builds it 0.5 s after login (after
--     PLAYER_ENTERING_WORLD) and only while its profile does not use Blizzard's data bars
--     (review R3-1, R3-3).
--   Otherwise Blizzard's experience bar. On WoW Forever (mainline status tracking bars) it is an
--     unnamed child of MainStatusTrackingBarContainer or SecondaryStatusTrackingBarContainer,
--     listed in the container's bars table and marked isExpBar (ExpBar.xml). Both containers
--     hold one; the one shown moves when a watched reputation takes the main slot.
-- Ellesmere's bar wins while it shows; a shown Blizzard bar wins over a hidden Ellesmere one.
local function EllesmereBar() return rawget(_G,'EllesmereEAB_XPBar_Bar') end
local function Shown(f) return type(f.IsShown)=='function' and Read(f.IsShown,f)==true end
local function BlizzardBar()
    local first
    for _,name in ipairs({'MainStatusTrackingBarContainer','SecondaryStatusTrackingBarContainer'}) do
        local container=rawget(_G,name)
        local bars=type(container)=='table' and rawget(container,'bars')
        if type(bars)=='table' then
            for _,bar in pairs(bars) do
                if type(bar)=='table' and rawget(bar,'isExpBar')==true then
                    if Shown(bar) and Shown(container) then return bar end
                    first=first or bar
                end
            end
        end
    end
    return first
end
function X.Target()
    local eui=EllesmereBar()
    if eui and Shown(eui) then return eui,'ellesmere' end
    local blizz=BlizzardBar()
    if blizz and (Shown(blizz) or not eui) then return blizz,'blizzard' end
    if eui then return eui,'ellesmere' end
end
-- The metric a slot shows on this host: a stripped one is None on Ellesmere's bar (STRIP S22).
function X.Shown(metric,kind)
    if kind=='ellesmere' and STRIPPED[metric] then return 'none' end
    return metric
end
X.STRIPPED=STRIPPED
X.FOLLOWS="This option follows Ellesmere's XP bar text on its bar: its Text Size under Action Bars > XP Bar, and Ellesmere's Action Bars font"
X.MISSING="This option needs an XP bar: Ellesmere's (Action Bars > XP Bar) or Blizzard's status bar"
function X.Missing() return X.Target()==nil end
local anchored,hostKind
-- Ellesmere applies its XP text settings in one layout pass, which sets the bar's orientation
-- once (EUI_ActionBars_DataBars.lua:259, before its texts at :275 and XPBarTextSlots): our texts
-- repaint from there (Tier B post-hook, key xpText; TIER_C.md section 3).
local function OnLayout() X.Paint() end
local function Build()
    local bar,kind=X.Target()
    if not bar then return host~=nil end
    hostKind=kind
    if not host then
        host=CreateFrame('Frame',nil,bar)
        host:EnableMouse(false)
        texts={}
        for _,slot in ipairs(SLOTS) do texts[slot]=host:CreateFontString(nil,'OVERLAY') end
    end
    -- Re-anchor when the bar we should use changed (Ellesmere's bar appeared, Blizzard's moved).
    if anchored~=bar then
        anchored=bar
        if host:GetParent()~=bar then host:SetParent(bar) end
        host:ClearAllPoints();host:SetAllPoints(bar)
        -- Above the bar and its own hover text.
        host:SetFrameLevel((Read(bar.GetFrameLevel,bar) or 1)+8)
        if kind=='ellesmere' and NS.EUIHook then NS.EUIHook(bar,'SetOrientation',OnLayout,'xpText') end
    end
    return true
end
X.Anchor=function() return anchored end
-- The bar's own texts, read from public frames (tracker A2): which slots (left / center / right)
-- already show text, so the options can say where ours would collide.
--   Blizzard's bar: one center text (OverlayFrame.Text), always shown with the Display XP Bar
--     Text interface option (CVar xpBarText), otherwise on hover.
--   Ellesmere's bar: any shown font string of its own, placed by its anchor point.
function X.NativeTexts()
    local bar,kind=X.Target()
    local out={kind=kind}
    if not bar then return out end
    if kind=='blizzard' then
        local overlay=rawget(bar,'OverlayFrame')
        local text=type(overlay)=='table' and rawget(overlay,'Text')
        if text then out.center=Read(GetCVarBool,'xpBarText')==true and 'always' or 'hover' end
        return out
    end
    local function Scan(frame,depth)
        if type(frame)~='table' or frame==host then return end
        if type(frame.GetRegions)=='function' then
            for _,r in ipairs({frame:GetRegions()}) do
                if type(r)=='table' and type(r.GetObjectType)=='function' and r:GetObjectType()=='FontString' and Shown(r) then
                    local value=Read(r.GetText,r)
                    if Plain(value) and type(value)=='string' and value~='' then
                        local point=Read(r.GetPoint,r,1)
                        point=type(point)=='string' and point or 'CENTER'
                        local slot=point:find('LEFT') and 'left' or point:find('RIGHT') and 'right' or 'center'
                        out[slot]='always'
                    end
                end
            end
        end
        if depth>0 and type(frame.GetChildren)=='function' then
            for _,child in ipairs({frame:GetChildren()}) do Scan(child,depth-1) end
        end
    end
    Scan(bar,2)
    return out
end
-- The tooltip line for one slot: what the bar already shows there.
function X.SlotNote(slot)
    local native=X.NativeTexts()
    local name=SLOT_NAMES[slot]:lower()
    if native.kind=='blizzard' then
        if native[slot]=='always' then return 'Blizzard always shows its own '..name..' text here (Display XP Bar Text): pick None, or move this slot Above Bar or Below Bar.' end
        if native[slot]=='hover' then return 'Blizzard shows its own '..name..' text here on hover.' end
        return nil
    elseif native.kind=='ellesmere' then
        local own="Ellesmere's XP bar has its own text slots (Action Bars > XP Bar, text positions): set the one that collides to None."
        if native[slot] then return 'Ellesmere shows its own text in the '..name..' now. '..own end
        return own
    end
end
X.Build=Build
-- Ellesmere's XP bar text settings (F5.XPT): bars.XPBar of its Action Bars profile, a plain
-- saved-key read through the public EllesmereUI.GetActiveProfileData() (TIER_C.md section 6
-- R16); nil while Action Bars has no profile.
function X.EllesmereLook()
    local data=Read(EUI.GetActiveProfileData)
    local addons=type(data)=='table' and data.addons
    local ab=type(addons)=='table' and addons.EllesmereUIActionBars
    local bars=type(ab)=='table' and ab.bars
    local xp=type(bars)=='table' and bars.XPBar
    return type(xp)=='table' and xp or nil
end
-- Its Text Size: the bar text's, and every other text's until its own is set (default 9,
-- EUI_ActionBars_XPBar.lua:1416).
function X.EllesmereSize(look)
    local v=look and look.textSize
    if Number(v) and v>=4 and v<=40 then return v end
    return 9
end
local FALLBACK_FONT='Fonts\\FRIZQT__.TTF'
local primed
local function Font(fs,s,look)
    if hostKind=='ellesmere' then
        -- As Ellesmere's own extra texts (EUI_ActionBars_XPBar.lua:1453-1454): its Action Bars font
        -- and outline, the drop shadow its None / Drop Shadow modes carry, its Text Size, white.
        local size=X.EllesmereSize(look)
        local ok=type(EUI.ApplyModuleFont)=='function' and pcall(EUI.ApplyModuleFont,fs,nil,size,'actionBars')
        if not ok then
            local path,flags=Read(EUI.GetFontPath,'actionBars'),Read(EUI.GetFontOutlineFlag,'actionBars')
            fs:SetFont(type(path)=='string' and path or FALLBACK_FONT,size,type(flags)=='string' and flags or 'OUTLINE')
        end
        primed=true
        fs:SetTextColor(1,1,1,1)
        return
    end
    -- Blizzard's bar: our own size, outline and color, on the Action Bars font.
    if primed and type(EUI.PrimeFontShadow)=='function' then pcall(EUI.PrimeFontShadow,fs,false) end
    local path=Read(EUI.GetFontPath,'actionBars')
    fs:SetFont(type(path)=='string' and path or 'Fonts\\FRIZQT__.TTF',s.size,s.outline)
    local r,g,b=X.Color(s)
    fs:SetTextColor(r,g,b,1)
end
-- Ellesmere's Text Background behind each text we show on its bar, as behind its own: 3 px past
-- the ends, 1 above and below (EUI_ActionBars_XPBar.lua:1466-1478). Built on first need.
local bgs
local function Background(slot,fs,look,shown)
    local on=shown and hostKind=='ellesmere' and look and look.showTextBg==true
    local bg=bgs and bgs[slot]
    if not on then if bg then bg:Hide() end return end
    if not bg then
        bgs=bgs or {}
        bg=host:CreateTexture(nil,'ARTWORK')
        bg:SetPoint('TOPLEFT',fs,'TOPLEFT',-3,1);bg:SetPoint('BOTTOMRIGHT',fs,'BOTTOMRIGHT',3,-1)
        bgs[slot]=bg
    end
    local c=type(look.textBgColor)=='table' and look.textBgColor or nil
    local r,g,b,a=c and c.r,c and c.g,c and c.b,c and c.a
    bg:SetColorTexture(Number(r) and r or .06,Number(g) and g or .06,Number(b) and b or .08,Number(a) and a or .9)
    bg:Show()
end
-- The values shown: the player's, or the sample while previewing unreadable XP.
function X.Values(preview)
    local xp,max,rested=Read(UnitXP,'player'),Read(UnitXPMax,'player'),Read(GetXPExhaustion)
    if preview and (not Number(xp) or not Number(max) or max<=0) then return SAMPLE.xp,SAMPLE.max,SAMPLE.rested,true end
    return xp,max,rested,false
end
-- Kills To Level (F4.KTL, scopes/G-NEW-KTL-kills-to-level.md; amends this feature). No mob identity, no combat
-- log, no chat text and no chat event (BWC-16: the no-marker rule first; the CHAT_MSG_COMBAT_XP_GAIN marker waits
-- on probe PKTL-2). A gain in UnitXP is a kill gain when it arrives in combat or within 3 s of leaving it and no
-- quest turn-in with that XP reward arrived within 0.5 s; the rested part (the drop of GetXPExhaustion) is taken
-- off, and the base goes into a ring of the last 10. Armed only while XP Text is on and a slot shows the metric:
-- QUEST_TURNED_IN and PLAYER_REGEN_ENABLED through the hub (NS.On), the XP event from this file's own driver, and
-- one short driver job per gain. Session only: nothing is saved. Every read is plain-checked; a secret read skips
-- the sample.
local KTL_KEY,KTL_JOB='xpText.ktl','xpText.ktl.job'
local KTL_RING,KTL_WINDOW,KTL_AFTER_COMBAT,KTL_STEP=10,.5,3,.05
-- THE SWITCH (probe PKTL-2, E3 pending): false = the no-marker rule, no chat event registered (the safe default
-- the scope ships when the chat event is unknown). Flip to true only if the probe shows CHAT_MSG_COMBAT_XP_GAIN fires
-- on Forever for kills and removes gains the no-marker rule misclassifies. The marker is presence only: the handler
-- takes no payload (s4 chat constraints).
local MARKER=false
local ktl={on=false,n=0,head=0,ring={0,0,0,0,0,0,0,0,0,0},waiting=false}
local function Now() local t=GetTime and GetTime() return Number(t) and t or 0 end
-- UnitXP and UnitXPMax as plain numbers, else nil.
local function ReadXP()
    local xp,max=Read(UnitXP,'player'),Read(UnitXPMax,'player')
    if Number(xp) and Number(max) and max>0 then return xp,max end
end
-- The rested pool: 0 when there is none, nil when the read is not a plain number (secret).
local function ReadPool()
    local r=Read(GetXPExhaustion)
    if r==nil then return 0 end
    if Number(r) then return r>0 and r or 0 end
end
local function Fight()
    local c=Read(UnitAffectingCombat,'player')
    if Plain(c) and c==true then return true end
    return ktl.leftAt~=nil and Now()-ktl.leftAt<=KTL_AFTER_COMBAT
end
local function KtlResolve()
    NS.Driver(KTL_JOB,nil)
    if not ktl.waiting then return end
    ktl.waiting=false
    if not ktl.on then return end
    local xp,max=ReadXP()
    local pool=ReadPool()
    local last,lastMax,before=ktl.last,ktl.lastMax,ktl.pool
    -- The next gain is measured from this reading, whatever the verdict.
    ktl.last,ktl.lastMax,ktl.pool=xp,max,pool
    if not xp or not last or not lastMax or pool==nil then return end
    local gain
    if xp>=last and max==lastMax then gain=xp-last else gain=lastMax-last+xp end
    if gain<=0 or gain>max then return end
    -- A matching quest reward is not a kill; ordinary XP out of a fight is not either.
    local q=ktl.qxp
    if q and math.abs(q-gain)<=1 and math.abs(ktl.pT-ktl.qT)<=KTL_WINDOW then ktl.qxp=nil return end
    if not ktl.pFight then return end
    if MARKER and not (ktl.mT and math.abs(ktl.pT-ktl.mT)<=KTL_WINDOW) then return end
    local part=Number(before) and before>pool and before-pool or 0
    local base=gain-part
    if base<=0 then return end
    ktl.head=ktl.head%KTL_RING+1
    ktl.ring[ktl.head]=base
    if ktl.n<KTL_RING then ktl.n=ktl.n+1 end
    X.Paint()
end
-- PLAYER_XP_UPDATE, from the driver's OnEvent below: the verdict waits one short job, after the quest and
-- exhaustion events of the same moment (their order is unknown, PKTL-2).
function X.KtlXP()
    if not ktl.on then return end
    if not ktl.waiting then
        ktl.waiting=true;ktl.pT=Now();ktl.pFight=Fight()
        NS.Driver(KTL_JOB,KtlResolve,KTL_STEP)
    end
end
-- The handlers take only what they need: no chat payload exists here at all.
local function KtlQuest(_,_,xpReward)
    if Number(xpReward) then ktl.qxp=xpReward;ktl.qT=Now() end
end
local function KtlMark() ktl.mT=Now() end
local function KtlRegen() ktl.leftAt=Now() end
local function KtlWanted(s)
    return s.enabled==true and (s.left=='killsToLevel' or s.center=='killsToLevel' or s.right=='killsToLevel')
end
local function KtlSync(s)
    if KtlWanted(s) and NS.On and NS.Driver then
        if not ktl.on then
            ktl.on=true;ktl.waiting=false
            ktl.last,ktl.lastMax=ReadXP();ktl.pool=ReadPool()
        end
        NS.On('QUEST_TURNED_IN',KTL_KEY,KtlQuest)
        NS.On('PLAYER_REGEN_ENABLED',KTL_KEY,KtlRegen)
        if MARKER then NS.On('CHAT_MSG_COMBAT_XP_GAIN',KTL_KEY,KtlMark) elseif NS.Off then NS.Off('CHAT_MSG_COMBAT_XP_GAIN',KTL_KEY) end
    elseif ktl.on then
        ktl.on=false;ktl.waiting=false;ktl.qxp=nil
        if NS.OffAll then NS.OffAll(KTL_KEY) end
        if NS.Driver then NS.Driver(KTL_JOB,nil) end
    end
end
-- Kills to level: ceil((remaining - min(pool, remaining / 2)) / average base). While the pool lasts a kill gives its
-- base twice, so it covers at most half of what is left. nil while unknown: no kill sample yet, a secret read,
-- max level.
function X.Kills(xp,max,rested)
    if ktl.n==0 or not Number(xp) or not Number(max) or max<=0 then return nil end
    if rested~=nil and not Number(rested) then return nil end
    local lvl,cap=Read(UnitLevel,'player'),Read(GetMaxPlayerLevel)
    if Number(lvl) and Number(cap) and lvl>=cap then return nil end
    local left=max-math.max(0,math.min(max,xp))
    if left<=0 then return nil end
    local sum=0
    for i=1,ktl.n do sum=sum+ktl.ring[i] end
    local avg=sum/ktl.n
    if avg<=0 then return nil end
    local pool=(rested and rested>0) and rested or 0
    return math.ceil((left-math.min(pool,left/2))/avg)
end
-- For the dev kit and the tests: the sampler's state.
function X.SetMarker(v) MARKER=v==true;KtlSync(NS.EllesmereXPTextSettings()) end
function X.KillsState()
    return {on=ktl.on,marker=MARKER,n=ktl.n,head=ktl.head,last=ktl.last,lastMax=ktl.lastMax,pool=ktl.pool,waiting=ktl.waiting,
        job=NS.DriverHas and NS.DriverHas(KTL_JOB) or false}
end
function X.Paint()
    local s=NS.EllesmereXPTextSettings()
    if not s.enabled and not previewing then
        if host then host:Hide() end
        return
    end
    -- Any XP event builds late or re-anchors (review R3-1). Off: nothing is built.
    if not Build() then return end
    local xp,max,rested,sample=X.Values(previewing)
    -- The eye shows the sample count where there is no real one (XP unreadable, or no kill yet).
    local kills=X.Kills(xp,max,rested)
    if kills==nil and (sample or previewing) then kills=SAMPLE.kills end
    local look=hostKind=='ellesmere' and X.EllesmereLook() or nil
    host:Show()
    for i,slot in ipairs(SLOTS) do
        local fs=texts[slot]
        Font(fs,s,look)
        fs:ClearAllPoints()
        local side=(i==1 and 'LEFT') or (i==3 and 'RIGHT') or ''
        local x=((i==1 and 4) or (i==3 and -4) or 0)+s[slot..'X']
        local place=s[slot..'Place']
        if place=='above' then
            fs:SetPoint('BOTTOM'..side,host,'TOP'..side,x,2+s[slot..'Y'])
        elseif place=='below' then
            fs:SetPoint('TOP'..side,host,'BOTTOM'..side,x,-2+s[slot..'Y'])
        else
            local point=side=='' and 'CENTER' or side
            fs:SetPoint(point,host,point,x,s[slot..'Y'])
        end
        local text=X.Text(X.Shown(s[slot],hostKind),xp,max,rested,s.format,kills) or ''
        fs:SetText(text)
        Background(slot,fs,look,text~='')
    end
end
-- The eye's preview stays until the eye, the toggle or the options panel ends it.
-- The layout hook's switch: on while XP Text is on or its eye shows (P9: off, the hook returns at once).
local function Arm() if NS.EUIFeature then NS.EUIFeature('xpText',NS.EllesmereXPTextSettings().enabled==true or previewing) end end
function X.ShowPreview()
    previewing=true;Arm()
    if not Build() then previewing=false;Arm();return false end
    X.Paint();return true
end
function X.HidePreview()
    if not previewing then return end
    previewing=false;Arm();X.Paint()
end
function X.Previewing() return previewing end
function NS.SyncEllesmereXPText()
    local s=NS.EllesmereXPTextSettings()
    driver=driver or CreateFrame('Frame')
    if s.enabled then
        for _,e in ipairs({'PLAYER_XP_UPDATE','PLAYER_LEVEL_UP','UPDATE_EXHAUSTION','PLAYER_ENTERING_WORLD','UPDATE_FACTION'}) do driver:RegisterEvent(e) end
        driver:SetScript('OnEvent',function(_,event)
            if event=='PLAYER_XP_UPDATE' then X.KtlXP() end
            X.Paint()
            -- Retries after the loading screen: Ellesmere's bar appears 0.5 s after login, and a
            -- watched reputation moves Blizzard's XP bar after a 0.5 s fade.
            if (event=='PLAYER_ENTERING_WORLD' or event=='UPDATE_FACTION') and C_Timer and C_Timer.After then
                for _,delay in ipairs(event=='UPDATE_FACTION' and {.6} or {1,3}) do
                    C_Timer.After(delay,function() if NS.EllesmereXPTextSettings().enabled then X.Paint() end end)
                end
            end
        end)
    else
        previewing=false
        driver:UnregisterAllEvents();driver:SetScript('OnEvent',nil)
    end
    KtlSync(s)
    Arm()
    X.Paint()
end
function NS.AddEllesmereXPTextOptions(Row)
    if EUI.IsSearchPrebuild and EUI.IsSearchPrebuild() then
        Row({type='label',text='XP Text'},{type='label',text='XP Number Format'})
        Row({type='label',text='XP Bar Text'},{type='label',text=''})
        Row({type='label',text='XP Left Text'},{type='label',text='XP Center Text'})
        Row({type='label',text='XP Right Text'},{type='label',text='Reset XP Text'})
        return
    end
    -- Every read and write goes to the current settings table, never a copy captured when the
    -- page was built: a profile switch or import between builds would otherwise swallow the
    -- choices (tracker A1).
    -- The kit's live view (Bootstrap); a plain one where the kit is not loaded (test worlds).
    local s=NS.EllesmereLiveSettings and NS.EllesmereLiveSettings(NS.EllesmereXPTextSettings)
        or setmetatable({},{__index=function(_,k) return NS.EllesmereXPTextSettings()[k] end,__newindex=function(_,k,v) NS.EllesmereXPTextSettings()[k]=v end})
    local function Off() return not s.enabled or X.Missing() end
    local function Why() return X.Missing() and X.MISSING or 'XP Text' end
    local function Set(k,v) s[k]=v;NS.EllesmereXPTextSettings();NS.SyncEllesmereXPText() end
    -- F5.XPT: on Ellesmere's bar the text takes its look, so our size, outline and color rest (kept
    -- for Blizzard's bar) and say where Ellesmere's controls are.
    local function Follows() return select(2,X.Target())=='ellesmere' end
    local function StyleOff() return Off() or Follows() end
    local function StyleWhy() if not Off() and Follows() then return X.FOLLOWS end return Why() end
    local main={type='toggle',text='XP Text',
        tooltip="Our own text on the XP bar (Ellesmere's, or Blizzard's when Ellesmere uses Blizzard's data bars): the XP still needed to level, as a number or a percent, with Full, Rounded or Ellesmere-style numbers. On Ellesmere's bar it takes Ellesmere's XP text font, size and color.",
        getValue=function() return s.enabled end,setValue=function(v) Set('enabled',v) end,
        -- Without Ellesmere's XP bar it greys out; a toggle already on can still be turned off.
        disabled=function() return X.Missing() and not s.enabled end,disabledTooltip=X.MISSING}
    main.swatches={{tooltip='XP Text Color',hasAlpha=false,disabled=StyleOff,disabledTooltip=StyleWhy,
        getValue=function() local r,g,b=X.Color(s);return r,g,b,1 end,
        setValue=function(r,g,b) if Number(r) and Number(g) and Number(b) then s.color={r,g,b};X.Paint() end end}}
    main.cog={title='XP Text',disabled=StyleOff,disabledTooltip=StyleWhy,rows={
        {type='slider',label='Text Size',min=8,max=20,step=1,tooltip='Size of the XP text.',get=function() return s.size end,set=function(v) Set('size',v) end},
        -- An empty dropdown key does not round-trip in every widget: None is stored as ''.
        {type='dropdown',label='Outline',tooltip='The outline drawn around the XP text.',values={NONE='None',OUTLINE='Outline',THICKOUTLINE='Thick Outline'},order={'NONE','OUTLINE','THICKOUTLINE'},
            get=function() return s.outline=='' and 'NONE' or s.outline end,set=function(v) Set('outline',v=='NONE' and '' or v) end}}}
    -- The eye ends with its option (UI polish 2026-10-06): sample values when XP is unreadable.
    main.preview={tip='Preview XP text',show=X.ShowPreview,hide=X.HidePreview,disabled=X.Missing,disabledTooltip=X.MISSING}
    Row(main,{type='dropdown',text='XP Number Format',values=FORMATS,order=FORMAT_ORDER,disabled=Off,disabledTooltip=Why,
        tooltip='Full: every digit (17,600). Rounded: the nearest thousand (18K) and whole percents. Ellesmere: as Ellesmere\'s own XP text, every digit below 10,000, then abbreviated (17.6K).',
        getValue=function() return s.format end,setValue=function(v) Set('format',v) end})
    -- STRIP S22: where the stripped metrics live. Nil while Ellesmere's Action Bars are not loaded.
    local link=NS.EllesmereNativeLink and NS.EllesmereNativeLink('XP Bar Text','EllesmereUIActionBars','XP Bar','CORE TEXT POSITIONS',nil,
        "Ellesmere's XP bar text shows Current, Current %, Current / Max and Rested. This opens it.")
    if link then Row(link,EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}) end
    -- On Ellesmere's bar the slots offer only what its text items lack (STR-R-4).
    local _,kind=X.Target()
    local values,order=METRICS,METRIC_ORDER
    if kind=='ellesmere' then values,order=KEPT,KEPT_ORDER end
    local function Slot(slot)
        local name=SLOT_NAMES[slot]
        local note=X.SlotNote(slot)
        return {type='dropdown',text='XP '..name..' Text',values=values,order=order,disabled=Off,disabledTooltip=Why,
            tooltip='XP To Level: XP still needed to level, as a number or a percent. Kills To Level: about how many kills like your last ten you still need.'
                ..(kind~='ellesmere' and ' Without Ellesmere\'s XP bar also XP This Level, This Level / Max and Rested XP.' or '')..(note and (' '..note) or ''),
            getValue=function() return X.Shown(s[slot],kind) end,setValue=function(v) Set(slot,v) end,
            move={title='XP '..name..' Text Position',rows={
                {type='dropdown',label='Place',values=PLACES,order=PLACE_ORDER,tooltip='On the bar, or just above or below it.',
                    get=function() return s[slot..'Place'] end,set=function(v) Set(slot..'Place',v) end},
                {type='slider',label='X Offset',min=-100,max=100,step=1,tooltip='Moves this text left or right, in pixels.',get=function() return s[slot..'X'] end,set=function(v) Set(slot..'X',v) end},
                {type='slider',label='Y Offset',min=-30,max=30,step=1,tooltip='Moves this text up or down, in pixels.',get=function() return s[slot..'Y'] end,set=function(v) Set(slot..'Y',v) end}}}}
    end
    Row(Slot('left'),Slot('center'))
    local function Reset()
        local real=NS.EllesmereXPTextSettings()
        local on=real.enabled
        for k in pairs(real) do real[k]=nil end
        real.enabled=on;NS.SyncEllesmereXPText()
    end
    local reset=NS.EllesmereSectionReset and NS.EllesmereSectionReset('XP Text',Reset,
        'Restores the XP Text slots, numbers, size, offsets and color to their defaults. XP Text stays on or off as it is.',{'XP Text'})
        or {type='button',text='Reset XP Text',onClick=Reset,resetKeeps={'XP Text'}}
    -- N34 (SC6C-2): the confirmed Reset sits alone on the section's last row, never beside XP Right Text.
    reset.solo=true
    local blank=EUI.BlankRowCfg and EUI.BlankRowCfg() or {type='label',text=''}
    Row(Slot('right'),blank)
    Row(reset,blank)
end
local boot=CreateFrame('Frame')
boot:RegisterEvent('PLAYER_LOGIN')
boot:SetScript('OnEvent',function(self) self:UnregisterAllEvents();NS.SyncEllesmereXPText() end)
