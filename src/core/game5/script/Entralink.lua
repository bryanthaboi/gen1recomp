-- Members 558, 588 and 590. A local visit uses a snapshot of the other
-- adventure's waiting residents. No edits are made to that adventure.
local City=require("src.core.game5.field.BlackCity")
local Link={}

function Link.inside(p)
  local zone=p.map and tonumber(p.map:match("^zone:(%d+)$"))
  return zone and zone>=279 and zone<=288
end

-- Travel starts on an outdoor walking tile. Keep a plain return point
-- across Continue, independent of the selected card or the current slot.
function Link.valid(field,back)
  if type(back)~="table" or type(back.map)~="string" or not field then return false end
  local zone=field:zone(back.map)
  if not zone or not zone.matrix.owners or field:isRailMap(back.map) then return false end
  if back.dir~="up" and back.dir~="down" and back.dir~="left" and back.dir~="right" then return false end
  for _,key in ipairs({"x","y"}) do
    local n=back[key]
    if type(n)~="number" or n%1~=0 or n<0 or n>65535 then return false end
  end
  return true
end

local function travel(g,back)
  local p=g.player
  local target
  if back then
    target={map="zone:279",x=31,y=30,dir="up"}
  else
    local home=p.services.linkReturn
    if Link.valid(g.field,home) then
      local test=setmetatable({map=home.map,x=home.x,y=home.y},{__index=p})
      local tile=g.field:tile(test,test.x,test.y)
      if tile=="floor" or tile=="grass" then
        target={map=home.map,x=home.x,y=home.y,dir=home.dir}
      end
    end
    if not target then
      target=require("src.core.game5.field.ReturnPoints").blackout(g.field,p)
      if not target then return g:say("No safe return point is available.") end
    end
  end
  require("src.core.game5.Story").warp(g,target)
  if p.map==target.map then p.services.linkReturn=back end
end

function Link.visit(g)
  local p=g.player
  if g.script or g.mode~="menu" then return g:notice("Open the C-Gear from the field menu.") end
  local back
  if not Link.inside(p) then
    back={map=p.map,x=p.x,y=p.y,dir=p.dir}
    if p.stage<5 or p.rail or p.upper or p.cycling or not p.services or p.services.surf or not Link.valid(g.field,back) then
      return g:notice("Stand outside on foot to visit the Entralink.")
    end
    local tile=g.field:tile(p,p.x,p.y)
    if tile~="floor" and tile~="grass" then return g:notice("Move to open ground first.") end
  end
  g:closeMenu()
  g:event(travel,back)
end

local function link(s)
  local field=s.g.field
  if not field.entralink or field.entralink.owner~=s.g.player then
    field.entralink={owner=s.g.player,world=0,mission=0}
  end
  return field.entralink
end

local function contact(g)
  local peer=g.field.linkPeer
  if peer and peer.owner==g.player then return peer end
end

function Link.meet(g,other)
  local city=other.services and other.services.city
  if not g.field then return end
  g.field.linkPeer=nil
  g.field.entralink=nil
  if not city then return end
  local peer={owner=g.player,name=other.name,visitors={}}
  for _,person in ipairs(city.visitors) do peer.visitors[#peer.visitors+1]=person.id end
  g.field.linkPeer=peer
  g.field.entralink={owner=g.player,world=1,mission=0}
end

local function candidates(g)
  local city=g.player.services and g.player.services.city
  local peer=contact(g)
  local used,list={},{}
  if city and peer then
    for _,resident in ipairs(city.residents) do used[resident.id]=true end
    for _,id in ipairs(peer.visitors) do
      if not used[id] then list[#list+1]=id end
    end
  end
  return list
end

-- Both sets of invitation lines are in bank 322. Each resident has eight
-- lines for each destination. The two maps share the same dialogue.
local function invite(g,id)
  local city=g.player.services.city
  local base=8*id+(city.forest and 240 or 0)
  local function line(n)
    return (g.text:get(322,base+n,true):gsub("{be01:0}","\f"):gsub("{be00:0}",""))
  end
  if #city.residents>=10 then return g:say("There is no room for another resident.") end
  if not g:ask(line(4)) then return g:say(line(5)) end
  for i,person in ipairs(city.visitors) do
    if person.id==id then table.remove(city.visitors,i) break end
  end
  local row=City.person(g.cart,id)
  city.residents[#city.residents+1]={id=id,flags=7,from=g.field.linkPeer.name,
    stay=city.forest and row.forestStay or row.stay}
  if city.forest then City.grow(g.cart,city) end
  g:say(line(8))
end

function Link.append(field,p,zone,list)
  if zone~=294 and zone~=295 or not field.linkPeer then return end
  local spots=field.cart:member("a/1/5/4",zone==294 and 34 or 35)
  for i,id in ipairs(candidates({field=field,player=p})) do
    local x,y=spots:byte(2*i-1,2*i)
    local model=City.person(field.cart,id).model
    list[#list+1]={id=0x80+id,kind="actor",model=model,texture=field.models[model],
      script=4,flag=0,lift=0,dir="down",x=x,y=y}
  end
end

local function tree(s)
  local g=s.g
  local peer=contact(g)
  local list=candidates(g)
  if not peer then
    g:say("Choose another adventure under C-Gear, Local cards or Passersby, to meet its visitors. Wireless missions are offline.")
    return
  end
  if #list==0 then return g:say("There are no new visitors to invite.") end
  local rows={}
  for i,id in ipairs(list) do
    local line=g.text:get(322,id*8+1,true)
    rows[i]=line:match("^([^:]+):") or ("Visitor "..i)
  end
  local choice=require("src.core.game5.menu.Services").choose(g,peer.name,rows)
  if choice then invite(g,list[choice]) end
end

function Link.install(C)
  C[0x1c8]=function(s)
    local id=s.object and s.object.id
    for _,candidate in ipairs(candidates(s.g)) do
      if id==0x80+candidate then return invite(s.g,candidate) end
    end
    s.g:say("This visitor has already left.")
  end
  -- The Entralink setup resets the field connection, then binds the
  -- current world. A card exchange never starts a wireless mission.
  C[0x171]=function(s) s.g.field.entralink=nil end
  C[0x16f]=function(s)
    local state=link(s)
    state.world=contact(s.g) and 1 or 0
  end
  C[0x170]=function(s) s:write(s:word(),link(s).world) end
  C[0x175]=function(s) s:write(s:word(),link(s).mission) end
  C[0x173]=function(s) s:write(s:word(),contact(s.g) and 1 or 0) end
  C[0x172]=tree
  C[0x174]=function(s) s:write(s:word(),link(s).power and 1 or 0) end
  C[0x176]=function(s) s:write(s:word(),link(s).completed and 1 or 0) end
  C[0x177]=function(s)
    local state=link(s)
    state.completed,state.mission=nil,0
  end
end

return Link
