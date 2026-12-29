-- intro_movie_scene_3.c. The flyovers are fully rigged BMD models:
-- the scene moves past a fixed camera, independently of field maps.
local Animation=require("src.import.gen5.Animation")
local Art=require("src.core.game4.UiArt")
local Joints=require("src.core.game4.title.Joints")
local Materials=require("src.core.game4.title.Materials")
local Model=require("src.core.game4.title.Model")
local Nitro=require("src.core.game4.Nitro")
local Shading=require("src.core.game4.field.Shading")
local Town={}
local g=love and love.graphics
local path="a/2/6/2"
local format={
  {"VertexPosition","float",3},{"VertexTexCoord","float",2},
  {"VertexColor","byte",4},{"SurfaceNormal","float",3},
}
local function lighting(x,sky,ground,diffuse,ambient,specular,emission)
  local off={dir={0,0,0},color={0,0,0}}
  return {
    lights={{dir={-x/512,-443.5/512,-37/512},color=sky},off,
      {dir={0,0,-1},color=ground},off},
    diffuse=diffuse,ambient=ambient,specular=specular,emission=emission,exact=true,
  }
end
local light={
  [103]=lighting(240.25,{22,22,20},{0,4,9},{15,15,15},{9,11,11},{16,16,16},{14,14,14}),
  [100]=lighting(239.25,{11,11,16},{18,10,0},{14,14,16},{10,10,10},{14,14,16},{8,8,11}),
  [97]=lighting(239.25,{19,16,12},{16,6,0},{15,15,15},{11,12,12},{17,17,17},{8,8,7}),
}
local function wrap(bits)
  if bits%2==0 then return "clamp" end
  return bits%8>=4 and "mirroredrepeat" or "repeat"
end

