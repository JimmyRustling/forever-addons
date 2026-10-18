if EUI_CLIENT_BLOCKED then return end
-- Talent Planner (player, 2026-10-06: "auto talent training, where the user can customise by
-- level which talent they want to pick by pulling up a talent screen duplicate and assigning each
-- to a level ... so we don't have to build out presets"). Forever's talents are a Traits tree
-- (API audit 2026-10-06), drawn here from the client's own node positions, so every class and
-- every Forever change is covered without data of ours. Click a talent to add its next rank to
-- the plan; the plan is learned in order, one point per level from 10 (Classic rule, shown as a
-- level beside each pick). Learning is opt-in: talents cost gold to reset.
-- APIs (documented, used by Forever's Blizzard_SharedTalentFrame): C_ClassTalents.GetActiveConfigID,
-- C_Traits.GetConfigInfo / GetTreeNodes / GetNodeInfo / GetEntryInfo / GetDefinitionInfo /
-- CanPurchaseRank / PurchaseRank / SetSelection / CommitConfig / ConfigHasStagedChanges.
local EUI,NS=_G.EllesmereUI,_G.FHKEllesmereNS
if not EUI or not NS then return end
local P={}
NS.TalentPlanner=P
local FIRST_LEVEL=10
local function Plain(v) return not (issecretvalue and issecretvalue(v)) end
local function Number(v) return Plain(v) and type(v)=='number' and v==v and v>-math.huge and v<math.huge end
local function Read(fn,...)
    if type(fn)~='function' then return end
    local ok,a,b,c,d=pcall(fn,...)
    if ok and Plain(a) then return a,b,c,d end
end
local function Say(text) if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cff0cd29fForever Refinements:|r '..text) end end
local function Class() local _,c=Read(_G.UnitClass,'player');return c end
-- Per character (a plan belongs to the character, not to an Ellesmere profile).
function NS.EllesmereTalentPlan()
    if type(FHKEllesmereDB)~='table' then FHKEllesmereDB={} end
    local s=FHKEllesmereDB.talentPlan
    if type(s)~='table' or s.class~=Class() then s={class=Class(),picks={},auto=false};FHKEllesmereDB.talentPlan=s end
    if type(s.picks)~='table' then s.picks={} end
    if type(s.auto)~='boolean' then s.auto=false end
    -- choices[nodeID]=entryID: which entry of a choice talent is planned (review R3-5).
    if type(s.choices)~='table' then s.choices={} end
    for i=#s.picks,1,-1 do
        local p=s.picks[i]
        if type(p)~='table' or not Number(p.node) then table.remove(s.picks,i) end
    end
    return s
end
function P.LevelOf(index) return FIRST_LEVEL+index-1 end

-------------------------------------------------------------------------------
-- The tree, read live: nodeID -> {x, y, entries={{entry, spell, name, icon, max}}, rank, max}
-------------------------------------------------------------------------------
function P.Config()
    local CT=C_ClassTalents
    local id=CT and Read(CT.GetActiveConfigID)
    return Number(id) and id or nil
end
function P.Tree()
    local T,config=C_Traits,P.Config()
    if not (T and config) then return nil end
    local info=Read(T.GetConfigInfo,config)
    if type(info)~='table' or type(info.treeIDs)~='table' then return nil end
    local nodes,order={},{}
    -- seen[nodeID]: 'shown' (drawn), 'hidden' (read, not drawn) or 'unread' (no readable info): F1.P70425-PI12
    -- tells a removed talent from an unreadable one. nil when the tree's node list itself is unreadable.
    local seen
    -- As Blizzard's talent frame does: the first tree only, without SubTreeSelection or sub-tree
    -- nodes (bookkeeping nodes placed far from the tree, which squashed the drawn tree into a corner).
    local selection=Enum and Enum.TraitNodeType and Enum.TraitNodeType.SubTreeSelection
    for _,tree in ipairs({info.treeIDs[1]}) do
        local ids=Read(T.GetTreeNodes,tree)
        if type(ids)=='table' then seen={} end
        for _,nodeID in ipairs(type(ids)=='table' and ids or {}) do
            local n=Read(T.GetNodeInfo,config,nodeID)
            seen[nodeID]=type(n)=='table' and 'hidden' or 'unread'
            if type(n)=='table' and n.isVisible~=false and Number(n.posX) and Number(n.posY) and type(n.entryIDs)=='table' and #n.entryIDs>0
                and not (selection~=nil and n.type==selection) and n.subTreeID==nil then
                seen[nodeID]='shown'
                local node={id=nodeID,x=n.posX,y=n.posY,rank=Number(n.activeRank) and n.activeRank or 0,max=Number(n.maxRanks) and n.maxRanks or 1,entries={},
                    active=type(n.activeEntry)=='table' and n.activeEntry.entryID or nil,groups=type(n.groupIDs)=='table' and n.groupIDs or {}}
                for _,entryID in ipairs(n.entryIDs) do
                    local e=Read(T.GetEntryInfo,config,entryID)
                    local d=type(e)=='table' and e.definitionID and Read(T.GetDefinitionInfo,e.definitionID)
                    local spell=type(d)=='table' and Number(d.spellID) and d.spellID or nil
                    local name=spell and (Read(C_Spell and C_Spell.GetSpellName,spell) or nil)
                    local icon=spell and (Read(C_Spell and C_Spell.GetSpellTexture,spell) or nil)
                    node.entries[#node.entries+1]={entry=entryID,spell=spell,name=d and d.overrideName or name,icon=d and d.overrideIcon or icon,
                        max=type(e)=='table' and Number(e.maxRanks) and e.maxRanks or node.max}
                end
                nodes[nodeID]=node;order[#order+1]=node
            end
        end
    end
    return nodes,order,config,info.treeIDs[1],seen
end

-------------------------------------------------------------------------------
-- The plan: an ordered list of {node, entry}; each element is one talent point.
-------------------------------------------------------------------------------
local blockedNode -- the plan pick last reported as blocked, so the reason is said once (reset on edits)
function P.Planned(nodeID,upto)
    local n=0
    for i,p in ipairs(NS.EllesmereTalentPlan().picks) do
        if upto and i>upto then break end
        if p.node==nodeID then n=n+1 end
    end
    return n
end
-- Choice talents (review R3-5): the entry planned for a node is the one the player switched to,
-- else the one already planned, else the one the character has, else the first.
function P.ChoiceEntry(node)
    if not node or type(node.entries)~='table' then return nil end
    local s=NS.EllesmereTalentPlan()
    local want=s.choices[node.id]
    if want==nil then for _,p in ipairs(s.picks) do if p.node==node.id then want=p.entry;break end end end
    if want==nil then want=node.active end
    for _,e in ipairs(node.entries) do if e.entry==want then return e end end
    return node.entries[1]
end
function P.CycleChoice(node)
    if not node or type(node.entries)~='table' or #node.entries<2 then return false end
    local cur=P.ChoiceEntry(node)
    local nextEntry=node.entries[1]
    for i,e in ipairs(node.entries) do if e==cur then nextEntry=node.entries[i%#node.entries+1] end end
    local s=NS.EllesmereTalentPlan()
    s.choices[node.id]=nextEntry.entry
    for _,p in ipairs(s.picks) do if p.node==node.id then p.entry=nextEntry.entry end end
    blockedNode=nil
    return true
end
function P.Add(node,entry)
    if not node then return false end
    if P.Planned(node.id)>=node.max then return false end
    local picks=NS.EllesmereTalentPlan().picks
    if #picks>=60 then return false end
    local choice=P.ChoiceEntry(node)
    picks[#picks+1]={node=node.id,entry=entry or (choice and choice.entry)}
    blockedNode=nil
    return true
end
function P.RemoveLast(nodeID)
    local picks=NS.EllesmereTalentPlan().picks
    for i=#picks,1,-1 do if picks[i].node==nodeID then table.remove(picks,i);blockedNode=nil;return true end end
    return false
end
function P.Clear() NS.EllesmereTalentPlan().picks={};blockedNode=nil end
-- The next pick the character does not have yet, in plan order (ranks already owned fill the
-- earliest picks of their talent first).
-- A drawn node still holds the planned entry (a pick saved without one takes the node's own).
local function Holds(node,entry)
    if entry==nil then return true end
    for _,e in ipairs(node.entries) do if e.entry==entry then return true end end
    return false
end
-- A pick whose node or entry no longer holds it (a game update removed or moved the talent, F1.P70425-PI12) is
-- skipped and never bought: its point never goes to whatever talent sits in that node now.
function P.Next(nodes)
    nodes=nodes or select(1,P.Tree())
    if not nodes then return nil end
    local used={}
    for i,p in ipairs(NS.EllesmereTalentPlan().picks) do
        local node=nodes[p.node]
        if node and Holds(node,p.entry) then
            used[p.node]=(used[p.node] or 0)+1
            if used[p.node]>node.rank then return p,node,i end
        end
    end
end
-- Picks the readable tree no longer holds: the node is gone from the tree's node list, is read but no longer drawn,
-- or no longer has the planned entry. An unreadable node or node list is unknown, never reported (AGENTS: unknown).
function P.Stale(nodes,seen)
    local out={}
    if type(nodes)~='table' or type(seen)~='table' then return out end
    for i,p in ipairs(NS.EllesmereTalentPlan().picks) do
        local state,node=seen[p.node],nodes[p.node]
        if state==nil or state=='hidden' or (node and not Holds(node,p.entry)) then out[#out+1]=i end
    end
    return out
end
-- One chat line per stale pick per session (the S48 "plan paused" style); the pick stays in the plan.
local told={}
function P.ReportStale(nodes,config,seen)
    local picks=NS.EllesmereTalentPlan().picks
    local T=C_Traits
    local n=0
    for _,i in ipairs(P.Stale(nodes,seen)) do
        local p=picks[i]
        local key=i..':'..tostring(p.node)..':'..tostring(p.entry)
        if not told[key] then
            told[key]=true
            local e=T and config and p.entry and Read(T.GetEntryInfo,config,p.entry)
            local d=type(e)=='table' and e.definitionID and Read(T.GetDefinitionInfo,e.definitionID)
            local spell=type(d)=='table' and Number(d.spellID) and d.spellID or nil
            local name=type(d)=='table' and type(d.overrideName)=='string' and d.overrideName
                or (spell and Read(C_Spell and C_Spell.GetSpellName,spell)) or nil
            local what=type(name)=='string' and name or 'The talent'
            Say(('Talent plan: %s planned for level %d is no longer in your talent tree (a game update moved or removed it). It stays in your plan and is skipped; open /fhktalentplan to change it.'):format(what,P.LevelOf(i)))
            n=n+1
        end
    end
    return n
end
function NS.EllesmereNextPlannedTalent()
    local p,node=P.Next()
    if not p then return nil end
    for _,e in ipairs(node.entries) do if e.entry==p.entry then return e.name end end
    return node.entries[1] and node.entries[1].name
end

-- Learning: strictly in plan order, out of combat, only while points are there to spend.
local learning=false
function P.Learn()
    local s=NS.EllesmereTalentPlan()
    if learning or not s.auto or Read(_G.InCombatLockdown)~=false then return 0 end
    local T,CT=C_Traits,C_ClassTalents
    if not T then return 0 end
    -- No point to spend: nothing to read (review R2-12).
    if CT and Read(CT.HasUnspentTalentPoints)==false then return 0 end
    -- Picks the player staged in Blizzard's talent frame are theirs to apply: never commit them (R2-6).
    local start=P.Config()
    if start and Read(T.ConfigHasStagedChanges,start)==true then return 0 end
    learning=true
    local count,names=0,{}
    -- Ranks bought in this pass, per node: an activeRank that leaves staged purchases out never
    -- makes the loop buy the same talent twice (R2-7).
    local before,bought={}, {}
    for pass=1,60 do
        local nodes,_,config,_,seen=P.Tree()
        if pass==1 then P.ReportStale(nodes,config,seen) end
        for id,c in pairs(bought) do local n=nodes and nodes[id];if n and n.rank<before[id]+c then n.rank=before[id]+c end end
        local p,node,index=P.Next(nodes)
        if not (p and config) then break end
        if Read(T.CanPurchaseRank,config,p.node,p.entry)~=true then
            -- Points are waiting but the next pick is not available yet: name it once (S48).
            local CT=C_ClassTalents
            if CT and Read(CT.HasUnspentTalentPoints)==true and blockedNode~=p.node then
                blockedNode=p.node
                local name
                for _,e in ipairs(node.entries or {}) do if e.entry==p.entry then name=e.name end end
                Say('Talent plan paused at '..(name or 'the next pick')..': it is not available yet. Spend points earlier in its tree or learn what it needs, or change the plan.')
            end
            break
        end
        blockedNode=nil
        local ok
        if #node.entries>1 and type(T.SetSelection)=='function' and node.active~=p.entry then ok=Read(T.SetSelection,config,p.node,p.entry)
        else ok=Read(T.PurchaseRank,config,p.node) end
        if ok~=true then break end
        if before[p.node]==nil then before[p.node]=node.rank-(bought[p.node] or 0) end
        bought[p.node]=(bought[p.node] or 0)+1
        count=count+1
        for _,e in ipairs(node.entries) do if e.entry==p.entry then names[#names+1]=(e.name or '?')..' ('..P.Planned(p.node,index)..'/'..node.max..')' end end
    end
    local config=P.Config()
    if count>0 and config and (Read(T.ConfigHasStagedChanges,config)~=false) then
        -- Commit the way Forever's own talent frame does (C_ClassTalents), and check it (R2-6).
        local committed
        if CT and type(CT.CommitConfig)=='function' then committed=Read(CT.CommitConfig) else committed=Read(T.CommitConfig,config) end
        if committed~=true then
            Read(T.RollbackConfig,config)
            count=0
            Say('Talent plan: the game did not accept the change, so nothing was learned. It tries again after your next talent point or combat.')
        end
    end
    learning=false
    if count>0 then Say('Learned '..table.concat(names,', ')..' from your talent plan.') end
    if P.Refresh then P.Refresh() end
    return count
end

-------------------------------------------------------------------------------
-- The planner window, in Ellesmere's popup style (its background, edge, font, styled buttons
-- and popup scale), one column per talent tree as in Forever's own talent frame.
-------------------------------------------------------------------------------
local frame,buttons,orderLines,headers=nil,{},{},{}
local W,H,PAD,TOP,FOOT,LIST_W,HEAD_H=1080,660,16,64,52,220,48
local LINE_H=12
local function Text(parent,size,outline)
    local fs
    if type(EUI.MakeFont)=='function' then fs=EUI.MakeFont(parent,size,outline and 'OUTLINE' or nil)
    else
        fs=parent:CreateFontString(nil,'OVERLAY')
        local path=Read(EUI.GetFontPath,'extras')
        fs:SetFont(type(path)=='string' and path or 'Fonts\\FRIZQT__.TTF',size,outline and 'OUTLINE' or '')
    end
    return fs
end
local function Accent()
    local c=EUI.ELLESMERE_GREEN
    if type(c)=='table' and Number(c.r) and Number(c.g) and Number(c.b) then return c.r,c.g,c.b end
    return .05,.82,.62
end
local function Hex(r,g,b) return ('%02x%02x%02x'):format(math.floor(r*255+.5),math.floor(g*255+.5),math.floor(b*255+.5)) end
-- Maxed draws in the caution token (G-NEW-32 VC-10, style guide 5a-ii), WoW gold until a player changes Caution.
local function Gold()
    local c=type(NS.Colours)=='table' and NS.Colours.caution
    if type(c)=='table' and Number(c[1]) and Number(c[2]) and Number(c[3]) then return c[1],c[2],c[3] end
    return 1,.82,0
end
local function Solid(parent,layer,r,g,b,a)
    local t=parent:CreateTexture(nil,layer);t:SetColorTexture(r,g,b,a);return t
end
local function StyledButton(parent,w,h,text,onClick)
    local b=CreateFrame('Button',nil,parent);b:SetSize(w,h)
    if type(EUI.MakeStyledButton)=='function' and type(EUI.WB_COLOURS)=='table' then
        EUI.MakeStyledButton(b,text,11,EUI.WB_COLOURS,onClick)
    else
        Solid(b,'BACKGROUND',0,0,0,.5):SetAllPoints();Read(EUI.MakeBorder,b,1,1,1,.3)
        local fs=Text(b,11);fs:SetPoint('CENTER');fs:SetText(text);b:SetScript('OnClick',onClick)
    end
    return b
end
local function Rescale()
    -- The same physical size as Ellesmere's dialogs (GetPopupScale x PopupBump), kept on screen.
    local s,bump=Read(EUI.GetPopupScale),Read(EUI.PopupBump,1)
    frame:SetScale((Number(s) and Number(bump) and s*bump>0) and s*bump or 1)
    Read(EUI.ClampPopupToScreen,frame,W,H)
end
local function Build()
    if frame then return end
    frame=CreateFrame('Frame','FHKEllesmereTalentPlanner',UIParent)
    frame:SetSize(W,H);frame:SetPoint('CENTER');frame:SetFrameStrata('DIALOG');frame:SetClampedToScreen(true)
    frame:EnableMouse(true);frame:SetMovable(true);frame:RegisterForDrag('LeftButton')
    frame:SetScript('OnDragStart',frame.StartMoving);frame:SetScript('OnDragStop',frame.StopMovingOrSizing)
    Solid(frame,'BACKGROUND',.077,.068,.058,.97):SetAllPoints()
    frame.border=Read(EUI.MakeBorder,frame,1,1,1,.15)
    frame.title=Text(frame,16);frame.title:SetPoint('TOPLEFT',PAD,-14);frame.title:SetTextColor(1,1,1,1)
    frame.title:SetText('Talent Planner')
    frame.hint=Text(frame,11);frame.hint:SetPoint('TOPLEFT',frame.title,'BOTTOMLEFT',0,-5);frame.hint:SetTextColor(1,1,1,.55)
    frame.hint:SetText('Left click plans the next rank. Right click removes it. Shift or middle click switches a choice talent. The small number is the level you learn it at.')
    frame.close=CreateFrame('Button',nil,frame);frame.close:SetSize(24,24);frame.close:SetPoint('TOPRIGHT',-8,-8)
    frame.close.x=Text(frame.close,16);frame.close.x:SetPoint('CENTER');frame.close.x:SetText('x');frame.close.x:SetTextColor(1,1,1,.5)
    frame.close:SetScript('OnEnter',function(self) self.x:SetTextColor(1,1,1,1) end)
    frame.close:SetScript('OnLeave',function(self) self.x:SetTextColor(1,1,1,.5) end)
    frame.close:SetScript('OnClick',function() frame:Hide() end)
    local rule=Solid(frame,'ARTWORK',1,1,1,.08);rule:SetHeight(1)
    rule:SetPoint('TOPLEFT',PAD,-TOP+8);rule:SetPoint('TOPRIGHT',-PAD,-TOP+8)
    frame.tree=CreateFrame('Frame',nil,frame)
    frame.tree:SetPoint('TOPLEFT',PAD,-TOP);frame.tree:SetSize(W-PAD*3-LIST_W,H-TOP-FOOT)
    frame.list=CreateFrame('Frame',nil,frame)
    frame.list:SetPoint('TOPLEFT',frame.tree,'TOPRIGHT',PAD,0);frame.list:SetSize(LIST_W,H-TOP-FOOT)
    Solid(frame.list,'BACKGROUND',0,0,0,.25):SetAllPoints();Read(EUI.MakeBorder,frame.list,1,1,1,.08)
    frame.listTitle=Text(frame.list,12);frame.listTitle:SetPoint('TOPLEFT',10,-8);frame.listTitle:SetText('Learn Order')
    frame.more=Text(frame.list,10);frame.more:SetPoint('BOTTOMLEFT',10,8);frame.more:SetTextColor(1,1,1,.45)
    frame.legend=Text(frame,10);frame.legend:SetPoint('BOTTOMLEFT',PAD,20);frame.legend:SetTextColor(1,1,1,.5)
    frame.clear=StyledButton(frame,110,26,'Clear Plan',function() P.Clear();P.Refresh() end)
    frame.clear:SetPoint('BOTTOMRIGHT',-PAD,13)
    frame.learn=StyledButton(frame,130,26,'Learn Now',function()
        local s=NS.EllesmereTalentPlan();local was=s.auto;s.auto=true;P.Learn();s.auto=was
    end)
    frame.learn:SetPoint('RIGHT',frame.clear,'LEFT',-8,0)
    frame:Hide()
    if type(UISpecialFrames)=='table' then table.insert(UISpecialFrames,'FHKEllesmereTalentPlanner') end
end
local FEEL={} -- Match Action Bars for Pushed and Highlight Type
local function NodeButton(i)
    if buttons[i] then return buttons[i] end
    local b=CreateFrame('Button',nil,frame.tree)
    b:SetSize(32,32);b:RegisterForClicks('LeftButtonUp','RightButtonUp','MiddleButtonUp')
    b.icon=b:CreateTexture(nil,'ARTWORK');b.icon:SetAllPoints();b.icon:SetTexCoord(.08,.92,.08,.92)
    b.border=Read(EUI.MakeBorder,b,1,1,1,.15)
    b.rank=Text(b,10,true);b.rank:SetPoint('BOTTOMRIGHT',b,'BOTTOMRIGHT',-1,2)
    b.plan=Text(b,10,true);b.plan:SetPoint('TOPLEFT',b,'TOPLEFT',2,-2)
    b:SetScript('OnClick',function(self,mouse)
        local switch=mouse=='MiddleButton' or (mouse=='LeftButton' and Read(_G.IsShiftKeyDown)==true)
        if switch and #self.node.entries>1 then P.CycleChoice(self.node)
        elseif mouse=='RightButton' then P.RemoveLast(self.node.id)
        elseif mouse=='LeftButton' then P.Add(self.node) end
        P.Refresh()
    end)
    b:SetScript('OnEnter',function(self)
        local e=self.node and P.ChoiceEntry(self.node)
        if GameTooltip and e and e.spell then
            GameTooltip:SetOwner(self,'ANCHOR_RIGHT')
            if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(e.spell) else GameTooltip:SetText(e.name or '') end
            if #self.node.entries>1 and GameTooltip.AddLine then GameTooltip:AddLine('Choice talent: Shift or middle click switches it.',.6,.8,1) end
            GameTooltip:Show()
        end
    end)
    b:SetScript('OnLeave',function() if GameTooltip then GameTooltip:Hide() end end)
    -- Pushed / highlight art (patch 2 B6, agent M): the Ellesmere action bars' choice, like the
    -- dialog's own Ellesmere-styled buttons; the planner is a dialog, so it has no rows of its own.
    if NS.ApplyEllesmereButtonFeel then NS.ApplyEllesmereButtonFeel(b,FEEL) end
    buttons[i]=b
    return b
end
local function Header(i)
    if headers[i] then return headers[i] end
    local h=CreateFrame('Frame',nil,frame.tree);h:SetHeight(32)
    h.icon=h:CreateTexture(nil,'ARTWORK');h.icon:SetSize(30,30);h.icon:SetPoint('LEFT',0,0);h.icon:SetTexCoord(.08,.92,.08,.92)
    h.iconFrame=CreateFrame('Frame',nil,h);h.iconFrame:SetAllPoints(h.icon);Read(EUI.MakeBorder,h.iconFrame,1,1,1,.2)
    h.name=Text(h,14);h.name:SetPoint('TOPLEFT',h.icon,'TOPRIGHT',8,-1);h.name:SetTextColor(1,1,1,1)
    h.points=Text(h,10);h.points:SetPoint('BOTTOMLEFT',h.icon,'BOTTOMRIGHT',8,1);h.points:SetTextColor(1,1,1,.55)
    h.rule=Solid(frame.tree,'ARTWORK',1,1,1,.06);h.rule:SetWidth(1)
    headers[i]=h
    return h
end
-- The tree's groups (Beast Mastery, Marksmanship, Survival...) in display order, with points spent.
function P.Groups(tree,config)
    local T=C_Traits
    local infos=tree and T and Read(T.GetGroupDisplayInfoByTreeID,tree)
    if type(infos)~='table' or #infos==0 then return {} end
    local list,ids={},{}
    for _,d in ipairs(infos) do
        if type(d)=='table' and Number(d.groupID) then
            list[#list+1]={id=d.groupID,name=d.displayName,icon=d.icon,order=Number(d.orderIndex) and d.orderIndex or #list}
            ids[#ids+1]=d.groupID
        end
    end
    table.sort(list,function(a,b) return a.order<b.order end)
    local cur=config and Read(T.GetGroupCurrencyInfo,config,ids)
    for _,g in ipairs(list) do
        for _,c in ipairs(type(cur)=='table' and cur or {}) do
            local ci=type(c)=='table' and c.traitNodeGroupID==g.id and type(c.currencyInfos)=='table' and c.currencyInfos[1]
            if type(ci)=='table' and Number(ci.spent) then g.spent=ci.spent end
        end
    end
    return list
end
-- Grid indexes for a column's nodes: distinct x and y values (clustered within TOLERANCE, in
-- Blizzard's tenth-of-a-pixel units) become 1-based column and row numbers, so an outlier node
-- only adds one column or row instead of stretching the scale. Returns {at={[node]={c,r}},cols,rows}.
local TOLERANCE=150
local function Ranks(values)
    table.sort(values)
    local index,ranks,last={},0,nil
    for _,v in ipairs(values) do
        if last==nil or v-last>TOLERANCE then ranks=ranks+1 end
        index[v]=ranks;last=v
    end
    return index,ranks
end
function P.Grid(list)
    local xs,ys,seenX,seenY={},{},{},{}
    for _,n in ipairs(list) do
        if not seenX[n.x] then seenX[n.x]=true;xs[#xs+1]=n.x end
        if not seenY[n.y] then seenY[n.y]=true;ys[#ys+1]=n.y end
    end
    local xi,cols=Ranks(xs)
    local yi,rows=Ranks(ys)
    local at={}
    for _,n in ipairs(list) do at[n]={xi[n.x],yi[n.y]} end
    return {at=at,cols=cols,rows=rows}
end
function P.Refresh()
    if not frame or not frame:IsShown() then return end
    local nodes,order,config,tree=P.Tree()
    for _,b in ipairs(buttons) do b:Hide() end
    for _,h in ipairs(headers) do h:Hide();h.rule:Hide() end
    for _,l in ipairs(orderLines) do l:SetText('') end
    frame.more:SetText('')
    if not nodes or #order==0 then
        frame.hint:SetText('Talents are not readable yet. Open it again after your first talent point (level 10).');return
    end
    local ar,ag,ab=Accent()
    frame.listTitle:SetTextColor(ar,ag,ab,1)
    -- The legend names the state in the colour drawn, never a colour name (VC-10: the accent is not always green).
    local gr,gg,gb=Gold()
    frame.legend:SetText(('|cff%sMaxed|r     |cff%sPlanned|r     Learned'):format(Hex(gr,gg,gb),Hex(ar,ag,ab)))
    -- Columns: one per group, as Forever's talent frame draws them; one column when groups are unknown.
    local groups=P.Groups(tree,config)
    local colOf,cols={},{}
    for i,g in ipairs(groups) do colOf[g.id]=i;cols[i]={group=g,nodes={},planned=0} end
    if #cols==0 then cols[1]={nodes={},planned=0} end
    for _,n in ipairs(order) do
        local c
        for _,gid in ipairs(n.groups or {}) do c=c or colOf[gid] end
        n.col=c or 1
        local col=cols[n.col];col.nodes[#col.nodes+1]=n
    end
    local picks=NS.EllesmereTalentPlan().picks
    for i,p in ipairs(picks) do
        local n=nodes[p.node]
        if n and P.Planned(p.node,i)>n.rank then cols[n.col].planned=cols[n.col].planned+1 end
    end
    -- Rank-based grid (player report A7, 2026-10-07: with distance scaling, one far node squeezed a
    -- whole tree into a point). Within each column the distinct x positions become grid columns and
    -- the distinct y positions grid rows; absolute distances are ignored. One cell size for every
    -- column keeps the trees matching.
    local colW=frame.tree:GetWidth()/#cols
    local areaH=frame.tree:GetHeight()-HEAD_H-8
    local cell=44
    for _,col in ipairs(cols) do
        col.grid=P.Grid(col.nodes)
        if col.grid.cols>0 then cell=math.min(cell,(colW-24)/col.grid.cols,areaH/col.grid.rows) end
    end
    cell=math.max(16,math.floor(cell))
    local size=math.max(14,math.min(36,cell-6))
    local firstLevel={}
    for i,p in ipairs(picks) do if not firstLevel[p.node] then firstLevel[p.node]=P.LevelOf(i) end end
    local bi=0
    for c,col in ipairs(cols) do
        local left=(c-1)*colW
        if col.group then
            local h=Header(c);h:ClearAllPoints();h:SetPoint('TOPLEFT',frame.tree,'TOPLEFT',left+12,-4);h:SetWidth(colW-24)
            h.icon:SetTexture(col.group.icon or 134400);h.name:SetText(col.group.name or '')
            local extra=col.planned>0 and ('     |cff%s+%d planned|r'):format(Hex(ar,ag,ab),col.planned) or ''
            h.points:SetText(('%d spent%s'):format(col.group.spent or 0,extra))
            h:Show()
            if c>1 then
                h.rule:ClearAllPoints();h.rule:SetPoint('TOPLEFT',frame.tree,'TOPLEFT',left,0)
                h.rule:SetPoint('BOTTOMLEFT',frame.tree,'BOTTOMLEFT',left,0);h.rule:Show()
            end
        end
        local x0=left+math.max(12,(colW-col.grid.cols*cell)/2)+(cell-size)/2
        for _,n in ipairs(col.nodes) do
            bi=bi+1
            local b=NodeButton(bi);b.node=n
            b:SetSize(size,size)
            b:ClearAllPoints()
            local at=col.grid.at[n]
            b:SetPoint('TOPLEFT',frame.tree,'TOPLEFT',x0+(at[1]-1)*cell,-(HEAD_H+(at[2]-1)*cell))
            local e=P.ChoiceEntry(n)
            b.icon:SetTexture(e and e.icon or 134400)
            local planned=P.Planned(n.id)
            local idle=n.rank==0 and planned==0
            b.icon:SetDesaturated(idle);b.icon:SetAlpha(idle and .5 or 1)
            if planned>n.rank then b.rank:SetText(planned..'/'..n.max);b.rank:SetTextColor(ar,ag,ab,1)
            else b.rank:SetText(n.rank..'/'..n.max);b.rank:SetTextColor(1,1,1,idle and .55 or 1) end
            b.plan:SetText(firstLevel[n.id] and tostring(firstLevel[n.id]) or '');b.plan:SetTextColor(ar,ag,ab,1)
            local r,g,bl,a=1,1,1,.15
            if n.rank>=n.max then r,g,bl=gr,gg,gb;a=1 elseif planned>n.rank then r,g,bl,a=ar,ag,ab,1 elseif n.rank>0 then r,g,bl,a=1,1,1,.85 end
            if b.border and b.border.SetColor then b.border:SetColor(r,g,bl,a) end
            b:Show()
        end
    end
    -- The learn order: level, talent and rank; learned picks dimmed.
    local rows=math.floor((frame.list:GetHeight()-50)/LINE_H)
    for i=1,math.min(#picks,rows) do
        local line=orderLines[i]
        if not line then
            line=Text(frame.list,11);line:SetPoint('TOPLEFT',frame.list,'TOPLEFT',10,-28-(i-1)*LINE_H)
            line:SetWidth(LIST_W-20);line:SetJustifyH('LEFT');line:SetWordWrap(false);orderLines[i]=line
        end
        local p=picks[i];local n=nodes[p.node];local name='?'
        if n then for _,e in ipairs(n.entries) do if e.entry==p.entry then name=e.name or '?' end end end
        line:SetText(('%d   %s %d/%d'):format(P.LevelOf(i),name,P.Planned(p.node,i),n and n.max or 0))
        local done=n and P.Planned(p.node,i)<=n.rank
        if done then line:SetTextColor(1,1,1,.35) else line:SetTextColor(1,1,1,.9) end
    end
    if #picks>rows then frame.more:SetText(('+%d more'):format(#picks-rows)) end
    if #picks==0 then frame.more:SetText('Click talents to plan them.') end
end
-- /fhktalentplan dump: what the client reports, for a layout bug report (trees, node types, extents).
function P.Dump()
    local T,config=C_Traits,P.Config()
    local info=T and config and Read(T.GetConfigInfo,config)
    if type(info)~='table' or type(info.treeIDs)~='table' then Say('Talent dump: no talent config.');return end
    Say(('Talent dump: config %s, %d tree(s).'):format(tostring(config),#info.treeIDs))
    for t,tree in ipairs(info.treeIDs) do
        local ids=Read(T.GetTreeNodes,tree);local shown,hidden,types,minX,maxX,minY,maxY=0,0,{},math.huge,-math.huge,math.huge,-math.huge
        for _,nodeID in ipairs(type(ids)=='table' and ids or {}) do
            local n=Read(T.GetNodeInfo,config,nodeID)
            if type(n)=='table' then
                local key=tostring(n.type)..(n.subTreeID and '/sub' or '')..(n.isVisible==false and '/hidden' or '')
                types[key]=(types[key] or 0)+1
                if n.isVisible~=false and Number(n.posX) and Number(n.posY) then shown=shown+1
                    minX,maxX,minY,maxY=math.min(minX,n.posX),math.max(maxX,n.posX),math.min(minY,n.posY),math.max(maxY,n.posY)
                else hidden=hidden+1 end
            end
        end
        local parts={};for k,v in pairs(types) do parts[#parts+1]=k..'='..v end;table.sort(parts)
        Say(('tree %d (id %s): %d shown, %d hidden; x %s..%s, y %s..%s; types %s'):format(t,tostring(tree),shown,hidden,tostring(minX),tostring(maxX),tostring(minY),tostring(maxY),table.concat(parts,' ')))
    end
    local _,order=P.Tree();Say(('Planner draws %d node(s).'):format(order and #order or 0))
end
-- Closing the window re-syncs (our own frame's OnHide, through the core's NS.FrameScript, F4.RF-CORESVC).
local function OnPlannerHidden() NS.SyncEllesmereTalentPlanner() end
function NS.OpenEllesmereTalentPlanner()
    if Read(_G.InCombatLockdown)==true then Say('The talent planner opens out of combat.');return end
    Build();Rescale();frame:Show();P.Refresh()
    do local nodes,_,config,_,seen=P.Tree();P.ReportStale(nodes,config,seen) end
    NS.FrameScript(frame,'OnHide','talentPlanner.sync',OnPlannerHidden)
    NS.SyncEllesmereTalentPlanner()
end
SLASH_FHKTALENTPLAN1='/fhktalentplan'
SlashCmdList.FHKTALENTPLAN=function(msg)
    if type(msg)=='string' and msg:lower():match('^%s*dump') then P.Dump() else NS.OpenEllesmereTalentPlanner() end
end

local driver=CreateFrame('Frame')
driver:SetScript('OnEvent',function(_,event)
    if event=='PLAYER_REGEN_ENABLED' or event=='PLAYER_LEVEL_UP' or event=='TRAIT_CONFIG_UPDATED' or event=='PLAYER_LOGIN' or event=='TRAIT_TREE_CURRENCY_INFO_UPDATED' then
        if C_Timer and C_Timer.After then C_Timer.After(.5,function() P.Learn();P.Refresh() end) else P.Learn() end
    end
end)
function NS.SyncEllesmereTalentPlanner()
    driver:UnregisterAllEvents()
    -- Zero cost while unused (R2-12): only with Learn Planned Talents on or the window open.
    if not (NS.EllesmereTalentPlan().auto or (frame and frame:IsShown())) then return end
    for _,event in ipairs({'PLAYER_LOGIN','PLAYER_LEVEL_UP','TRAIT_CONFIG_UPDATED','PLAYER_REGEN_ENABLED','TRAIT_TREE_CURRENCY_INFO_UPDATED'}) do
        if not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid(event) then driver:RegisterEvent(event) end
    end
end
-- Saved settings arrive after this file loads: the first sync waits for login.
local boot=CreateFrame('Frame')
boot:RegisterEvent('PLAYER_LOGIN')
boot:SetScript('OnEvent',function(self) self:UnregisterAllEvents();NS.SyncEllesmereTalentPlanner()
    if NS.EllesmereTalentPlan().auto and C_Timer and C_Timer.After then C_Timer.After(1,function() P.Learn() end) end end)

-- The Warnings row's Reset turns Learn Planned Talents off (stress test); the plan itself stays.
if NS.OnEllesmereRowReset then NS.OnEllesmereRowReset('EllesmereUIQoL',function() NS.EllesmereTalentPlan().auto=false;NS.SyncEllesmereTalentPlanner() end) end
function NS.AddEllesmereTalentPlannerOptions(Row)
    Row({type='button',text='Talent Planner',tooltip='Your class talent tree: click talents in the order you want them, each stamped with the level you learn it at. Also /fhktalentplan.',
        onClick=function() NS.OpenEllesmereTalentPlanner() end},
        {type='toggle',text='Learn Planned Talents',
        tooltip='When you have a talent point, learns the next talents of your plan in order, out of combat, and lists them in chat. Off: the Unspent Talent warning names the next planned talent. Talents cost gold to reset.',
        getValue=function() return NS.EllesmereTalentPlan().auto end,setValue=function(v) NS.EllesmereTalentPlan().auto=v;NS.SyncEllesmereTalentPlanner();if v then P.Learn() end end})
end
