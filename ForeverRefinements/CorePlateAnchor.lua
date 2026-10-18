if EUI_CLIENT_BLOCKED then return end
-- CorePlateAnchor (core: a shared helper for every nameplate element of ours; F4.BUG-CLASSICON, 2026-10-17).
-- The Blizzard nameplate base frame (C_NamePlate.GetNamePlateForUnit) is a large invisible hit box. Ellesmere draws
-- its plate inside it, centred and lifted (enemy: EUI_Nameplates_Plate.lua:950-956; friendly full plate:
-- EllesmereUINameplatesFriendly.lua:1341-1350), and a friendly player's name-only plate is Blizzard's own name,
-- re-centred on its unit frame and lifted 26 px (EUI_Nameplates_Events.lua:336-341 and :393-402,
-- EllesmereUINameplatesFriendly.lua:296-311; Ellesmere 9.5.5@588483b9). So an element anchored to the base frame's
-- edge sits far from what the player sees (the player, 2026-10-17: "class icons sit massively off the nameplate").
-- NS.PlateAnchorFrame(unit[, base]) returns anchor, host, kind:
--   1. Ellesmere's health bar on its enemy plate (EllesmereNameplates_NS.plates[unit]) or on its friendly full
--      plate (.friendlyPlates[unit]): the module's plain public state, never a `_` name (TIER_C section 6, R19);
--   2. else Blizzard's own unit frame while it sits on the base frame (FrameXML Blizzard_NamePlates.xml:93
--      UnitFrame, :294 name; Blizzard_NamePlateUnitFrame.lua:561-563 showOnlyName): its health bars, or its name
--      on a name-only plate (Ellesmere's friendly players by default);
--   3. else the base frame itself (kind 'plate').
-- kind is 'bar', 'name' or 'plate'; host is the frame whose OnHide means this anchor is going away (Ellesmere
-- releases a plate, or the plate switches mode). No geometry is read: sizes and points read secret in the plate tree.
-- NS.WatchPlateAnchor(host) adds one OnHide hook per host (Tier B on Ellesmere's plate frames, A on Blizzard's unit
-- frame; TIER_C section 3). NS.OnPlateAnchorHidden(key, fn) subscribes fn(host); fn nil unsubscribes. With no
-- subscriber a hook returns at once, so a feature that is off costs nothing here.
local NS=_G.FHKEllesmereNS
if not NS then return end
local function Plain(v) return v~=nil and not (issecretvalue and issecretvalue(v)) end
local function Region(r) return type(r)=='table' and Plain(r) and type(r.GetParent)=='function' end
-- A forbidden frame, or one whose answer is unreadable, is never anchored to.
local function Forbidden(f)
    local fn=f.IsForbidden
    if type(fn)~='function' then return false end
    local v=fn(f)
    return not Plain(v) or v==true
end
-- The health bar of an Ellesmere plate that shows this unit on this base frame now, else nil.
local function Bar(plate,unit,base)
    if type(plate)~='table' or Forbidden(plate) or not Plain(plate.unit) or plate.unit~=unit then return nil end
    if base and plate.nameplate~=base then return nil end
    local bar=plate.health
    if Region(bar) then return bar end
end

-- The frame a nameplate element of ours sits next to: Ellesmere's visible bar, else Blizzard's bar or name, else
-- the base frame (anchor, host, kind; nil for a unit with no plate).
function NS.PlateAnchorFrame(unit,base)
    if type(unit)~='string' or not Plain(unit) then return nil end
    if base==nil then
        local get=C_NamePlate and C_NamePlate.GetNamePlateForUnit
        if type(get)=='function' then
            local ok,b=pcall(get,unit)
            base=ok and b or nil
        end
    end
    if not Region(base) then base=nil end
    local np=rawget(_G,'EllesmereNameplates_NS')
    if type(np)=='table' then
        local list=np.plates
        local plate=type(list)=='table' and list[unit] or nil
        local bar=Bar(plate,unit,base)
        if bar then return bar,plate,'bar' end
        list=np.friendlyPlates
        plate=type(list)=='table' and list[unit] or nil
        bar=Bar(plate,unit,base)
        if bar then return bar,plate,'bar' end
    end
    if not base then return nil end
    local uf=base.UnitFrame
    if Region(uf) and not Forbidden(uf) and uf:GetParent()==base then
        local bars=uf.HealthBarsContainer
        if uf.showOnlyName~=true and Region(bars) then return bars,uf,'bar' end
        if Region(uf.name) then return uf.name,uf,'name' end
    end
    return base,base,'plate'
end

local hooked=setmetatable({},{__mode='k'})
local subs,count={},0
local failedKeys={}
local function HostHidden(host)
    if count==0 then return end
    -- RS-B13-4: a hook is a boundary. A subscriber that raises is reported once per key; the others still run.
    for key,fn in pairs(subs) do
        local ok,err=pcall(fn,host)
        if not ok and not failedKeys[key] then
            failedKeys[key]=true
            local report=type(geterrorhandler)=='function' and geterrorhandler()
            if type(report)=='function' then report(err) end
        end
    end
end
-- One OnHide hook per anchor host (true when it was added now).
function NS.WatchPlateAnchor(host)
    if type(host)~='table' or hooked[host] or type(host.HookScript)~='function' then return false end
    hooked[host]=true
    host:HookScript('OnHide',HostHidden)
    return true
end
-- fn(host) runs when a watched anchor host hides; fn nil removes the key.
function NS.OnPlateAnchorHidden(key,fn)
    if key==nil then return end
    if subs[key]~=nil then count=count-1 end
    subs[key]=fn
    failedKeys[key]=nil
    if fn~=nil then count=count+1 end
end