local function load(cart,id)
  local model=Model.new(cart:member(path,id))
  local joints=Joints.new(cart:member(path,id+1))
  local uv=Materials.textureAnimation(cart:member(path,id+2))
  assert(model.count==joints.count,"Mismatched intro scene joints")
  local set=model.set
  local parts=model:skin()
  for _,p in ipairs(parts) do
    local tex=set.textures[p.texture]
    local key=p.texture.."/"..p.palette.."/"..p.wrap
    if not set.images[key] then
      local bytes=Nitro.pixels(set,tex,set.palettes[p.palette])
      local data=love.image.newImageData(tex.width,tex.height,"rgba8",bytes)
      local image=g.newImage(data)
      data:release()
      image:setFilter("nearest","nearest")
      image:setWrap(wrap(p.wrap),wrap(math.floor(p.wrap/2)))
      set.images[key]=image
    end
    p.lights=5 -- NNS_G3dMdlUseGlbLightEnableFlag
    p.blended=tex.format==1 or tex.format==6
    p.mesh=g.newMesh(format,#p.vertices,"triangles","stream")
    p.mesh:setTexture(set.images[key])
    for _,v in ipairs(p.vertices) do
      if not v[10] then v[10],v[11],v[12]=0,0,0 end
    end
  end
  return {id=id,model=model,joints=joints,uv=uv,parts=parts}
end

local angle=(65536-0xD602)*math.pi/32768
local sin,cos=math.sin(angle),math.cos(angle)
local distance=410.922119140625
local zoom=96/(distance*math.tan(0x981*math.pi/32768))
local function animate(map,frame)
  if map.frame==frame then return end
  map.frame=frame
  local model,joints=map.model,map.joints
  for i=0,model.count-1 do
    local node=model.nodes[i]
    local m=model:pose(i,joints:sample(math.min(joints.frames-1,frame),i,node.bind))
    if node.billboard then
      -- SBC_BB keeps each pedestrian facing the lens as the map turns.
      m[1],m[2],m[3]=1,0,0
      m[5],m[6],m[7]=0,cos,sin
      m[9],m[10],m[11]=0,-sin,cos
    end
  end
  model:skin()
  local translucent={}
  for _,p in ipairs(map.parts) do
    local uv=map.uv:sample(math.min(map.uv.frames-1,frame),p.material)
    if uv.scaleU then p.fieldUV={uv.scaleU,uv.scaleV,uv.offsetU,uv.offsetV} end
    p.mesh:setVertices(p.vertices)
    if p.blended or p.alpha<1 then
      p.bottom=-math.huge
      for _,v in ipairs(p.vertices) do p.bottom=math.max(p.bottom,v[3]*sin-v[2]*cos) end
      translucent[#translucent+1]=p
    end
  end
  table.sort(translucent,function(a,b) return a.bottom<b.bottom end)
  map.translucent=translucent
end

local function fly(movie,scene,id,frame)
  local map=movie.town
  if not map or map.id~=id then
    map=load(movie.cart,id)
    movie.town=map
  end
  animate(map,frame)
  -- Share the native field projection, lighting, alpha and edge passes.
  local shader=scene.shader
  g.push("all")
  if scene.targets then
    g.setCanvas(scene.targets)
    g.clear(0,0,0,0,0,1)
  end
  g.translate(128,96)
  g.scale(zoom)
  g.setShader(shader)
  shader:send("camera",{sin,cos,1/distance})
  shader:send("turn",{0,1})
  shader:send("nearClip",1)
  shader:send("offset",{0,0,-96})
  shader:send("billboard",false)
  local bind=Shading.bind(shader,light[id],1,scene.edges)
  local function draw(p,blend)
    g.setDepthMode("lequal",not blend)
    bind(p,blend,p.blended and p.alpha==1)
    g.setMeshCullMode(p.faces==2 and "back" or "none")
    g.setColor(1,1,1,p.alpha)
    g.draw(p.mesh)
  end
  for _,p in ipairs(map.parts) do
    if p.alpha==1 and not p.blended then draw(p,false) end
  end
  for _,p in ipairs(map.translucent) do
    if p.alpha==1 then draw(p,false) end
    draw(p,true)
  end
  g.pop()
  if scene.edges then
    g.push("all")
    g.origin()
    Shading.finish(g,scene.edges,scene.targets[1],0,nil,nil,true)
    g.pop()
  end
end

-- Window and background tasks run at VBlank, twice per scene step.
local function pan(t,d,delta)
  return (math.modf(math.max(0,math.min(d,2*t))*delta/d))
end

local function sprite(movie,sequence,x,y,age)
  if age<0 then return end
  if not movie.townAnim then
    movie.townAnim=assert(Animation.nanr(Art.member(movie.cart,path,71)))
  end
  local pose=Animation.frame(movie.townAnim,sequence,age*2)
  x,y=x+pose.translate_x,y+pose.translate_y
  if x < -64 or x>=320 or y < -64 or y>=256 then return end
  -- The Unown bank has SRT records, but the original non-affine OAM
  -- objects retain the same orientation throughout each slide.
  movie:sprite(70,72,69,pose.cell_id,x,y)
end

local function window(x,y,w,h)
  g.setScissor(x*2,y*2,math.max(w*2,0),math.max(h*2,0))
end
local function panels(movie,t)
  local tick=math.floor(t)
  local function bg(id,x,y)
    g.draw(movie:image(id>=50 and 41 or 40,id,39,false,256,256),x or 0,y or 0)
  end
  g.push("all")
  if tick<367 then
    local h=pan(t-328,5,64)
    window(0,h,256,192-2*h)
    bg(46)
    if tick<323 then
      -- A scheduled tilemap transfer appears on the following frame.
      bg(tick<278 and 42 or tick<295 and 43 or tick<314 and 44 or 45)
      if tick<314 then movie:sprite(66,68,65,0,128,96) end
    end
  else
    -- src/intro_movie_scene_3.c:304
    local cut=pan(t-418,3,70)
    local right=tick<418 and 256 or 255-cut
    local function layer(id,x)
      x=x%256
      bg(id,x)
      if x>0 then bg(id,x-256) end
    end
    if tick>=614 then
      local x,y=pan(t-619,253,70),pan(t-619,253,64)
      window(70-x,64-y,115+2*x,64+2*y)
      bg(52,0,pan(t-619,254,8))
      bg(51,0,pan(t-619,254,32))
      bg(50,0,pan(t-619,254,48))
    end
    if tick>=371 and tick<569 then
      local left=tick<375 and 254-pan(t-371,7,254) or cut+pan(t-564,10,115)
      window(left,0,(tick<375 and 255 or right)-left,64)
      layer(48,pan(t-564,10,116)-pan(t-371,7,256))
    end
    if tick>=375 and tick<584 then
      local left=cut+pan(t-579,10,115)
      window(left,128,t==375 and 1 or right-left,64)
      bg(49,pan(t-579,10,116))
    end
    if tick<619 then
      window(cut,64,(tick<371 and 1+pan(t-367,7,254) or right-pan(t-614,10,115))-cut,64)
      layer(47,pan(t-367,7,256)-pan(t-614,10,116))
    end
    g.setScissor()
    sprite(movie,0,32,96,tick-476)
    sprite(movie,1,128,32,tick-565)
    sprite(movie,2,128,160,tick-571)
    sprite(movie,3,128,96,tick-586)
  end
  g.pop()
end

-- model, first step, wipe to black
local towns={{103,0,41},{100,49,96},{97,104,203}}
local clock={{0,0},{424,213}}
local function step(field)
  local at=clock[1]
  for _,mark in ipairs(clock) do if field>=mark[1] then at=mark end end
  return at[2]+(field-at[1])/2
end

function Town.draw(movie,game,field)
  local t=step(field)
  local tick=math.floor(t)
  movie.single=tick<213 and 1 or 2
  for n=1,2 do
    if movie:screen(game,n) then
      love.graphics.clear(0,0,0,1,0,1)
      if n==1 and tick<213 then
        local at=tick<49 and 1 or tick<104 and 2 or 3
        local map,start,stop=towns[at][1],towns[at][2],towns[at][3]
        if tick<stop+7 then
          if tick==start and at==1 then movie:fade(1,1)
          elseif tick<start+2 and at>1 then
            fly(movie,game.scene,towns[at-1][1],towns[at-1][3]+7-towns[at-1][2])
          else
            local late=at>1 and (tick<start+8 or tick>=stop)
            fly(movie,game.scene,map,(late and math.floor(t-0.5) or tick)-(at==1 and 0 or start+1))
          end
          movie:wipe(tick-start,true,at==1)
          movie:wipe(tick-stop,false)
        end
      elseif n==2 and tick>=213 and t<748 then
        movie.town=nil
        panels(movie,t)
        movie:wipe(tick-213,true)
      end
    end
  end
end

return Town
