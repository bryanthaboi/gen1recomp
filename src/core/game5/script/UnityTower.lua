-- Members 74, 296 and 298. Match a recorded Union Room trade to a
-- local Geonet card. No location data is sent to the trade partner.
local Geonet=require("src.core.game5.script.Geonet")
local Species = require("src.core.game5.Species")
local Tower={}

local function number(n,lo,hi)
  return type(n)=="number" and n%1==0 and n>=lo and n<=hi
end

function Tower.valid(text,t)
  if type(t)~="table" or type(t.floors)~="table" then return false end
  local n=0
  for i,floor in pairs(t.floors) do
    if not number(i,1,130) or type(floor)~="table" or #floor==0 or #floor>5 then return false end
    n=n+1
    local count=0
    for j,guest in pairs(floor) do
      if not number(j,1,5) or type(guest)~="table" or not Geonet.valid(text,guest)
        or type(guest.name)~="string" or #guest.name>64 or not number(guest.id,0,4294967295)
        or not number(guest.hobby,0,8) or not number(guest.style,0,4)
        or not Species.stored(guest.sent) or not Species.stored(guest.received)
        or not number(guest.places,0,130) or type(guest.girl)~="boolean"
        or guest.met~=nil and guest.met~=true then return false end
      count=count+1
    end
    if count~=#floor then return false end
    for j=2,count do if floor[j].country~=floor[1].country then return false end end
  end
  return n==#t.floors and (t.selected==nil or number(t.selected,1,n))
end

function Tower.meet(p,peer)
  if not p.geonet or not peer.geonet or p.geonet.country==peer.geonet.country then return end
  local services=require("src.core.game5.Services").care(p)
  local trade
  for i,name in ipairs(services.partners or {}) do
    if name==peer.name and services.exchanges then trade=services.exchanges[i] break end
  end
  if not trade then return end
  services.tower=services.tower or {floors={}}
  local floors=services.tower.floors
  local floor
  for _,list in ipairs(floors) do
    if list[1].country==peer.geonet.country then floor=list break end
  end
  if not floor then
    if #floors>=130 then return end
    floor={}
    floors[#floors+1]=floor
  end
  local other=peer.services or {}
  local guest={sent=trade.sent,received=trade.received,name=peer.name,id=peer.trainerId,girl=peer.gender=="girl",
    region=peer.geonet.region,country=peer.geonet.country,style=other.personality or 0,
    places=other.tower and #other.tower.floors or 0,hobby=other.survey and other.survey.hobby or 0}
  for i,old in ipairs(floor) do
    if old.id==guest.id and old.name==guest.name then
      guest.met=old.met
      floor[i]=guest
      return
    end
  end
  if #floor==5 then table.remove(floor,1) end
  floor[#floor+1]=guest
end

local function book(s)
  local services=s.g.player.services
  return services and services.tower or {floors={}}
end

local function guests(s)
  local t=book(s)
  return t.floors[t.selected] or {}
end

local function visitor(s)
  return assert(guests(s)[s:value()+1],"missing Unity Tower guest")
end

local function total(s)
  local n=0
  for _,floor in ipairs(book(s).floors) do n=n+#floor end
  return n
end

function Tower.install(C)
  C[0x1d8]=function(s)
    local mode=s:value()
    assert(mode<=1,"unknown tower count")
    s:write(s:word(),mode==0 and total(s) or #book(s).floors)
  end
  C[0x1e1]=function(s) s:write(s:word(),total(s)) end
  C[0x1e3]=function(s)
    local survey=s.g.player.services.survey
    s:write(s:word(),survey and survey.hobby or 0)
  end
  C[0x5e]=function(s) s.slots[s:byte()]=s.g.text:get(231,s:value()) end
  C[0x5f]=function(s) s.slots[s:byte()]=s.g.text:get(43,s:value()) end
  C[0x1e0]=function(s)
    local current,country,floor,dest=s:value(),s:word(),s:word(),s:word()
    -- Upstairs the preceding menu already offers a separate trip to
    -- the lobby. Only country floors can be passed to 0x1dc.
    local t,rows=book(s),{}
    local offset=current==1 and 0 or 1
    if offset==0 then rows[1]="1F  Lobby" end
    for i,list in ipairs(t.floors) do
      rows[#rows+1]=(i+1).."F  "..Geonet.names(s.g.text,list[1])
    end
    local index=require("src.core.game5.menu.Services").choose(s.g,"Unity Tower",rows,current-offset)
    local choice=index and index+offset
    if choice and choice~=current then
      s:write(country,t.floors[choice-1][1].country)
      s:write(floor,choice)
    end
    s:write(dest,choice and choice~=current and 1 or 0)
  end
  C[0x1dc]=function(s)
    local floor,country=s:value(),s:value()
    local t=book(s)
    assert(t.floors[floor-1] and t.floors[floor-1][1].country==country,"invalid tower floor")
    t.selected=floor-1
  end
  C[0x1dd]=function(s)
    local guest=guests(s)[s:value()+1]
    s:write(s:word(),guest and (guest.girl and 9 or 6) or 0)
  end
  C[0x1de]=function(s)
    local mode=s:value()
    local list=guests(s)
    local info={[0]=#list,list[1] and list[1].country or 0,(book(s).selected or 0)+1}
    s:write(s:word(),assert(info[mode],"unknown tower floor query"))
  end
  C[0x1da]=function(s)
    local guest=visitor(s)
    s:write(s:word(),guest.met and 1 or 0)
  end
  C[0x1d9]=function(s) visitor(s).met=true end
  C[0x1df]=function(s)
    local guest,first,dest=visitor(s),s:word(),s:word()
    local country,region=Geonet.names(s.g.text,guest)
    s.slots[0],s.slots[1],s.slots[3]=country,region,s.g.player.name
    s.slots[7],s.slots[8]=guest.name,tostring(guest.places)
    s.slots[5],s.slots[9]=s.g.battle:name(guest.sent),s.g.battle:name(guest.received)
    s.slots[10]=s.g.text:get(43,guest.hobby)
    local base=guest.region==0 and 68 or 4
    s:write(dest,base+guest.style*12+(guest.girl and 6 or 0)+(first==1 and 0 or 1+guest.id%5))
  end
end
return Tower
