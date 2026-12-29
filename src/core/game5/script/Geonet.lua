-- The Pokémon Center globe uses the location lists from the cartridge.
-- The local profile keeps a single confirmed location. No data is sent.
local Geonet={}
local countries=231
local regions={
  [9]=212,[12]=213,[28]=214,[36]=215,[43]=216,[79]=217,[195]=218,[72]=219,[73]=220,
  [218]=221,[95]=222,[102]=223,[105]=224,[155]=225,[166]=226,[174]=227,[200]=228,[220]=230,
}

local function listed(text,bank,id)
  return type(id)=="number" and id%1==0 and id>0 and id<text:bank(bank).u16(2)
end

function Geonet.valid(text,home)
  if type(home)~="table" or not listed(text,countries,home.country) then return false end
  local bank=regions[home.country]
  if bank then return listed(text,bank,home.region) end
  return home.region==0
end

function Geonet.names(text,home)
  if not Geonet.valid(text,home) then return end
  local bank=regions[home.country]
  return text:get(countries,home.country),bank and text:get(bank,home.region) or ""
end

local function line(g,id)
  return (g.text:get(207,id):gsub("{be01:0}","\f"):gsub("{be00:0}",""):gsub("\n"," "):gsub("\f$",""))
end

local function places(g,bank,prompt)
  local rows={}
  for i=1,g.text:bank(bank).u16(2)-1 do rows[i]=g.text:get(bank,i) end
  g:say(line(g,prompt))
  return require("src.core.game5.menu.Services").choose(g,"Geonet",rows)
end

local function location(g,home)
  local name,area=Geonet.names(g.text,home)
  return name..(area~="" and "\n"..area or "")
end

local function view(g)
  local p=g.player
  if not p.geonet then
    local country=places(g,countries,3)
    if country and regions[country] then places(g,regions[country],4) end
    return
  end
  local country,region=Geonet.names(g.text,p.geonet)
  g:say((line(g,14):gsub("{0124:0}",country):gsub("{0125:1}",region)))
  local tower=p.services and p.services.tower
  if not tower or #tower.floors==0 then return end
  local rows,guests={},{}
  for _,floor in ipairs(tower.floors) do
    for _,guest in ipairs(floor) do
      rows[#rows+1]=guest.name
      guests[#guests+1]=guest
    end
  end
  local index=require("src.core.game5.menu.Services").choose(g,"Geonet",rows)
  if index then g:say(location(g,guests[index])) end
end

function Geonet.open(g)
  local p=g.player
  g:say(line(g,0))
  if p.geonet then return view(g) end
  g:say(line(g,1))
  local pick=require("src.core.game5.menu.Services").choose(g,"Geonet",{line(g,10),line(g,11),line(g,12)})
  if pick==1 then return view(g) end
  if pick~=2 then return end
  -- The cartridge's registration prompt mentions sharing with other
  -- systems. This port stores the selection on the trainer's save only.
  if not g:ask("Register a location on this save? It stays on this device.") then return end
  local country=places(g,countries,3)
  if not country then return end
  local region=0
  if regions[country] then
    region=places(g,regions[country],4)
    if not region then return end
  end
  local home={country=country,region=region}
  g:say(location(g,home))
  local warning,prompt=line(g,5):match("^(.-)\f%s*(.*)$")
  g:say(warning)
  if g:ask(prompt) then
    p.geonet=home
    view(g)
  end
end

return Geonet
