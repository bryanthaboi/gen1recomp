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
    diffuse=diffuse,ambient=ambient,specular=specular,emission=emission,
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
      local z=0
      for _,v in ipairs(p.vertices) do z=z+v[3]*cos+v[2]*sin end
      p.depth=z/#p.vertices
      translucent[#translucent+1]=p
    end
  end
  table.sort(translucent,function(a,b) return a.depth<b.depth end)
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
  shader:send("nearClip",1)
  shader:send("offset",{0,0,-96})
  shader:send("billboard",false)
  local bind=Shading.bind(shader,light[id],1,scene.edges)
  local function pass(parts,blend)
    g.setDepthMode("lequal",not blend)
    for _,p in ipairs(parts) do
      if blend or p.alpha==1 then
        bind(p,blend,p.blended and p.alpha==1)
        g.setMeshCullMode(p.faces==2 and "back" or "none")
        g.setColor(1,1,1,p.alpha)
        g.draw(p.mesh)
      end
    end
  end
  pass(map.parts,false)
  pass(map.translucent,true)
  g.pop()
  if scene.edges then
    g.push("all")
    g.origin()
    Shading.finish(g,scene.edges,scene.targets[1],0)
    g.pop()
  end
end

-- The HBlank window edge is x=127+y*cot(angle). Use the same line
-- through the upper edge, clamped to the viewport on every scanline.
local function wipe(t,opening,white)
  if t<0 or t>=7 then return end
  local ink=white and 1 or 0
  g.setColor(ink,ink,ink)
  local slope=t>0 and 1/math.tan(t*math.pi/8)
  for y=0,191 do
    local x=t==0 and 256 or math.max(0,math.min(256,127+math.modf(y*slope)))
    if opening then g.rectangle("fill",0,y,x,1)
    else g.rectangle("fill",x,y,256-x,1) end
  end
  g.setColor(1,1,1)
end

-- Window and background tasks run at VBlank, twice per scene step.
local function pan(t,d,delta)
  return math.floor(math.max(0,math.min(1,2*t/d))*delta)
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
local function panels(movie,tick)
  local function bg(id,x,y)
    g.draw(movie:image(id>=50 and 41 or 40,id,39,false,256,256),x or 0,y or 0)
  end
  g.push("all")
  if tick<367 then
    local h=pan(tick-328,5,64)
    window(0,h,256,192-2*h)
    bg(46)
    if tick<324 then
      -- A scheduled tilemap transfer appears on the following frame.
      bg(tick<278 and 42 or tick<295 and 43 or tick<314 and 44 or 45)
      if tick<313 then movie:sprite(66,68,65,0,128,96) end
    end
  else
    -- Entei, Suicune and Raikou occupy the upper, center and lower
    -- strips. Scrolling wraps within the DS's 256-pixel text layers.
    local cut=pan(tick-418,3,70)
    local right=256-cut-(cut>0 and 1 or 0)
    if tick>=615 then
      local x=70-pan(tick-620,253,70)
      local y=64-pan(tick-620,253,64)
      window(x,y,255-2*x,192-2*y)
      bg(52,0,pan(tick-620,254,8))
      bg(51,0,pan(tick-620,254,32))
      bg(50,0,pan(tick-620,254,48))
    end
    if tick>=371 and tick<570 then
      local slide=pan(tick-565,10,116)
      local entry=256-pan(tick-371,7,256)
      local left=math.max(cut+slide,entry)
      window(left,0,right-left,64)
      bg(48,entry+slide)
    end
    if tick>=375 and tick<585 then
      local slide=pan(tick-580,10,116)
      window(cut+slide,128,right-cut-slide,64)
      bg(49,slide)
    end
    if tick<620 then
      local slide=pan(tick-615,10,116)
      local entry=pan(tick-367,7,256)-256
      window(cut,64,math.min(right,entry+256)-cut-slide,64)
      bg(47,entry-slide)
    end
    g.setScissor()
    sprite(movie,0,32,96,tick-476)
    sprite(movie,1,128,32,tick-565)
    sprite(movie,2,128,160,tick-571)
    sprite(movie,3,128,96,tick-586)
  end
  g.pop()
end

Town.duration=750
function Town.draw(movie,game,tick)
  tick=math.floor(tick)
  movie.single=tick<213 and 1 or 2
  if tick<213 then
    if not movie:screen(game,1) then return end
    if tick==0 then g.clear(1,1,1,1,0,1); return end
    local model,start,stop=103,0,42
    if tick>=105 then model,start,stop=97,105,204
    elseif tick>=50 then model,start,stop=100,50,97 end
    if tick<stop+7 then
      -- The geometry buffer swaps one tick after the pose is prepared.
      fly(movie,game.scene,model,math.max(0,tick-start-1))
      wipe(tick-start-(model==103 and 1 or 0),true,model==103)
      wipe(tick-stop,false)
    end
  elseif movie:screen(game,2) then
    movie.town=nil
    panels(movie,tick)
    wipe(tick-213,true)
  end
end

return Town
