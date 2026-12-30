-- Diving in Undella Bay and the four floors of the Abyssal Ruins.
local Nitro=require("src.core.game4.Nitro")
local Scenes=require("src.core.game5.Scenes")
local Dive={archive="a/1/9/0"}
local dirs={[0]="up","down","left","right"}

-- Overlay 21 +0x5354e, matched by +0x45500.
local spots={{240,800,275,241},{240,785,289,242},{240,815,289,243},{240,800,307,244}}
-- ARM9 0x0209dfb8
local function ruins(id) return id>=245 and id<=248 end
local function water(id) return id>=241 and id<=248 end

function Dive.spot(id,x,y)
  for _,row in ipairs(spots) do
    if id==row[1] and x>=row[2] and x<row[2]+3 and y>=row[3] and y<row[3]+3 then return row[4] end
  end
end

-- Overlay 21 +0x4a378: the camera moves for eight frames before the
-- splash on the way down, and the splash comes first on the way up.
local function travel(g,target,down)
  if down then Scenes.timed(g,"gate",8/30) end
  g.audio:effect(0x63c)
  Scenes.cover(g,"field",24)
  g:place(target)
  Scenes.reveal(g,8)
end

function Dive.descend(g)
  local p,field=g.player,g.field
  local id=Dive.spot(field:zone(p.map).id,p.x,p.y)
  assert(id,"no way down here")
  local map=field:mapName(id)
  local zone=field:zone(map)
  p.services.dive={x=p.x,y=p.y}
  p.services.surf=nil
  -- Header +0x24 is the arrival rail. The camera rail starts there.
  travel(g,{map=map,rail=zone.x,x=zone.startHeight,y=zone.y,dir="left"},true)
end

function Dive.surface(g)
  local p=g.player
  local at=assert(p.services.dive,"unknown dive location")
  local map=g.field:mapName(240)
  p.services.dive,p.services.surf=nil,map
  travel(g,{map=map,x=at.x,y=at.y,dir="down"})
end

-- Overlay 21 +0x4a30c. The count starts at zero on the first floor.
local steps={[0]=10461,[100]=10462,[300]=10463,[450]=10464,[500]=10465}
function Dive.step(g)
  local p=g.player
  local zone=g.field.zone and g.field:zone(p.map)
  local s=p.services
  if not s or not zone then return end
  if not ruins(zone.id) then s.ruins=nil return end
  local count=s.ruins or 0
  s.ruins=math.min(501,count+1)
  return count>500 and 10465 or steps[count]
end

function Dive.valid(s)
  local function integer(x,lo,hi) return type(x)=="number" and x%1==0 and x>=lo and x<=hi end
  if s.ruins~=nil and not integer(s.ruins,0,501) then return false end
  if s.dive==nil then return true end
  return type(s.dive)=="table" and integer(s.dive.x,0,1023) and integer(s.dive.y,0,1023)
    and Dive.spot(240,s.dive.x,s.dive.y)~=nil
end

function Dive.uses(field,p)
  local zone=p.stage>=5 and field:zone(p.map)
  return zone and water(zone.id)
end

-- Overlay 57 +0x000 loops the bubbles, the light on the ground and two
-- layers of water around the player.
function Dive.draw(scene,_,time,meshes,animate,draw)
  local field=scene.field
  if not field.waterParts then
    local archive=field.cart:archive(Dive.archive)
    local Materials=require("src.core.game4.title.Materials")
    field.waterParts={}
    for i=1,5,2 do
      local bytes=archive.member(i)
      field.waterParts[#field.waterParts+1]=meshes(bytes,Nitro.textures(bytes),nil,
        Materials.textureAnimation(archive.member(i+1)))
    end
    field.waterFade=Materials.colorAnimation(archive.member(0))
  end
  local frame=math.floor(30*time)
  for i,parts in ipairs(field.waterParts) do
    animate(parts,frame)
    if i==1 then
      for _,part in ipairs(parts) do
        part.alpha=field.waterFade:sample(frame%field.waterFade.frames,part.material).alpha
        part.blended=true
      end
    end
    draw(parts)
  end
end

function Dive.install(C)
  local home=C[0xdc]
  C[0xdc]=function(s)
    if s.zone.id<241 or s.zone.id>244 then return home(s) end
    local zone,dir,x,height,y=s:value(),s:value(),s:value(),s:value(),s:value()
    assert(zone==240 and dirs[dir] and height==5 and Dive.spot(zone,x,y)==s.zone.id,"unknown dive location")
    s.g.player.services.dive={x=x,y=y}
  end
  C[0xc8]=function(s)
    local mode=s:value()
    if mode==0 then Dive.descend(s.g) else Dive.surface(s.g) end
  end
  C[0x135]=function(s) assert(water(s.zone.id),"no water effect here") end
  C[0xe9]=function(s) s:write(s:word(),s.g.player.services.ruins or 0) end
  -- The current carries the player between floors.
  C[0x76]=function(s)
    local down,ticks,height,up=s:value(),s:value(),s:value(),s:value()
    assert(down==0 and ticks>0,"unsupported current")
    local g=s.g
    g.field.current={start=g.time,duration=ticks/30,height=up==0 and -height or height}
  end
  local transfer=C[0xc4]
  C[0xc4]=function(s)
    if not ruins(s.zone.id) then return transfer(s) end
    local id,x=s:value(),s:value()
    s:value()
    local y,dir=s:value(),s:value()
    assert(ruins(id) and dirs[dir],"unknown floor")
    local g=s.g
    local map=g.field:mapName(id)
    s.target=assert(g.field:zone(map),"missing floor")
    g.field.current=nil
    g.blackHold=true
    g:place({map=map,x=x,y=y,dir=dirs[dir]})
  end
end

function Dive.lift(field,time)
  local current=field.current
  if not current then return 0 end
  return current.height*math.min(1,(time-current.start)/current.duration)
end

return Dive
