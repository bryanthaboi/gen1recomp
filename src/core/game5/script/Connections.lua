-- Pokémon Center desks, Poké Transfer and Entree Forest common events.
-- The cartridge runs the receptionists, menus, saves and error branches.
-- Terminal owns connected sessions. A host that explicitly supplies only
-- a radio status can follow the same cartridge prompts without a server.
local Connections={}
local Terminal=require("src.core.game5.script.Terminal")
local Regulation=require("src.core.game5.battle.Regulation")
local Geonet=require("src.core.game5.script.Geonet")
local Props=require("src.core.game5.field.LeagueProps")
local Lifecycle=require("src.core.game5.Lifecycle")

function Connections.owns(member,id)
  return id==2101 or (member==869 or member==870) and (id==2105 or id==2106)
end

function Connections.run(s,id)
  if not Connections.owns(s.member,id) then return false end
  if id==2101 then
    require("src.core.game5.field.UnionRoom").reception(s.g)
  elseif s.g.wirelessAvailable==nil then
    Terminal.walk(s,id==2105)
  else
    -- Member 855 entries 6 and 7 walk behind the counter and back.
    -- The host stays on the field. Keep the two desk state markers
    -- and restore the caller's position when the application closes.
    local entering=id==2105
    s:write(0x4041,entering and 1 or 0)
    if not entering then
      local p,back=s.g.player,s.deskReturn
      if back and back.map==p.map then p.x,p.y,p.dir=back.x,back.y,back.dir end
      s.deskReturn=nil
      Lifecycle.setFlag(s.g,0x966,nil)
    end
  end
  return true
end

local function unavailable(s,label)
  local g=s.g
  g:say(label.."\nNintendo Wi-Fi Connection is unavailable.")
end

local function desk(s,id)
  return (s.g.text:get(471,id,true):gsub("{.-}",""))
end

local function gallery(s,kind)
  local g=s.g
  local state=g.player.services and g.player.services.activities
  local record=state and state[kind==1 and "photo" or "video"]
  if not record then return false end
  local label=kind==1 and "Musical Photo" or "Battle Video"
  if g:ask("Uploads are offline. View the "..label.." on this save?") then
    if kind==1 then require("src.core.game5.activities.MusicalPhoto").open(g,record)
    else require("src.core.game5.Recorder").play(g,record) end
  end
  return true
end

function Connections.install(C)
  local signal=C[0x13b]
  C[0x13b]=function(s)
    if s.member==878 then
      local p=s.g.player
      s.labSpot={x=p.x,y=p.y,dir=p.dir}
      return s:write(s:word(),1)
    end
    signal(s)
  end
  local connected={[0x13b]=C[0x13b],[0x1ba]=C[0x1ba]}
  Terminal.install(connected)
  C[0x152]=function(s) Geonet.open(s.g) end
  C[0xdb]=function(s)
    local p=s.g.player
    s.deskReturn={map=p.map,x=p.x,y=p.y,dir=p.dir}
  end
  -- Pal Pad registrations are separate from local trade records.
  C[0x15f]=function(s)
    local pad=s.g.palPad
    s:write(s:word(),pad and pad.friendCode and 1 or 0)
    s.slots[0]="" -- no Friend Code assigned to a local profile
  end
  C[0x160]=function(s)
    local pad=s.g.palPad
    s:write(s:word(),pad and pad.friends and #pad.friends or 0)
  end
  C[0x161]=function(s) unavailable(s,"Pokémon Wi-Fi Club") end
  C[0x162]=function(s) unavailable(s,desk(s,17)) end
  C[0x166]=function(s) unavailable(s,desk(s,18)) end
  -- The desk's connection check precedes the upload application. A
  -- local record can still play without changing the wireless result.
  local wireless=C[0x13b]
  C[0x13b]=function(s)
    if s.member==870 and not s.g.wirelessAvailable then
      local choice=s:read(0x8023)
      if choice==4 or choice==5 then gallery(s,s:read(0x8021)) end
    end
    wireless(s)
  end
  C[0x165]=function(s)
    local kind=s:value()
    assert(kind<=1,"invalid Global Terminal gallery")
    if not gallery(s,kind) then unavailable(s,desk(s,kind==0 and 12 or 11)) end
  end
  -- The party is the only supported source here. A failing team goes
  -- through common event 10260, including the list of seen exclusions.
  local institute=C[0x1ba]
  C[0x1ba]=function(s)
    if s.member~=870 then return institute(s) end
    local kind,dest=s:value(),s:word()
    assert(kind>=15 and kind<=19,"invalid Random Matchup rules")
    local rule=Regulation.read(s.g.cart,kind)
    s:write(dest,rule:fits(s.g.player.party) and 0 or 3)
  end
  C[0x164]=function(s)
    local kind,box=s:value(),s:value()
    assert(kind>=15 and kind<=19 and box<=1,"invalid Random Matchup")
    unavailable(s,desk(s,67+kind-15))
  end
  C[0x124]=function(s)
    local handle,clip=s:value(),s:value()
    Props.play(s,handle,clip,true)
  end
  C[0x1c0]=function(s)
    local result,score=require("src.core.game5.offline.TransferLab").run(s.g,function(g)
      local p,spot,mark=g.player,s.labSpot,s:read(0x40c5)
      local x,y,dir=p.x,p.y,p.dir
      p.x,p.y,p.dir=spot.x,spot.y,spot.dir
      s:write(0x40c5,0)
      local ok=require("src.core.game5.global.Link").write(g)
      p.x,p.y,p.dir=x,y,dir
      s:write(0x40c5,mark)
      return ok
    end)
    s.transferResult=result
    s.slots[0]=s.g.player.name
    if result<2 then s.limit.committed=true end
    s:write(0x4000,score)
  end
  C[0x1c1]=function(s)
    assert(s:byte()==0,"invalid Poké Transfer query")
    s:write(s:word(),assert(s.transferResult,"no Poké Transfer result"))
  end
  C[0x22e]=function(s) require("src.core.game5.script.Entree").enter(s) end
  C[0x22a]=function(s) require("src.core.game5.script.Entree").cross(s,s:value()) end
  for op,handler in pairs(connected) do
    local online,offline=handler,C[op]
    C[op]=function(s)
      if s.g.wirelessAvailable==nil then return online(s) end
      return offline(s)
    end
  end
end

return Connections
