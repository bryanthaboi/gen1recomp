-- Overlay 203 scenes 1, 2, 4 and 16. Playback shares the trip's 30 Hz clock
-- while on deck. Departure has its own camera and leaves that clock stopped.
local Binary=require("src.import.gen5.Binary")
local Graphics=require("src.import.gen5.Graphics")
local Animation=require("src.import.gen5.Animation")
local Cells=require("src.import.gen5.Cells")
local Art=require("src.core.game4.UiArt")
local Nitro=require("src.core.game4.Nitro")
local Model=require("src.core.game4.title.Model")
local Joints=require("src.core.game4.title.Joints")
local Materials=require("src.core.game4.title.Materials")
local Scenes=require("src.core.game5.Scenes")
local Scene3D=require("src.core.game5.field.Scene3D")
local Cruise={missing="Missing or damaged cruise data. Please re-import Black."}
local path="a/0/8/5"
local floor=math.floor

-- Overlay 203 +1f90 and +1fe0 load the map and its blinking marker.
local function chart(cart)
  local function file(id) return cart:member(path,id) end
  local sections,r=Binary.sections(file(18),"RCSN")
  local at=sections.NRCS.dataOffset
  assert(r.u16(at)==256 and r.u16(at+2)==256)
  local land,marker=assert(Graphics.ncgr(file(9))),assert(Graphics.ncgr(file(10)))
  assert(land.bpp==8 and land.tile_count==768 and marker.bpp==4 and marker.tile_count==4)
  for i=0,767 do assert(r.u16(at+12+i*2)%1024<land.tile_count) end
  assert(#Graphics.nclr(file(3)).colors==256 and #Graphics.nclr(file(4)).colors==256)
  local cells=assert(Cells.parse(file(13))).cells
  local dot=cells[2].oams[1]
  assert(#cells==2 and #cells[1].oams==0 and dot.width==16 and dot.height==16 and dot.tile_index==0)
  local blink=assert(Animation.nanr(file(20)))
  assert(Animation.duration(blink,0)==60 and Animation.frame(blink,0,0).cell_id==1
    and Animation.frame(blink,0,45).cell_id==0)
  return {cart=cart,blink=blink,x=dot.x,y=dot.y}
end

local function visibility(bytes,frames,count)
  local r=Binary.reader(bytes)
  local base=r.u32(16)
  assert(r.sub(0,4)=="BVA0" and r.u32(8)==r.size and r.sub(base,4)=="VIS0")
  local dict=base+8
  local at=base+r.u32(dict+r.u16(dict+6)+4)
  assert(r.u16(at+4)==frames and r.u16(at+6)==count)
  return r.sub(at+12,math.ceil(frames*count/8))
end

-- Parameters +347c/+3578 and object trees +2d3c/+2a3c. The first
-- object on deck selects a ship with the appropriate player model.
local function load(cart,id,gender)
  local function file(n) return cart:member("a/1/6/0",n) end
  local deck=id==1
  local frames=deck and 5401 or 301
  local camera=Binary.reader(file(deck and 35 or 10))
  assert(camera.size==8+24*frames and camera.u32(0)==frames and camera.u32(4)==0x10100)
  for i=8,camera.size-4,4 do assert(floor(camera.u32(i)/8388608)%256~=255) end
  local function object(n,tracks)
    local bytes=file(n)
    -- Model 19 includes an untextured, zero-alpha shape.
    local model=Model.new(bytes,n==19 and Nitro.textures(bytes) or nil)
    assert(#model:skin()>0)
    local length=n==19 and 2961 or frames
    local obj={model=model,meshes={},frames=length}
    for key,index in pairs(tracks) do
      local data=file(index)
      if key=="visibility" then obj.visibility=visibility(data,length,model.count)
      else
        local decode=({joints=Joints.new,color=Materials.colorAnimation,
          uv=Materials.textureAnimation,pattern=Materials.texturePattern})[key]
        obj[key]=decode(data)
        assert(obj[key].frames==length)
      end
    end
    assert(not obj.joints or obj.joints.count==model.count)
    return obj
  end
  local scene={frames=frames,camera=camera,focal=96/math.tan(227*math.pi/2048)}
  if deck then
    local ship=gender=="girl" and 16 or 13
    scene.chart=chart(cart)
    scene.fade={5340,60}
    scene.objects={object(ship,{joints=ship-1,uv=ship+1}),object(19,{color=18,visibility=20}),
      object(22,{color=21,visibility=23}),object(25,{color=24,pattern=26}),object(27,{}),
      object(28,{visibility=29}),object(31,{joints=30,uv=32,pattern=33,visibility=34})}
  else
    scene.fade={270,30}
    scene.objects={object(0,{uv=1}),object(3,{joints=2,uv=4}),object(6,{joints=5,uv=7})}
  end
  return scene
end

-- Castelia departures. Overlay 203 +3230/+2a74 describes the Unity Tower
-- ship, +332c/+294c the Liberty Garden boat. Each pier has two lamp tracks.
local function harbor(cart,period,id)
  local function file(n) return cart:member("a/1/6/0",n) end
  local unity=id==4
  local length=unity and 151 or 241
  local camera=Binary.reader(file(unity and 104 or 248))
  assert(camera.size==8+24*length and camera.u32(0)==length and camera.u32(4)==0x10100)
  for i=8,camera.size-4,4 do assert(floor(camera.u32(i)/8388608)%256~=255) end
  local function object(n,uv,frames,joints)
    local bytes=file(n)
    local obj={model=Model.new(bytes,Nitro.textures(bytes)),meshes={},frames=frames,
      uv=uv and Materials.textureAnimation(file(uv)),joints=joints and Joints.new(file(joints))}
    assert(#obj.model:skin()>0 and (not uv or obj.uv.frames==frames))
    assert(not obj.joints or obj.joints.count==obj.model.count and obj.joints.frames==frames)
    return obj
  end
  if unity then
    return {frames=length,camera=camera,focal=96/math.tan(210*math.pi/2048),fade={130,20},
      objects={object(97,98,271),object(100,101,length,99),object(102,nil,length),
        object(106,period<2 and 107 or 108,length)}}
  end
  return {frames=241,camera=camera,focal=96/math.tan(193*math.pi/2048),fade={210,30},
    objects={object(242,243,211),object(245,246,241,244),object(249,period<2 and 250 or 251,271)}}
end

function Cruise.available(cart)
  local ok=pcall(function()
    load(cart,2)
    load(cart,1,"boy")
    load(cart,1,"girl")
  end)
  if not ok then return nil,Cruise.missing end
  return true
end

local function elapsed(g,scene)
  return math.min(scene.frames-1,scene.offset+math.max(0,g.time-scene.started)*30)
end

-- +248 accepts A/B, directions or X/Y on deck after the opening wipe.
local buttons={a=true,b=true,up=true,down=true,left=true,right=true,x=true,y=true}
function Cruise.press(g,key)
  local scene=g.cruise
  if scene and scene.chart and buttons[key] and g.time-scene.started>=1 and not scene.exit then
    scene.exit=floor(elapsed(g,scene)+1e-6)
    g.duration=0
  end
end

function Cruise.release(g)
  local scene=g.cruise
  if not scene then return end
  g.cruise,g.mode,g.since,g.duration=nil,scene.mode,scene.since,scene.duration
  g.blackHold,g.reveal=scene.hold,scene.reveal
  if scene.chart then
    if scene.chart.land then scene.chart.land:release() end
    if scene.chart.dot then scene.chart.dot:release() end
    g.audio:stopEffect(1758)
  end
  if not scene.finished then
    for id in pairs(scene.played) do g.audio:stopEffect(id) end
  end
  Scene3D.release(scene)
end

-- +3c14 departure and +3a34 deck cues. The deck ambience starts on
-- each visit. Earlier horns belong to the elapsed portion of the trip.
local departure={{1,2007,117},{125,2025,117,-200},{201,1757},{269,1376,0}}
local horns={{1350,1757},{2700,1757},{4050,1757}}

-- +3714 and +37dc list the engine start, ship horn and engine stop.
local unity={{0,2007},{75,2008,100},{130,2007,stop=true}}
local ferry={{1,2007,100},{160,2008,100,-300},{179,2007,stop=true}}

function Cruise.play(g,id,ticks)
  if (id~=1 and id~=2 and id~=4 and id~=16) or g.cruise or type(ticks)~="number" or ticks%1~=0
      or ticks<0 or ticks>5400 then return nil,"Invalid cruise scene" end
  local ok,scene
  if id==4 or id==16 then ok,scene=pcall(harbor,g.cart,require("src.core.game5.Clock").period(g),id)
  else ok,scene=pcall(load,g.cart,id,g.player.gender) end
  if not ok then return nil,Cruise.missing end
  local deck=id==1
  scene.mode,scene.since,scene.duration=g.mode,g.since,g.duration
  scene.hold,scene.reveal=g.blackHold,g.reveal
  scene.started,scene.offset,scene.played=g.time,deck and ticks or 0,{}
  g.cruise,g.blackHold=scene,nil
  Scenes.reveal(g,id==4 and 40 or 60)
  local function waitFor(sample)
    local left=scene.started+(sample-scene.offset)/30-g.time
    if left>1e-8 then Scenes.timed(g,"cruise",left) end
    return not scene.error and not scene.exit and g.cruise==scene
  end
  if deck then g.audio:effect(1758) end
  for _,cue in ipairs(deck and horns or id==4 and unity or id==16 and ferry or departure) do
    if not deck or cue[1]>scene.offset then
      if not waitFor(cue[1]) then break end
      if cue.stop then g.audio:stopEffect(cue[2])
      else
        scene.played[cue[2]]=true
        g.audio:effect(cue[2],2^((cue[4] or 0)/768),(cue[3] or 127)/127)
      end
    end
  end
  if not scene.error and not scene.exit and g.cruise==scene then waitFor(deck and 5400 or scene.frames) end
  if g.cruise~=scene then return nil,"Cruise interrupted" end
  scene.finished=not scene.error
  Cruise.release(g)
  if scene.error then return nil,scene.error end
  if not deck then return ticks,0 end
  local current=scene.exit or 5400
  return current,current==5400 and 2 or 0
end

-- +6190 has 54 positions, indexed once per 100 camera samples.
local function marker(i)
  if i<=24 then return 120,136-4*i end
  if i==25 then return 124,36 end
  if i==26 then return 132,36 end
  if i<=43 then return 136,40+4*(i-27) end
  return 136,104+6*(i-43)
end

local function drawChart(map,tick)
  map.land=map.land or Art.screen(map.cart,path,9,18,3,{opaque=true})
  map.dot=map.dot or Art.tiles(map.cart,path,10,4,2,2)
  love.graphics.draw(map.land)
  local i=floor(tick/100)
  if i<54 and Animation.frame(map.blink,0,floor(tick*2)).cell_id==1 then
    local x,y=marker(i)
    love.graphics.draw(map.dot,x+map.x,y+map.y)
  end
end

function Cruise.draw(g,index)
  local scene=g.cruise
  if not scene or scene.error then return end
  local tick=elapsed(g,scene)
  local ok
  if index==2 and scene.chart then
    ok=pcall(drawChart,scene.chart,tick)
  else
    ok=Scene3D.draw(scene,index,tick)
  end
  if not ok then scene.error,g.duration=Cruise.missing,0 end
end

return Cruise
