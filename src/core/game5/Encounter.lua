-- The openings of a battle, table 0x021db4fc of overlay 21. The upper LCD
-- flashes twice. Then a copy of it is bent (ov076), rippled (ov078) or cut
-- into turning blocks (ov079 to ov081), or a cut-in plays (ov073).
local Art = require("src.core.game4.UiArt")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Cutin = require("src.core.game5.field.Cutin")
local Scenes = require("src.core.game5.Scenes")
local floor,min,max = math.floor,math.min,math.max
local Encounter = {}
-- The effects run at 30 Hz. Allow for the screen capture before they
-- move, then hold the covered LCDs until the battle has loaded.
local flashTicks, start, loading = 32,44,72
local cutinStart, cutinLoading = 78,88

local models = {[0]={7},[1]={9},[5]={5},[6]={3},[31]={1},[35]={11,sound=0x7f3}}

-- Blocks of w by h pixels. step names the blocks that start on a tick,
-- turn gives x, y, z and the angle of a block that has run for n ticks.
local function wave(cols,rows) -- ov079 0x021f5ae4
  local out={}
  for i=0,cols*rows-1 do out[i]=i end
  return out
end
local function spread(cols,rows) -- ov081 0x021f5aec
  local out,edge,left,tick={},{51,149,91},cols*rows,0
  while left>0 do
    local around={}
    for _,i in ipairs(edge) do
      if not out[i] then out[i],left=tick,left-1 end
      local x,y=i%cols,floor(i/cols)
      if y>0 then around[#around+1]=i-cols end
      if x<cols-1 then around[#around+1]=i+1 end
      if y<rows-1 then around[#around+1]=i+cols end
      if x>0 then around[#around+1]=i-1 end
    end
    edge={}
    for _,i in ipairs(around) do if not out[i] then edge[#edge+1]=i end end
    tick=tick+2
  end
  return out
end
local function columns(cols,rows) -- ov080 0x021f5ae8
  local out={}
  for i=0,cols*rows-1 do out[i]=2*(i%cols) end
  return out
end
local blocks = {
  [7]={size=32,order=wave,ticks=24,turn=function(n) return 0,0,min(n,24)/16 end},
  -- The shift to the right gains a pixel a tick.
  [8]={size=16,order=spread,turn=function(n) return n*(n+1)/2,n>0 and 1 or 0,min(n,64)/128 end},
  [9]={size=16,order=columns,ticks=64,turn=function(n) return 0,0,min(n,64)/128 end},
}

-- Overlay 74 0x021f54f0: a record of a/1/1/7, then the face and palette in
-- a/1/8/0 and the name in text bank 176. vs also shows the player.
local cutins = {[3]={24},[4]={25},[28]={16,20,42,19},[29]={16,21,43,20},[30]={15},[32]={21},[33]={22},[34]={23}}
for i=0,1 do cutins[10+i]={13,2+i,24+i,1+i,vs=true} end
for i=2,12 do cutins[10+i]={13,2+i,24+i,1+i,vs=true} end
for i=13,17 do cutins[10+i]={14,2+i,24+i,1+i,vs=true} end
local still = {[12]=true,[19]=true} -- 0x021c2bd4
local whites = {[0]=true,true,true,[4]=true,[5]=true,[6]=true,[8]=true,[9]=true,[31]=true,[32]=true,
  [33]=true,[34]=true,[35]=true}

local function flash(tick,lower)
  return lower and 0 or (8-math.abs(tick%16-8))/8
end

-- Returns the tick of the effect, then the opacity of the cover.
function Encounter.phase(scene,tick,lower)
  if tick<flashTicks then return nil,flash(tick,lower) end
  if scene.cutin then
    if tick<cutinStart then
      local level=max(0,min(1,(tick-36)/6,(cutinStart-tick)/6))
      return nil,(lower or still[scene.record]) and 0 or level
    end
    local cover=cutinStart+2*scene.length
    return floor((tick-cutinStart)/2),max(0,min(1,(tick-cover)/4))
  end
  if tick<start then return nil,0 end
  local level=floor((tick-start-2*scene.rampAt)/scene.rampStep+0.5)
  return floor((tick-start)/2),max(0,min(8,level))/8
end

function Encounter.new(g,opening)
  local scene={opening=opening,white=whites[opening]==true,cues={}}
  local row=cutins[opening]
  if row then
    scene.cutin,scene.record=Cutin.load(g.cart,row[1]),row[1]
    scene.length=scene.cutin.length
    scene.duration=(cutinStart+2*scene.length+cutinLoading)/60
    for i,cue in ipairs(Cutin.cues[row[1]] or {}) do scene.cues[i]={cue[1],(cutinStart+2*cue[2])/60} end
    return scene
  end
  if models[opening] then
    local id=models[opening][1]
    local function member(n) return Art.member(g.cart,"a/1/2/9",n) end
    scene.model,scene.joints=Model.new(member(id)),Joints.new(member(id-1))
    assert(scene.joints.count==scene.model.count,"Invalid encounter model")
    scene.length=scene.joints.frames
    -- 0x021f5468 covers the LCDs over the last 20 frames.
    scene.rampAt,scene.rampStep=scene.length-20,4
    if models[opening].sound then scene.cues[1]={models[opening].sound,start/60} end
  elseif opening==2 then
    -- ov078 0x021f5698: seven drops, nine ticks apart.
    scene.length,scene.rampAt,scene.rampStep=62,50,1
  else
    local b=assert(blocks[opening],"unknown battle opening")
    local cols,rows=256/b.size,192/b.size
    scene.blocks,scene.cols,scene.rows,scene.order=b,cols,rows,b.order(cols,rows)
    local last=0
    for i,tick in pairs(scene.order) do
      local ticks,x=b.ticks,(i%cols+0.5)*b.size-128
      if not ticks then
        ticks=0
        while x+b.turn(ticks)<256 do ticks=ticks+1 end
      end
      last=max(last,tick+ticks)
    end
    scene.rampAt,scene.rampStep=last,1
    scene.length=scene.rampAt+4
  end
  scene.duration=(start+2*scene.length+loading)/60
  return scene
end

function Encounter.play(g,opening)
  local scene=Encounter.new(g,opening)
  scene.started=g.time
  g.encounter=scene
  local function wait(at)
    Scenes.timed(g,"encounter",scene.started+at-g.time)
    return g.time+1e-6>=scene.started+at
  end
  local running=true
  for _,cue in ipairs(scene.cues) do
    running=running and wait(cue[2])
    if running then g.audio:effect(cue[1]) end
  end
  if running then wait(scene.duration) end
  g.encounter=nil
  Encounter.release(scene)
  return scene.white
end

-- arm9 SCREENTEX_Draw. The view angle has a sine of 1398/4096.
-- The 256x192 capture occupies the first 192 rows of the DS texture.
local projection = [[
  #ifdef VERTEX
  uniform float eye;
  vec4 position(mat4 tp, vec4 p) {
    float depth = eye-p.z;
    vec2 pixel = vec2(128.0,96.0)*depth + vec2(p.x,-p.y)*(96.0*3850.0/1398.0);
    vec4 clip = tp*vec4(pixel,0.0,depth);
    clip.z = depth-2.0;
    return clip;
  }
  #endif
  #ifdef PIXEL
  vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 px) {
    return Texel(tex,uv * vec2(1.0,4.0/3.0));
  }
  #endif
]]
local format={{"VertexPosition","float",3},{"VertexTexCoord","float",2}}

local function capture(g,scene,drawField)
  local lg=love.graphics
  scene.screen=lg.newCanvas(512,384,{dpiscale=g.modelDpi or 1})
  scene.screen:setFilter("nearest","nearest")
  lg.push("all")
  lg.setCanvas({scene.screen,depthstencil=g.depth})
  lg.clear(0,0,0,1,0,1)
  g.flat=true
  drawField(g)
  g.flat=nil
  lg.pop()
  scene.shader=lg.newShader(projection)
end

function Encounter.release(scene)
  if scene.cutin then Cutin.free(scene.cutin) end
  for _,name in ipairs({"screen","shader","mesh"}) do
    if scene[name] then scene[name]:release() end
  end
end

-- The model stands on the X and Z axes.
local function bent(scene,tick)
  local out,model={},scene.model
  local frame=min(scene.length-1,tick)
  for i=0,model.count-1 do model:pose(i,scene.joints:sample(frame,i,model.nodes[i].bind)) end
  for _,part in ipairs(model:skin()) do
    for _,v in ipairs(part.vertices) do out[#out+1]={v[1],-v[3],v[2],v[4],v[5]} end
  end
  return out,528
end

local function quad(out,a,b,c,d)
  for _,v in ipairs({a,b,c,a,c,d}) do out[#out+1]=v end
end

-- ov078 0x021f5950.
local across,down=33,25
local function towardZero(v) return v<0 and -floor(-v) or floor(v) end
function Encounter.ripple(ticks)
  local h,speed={},{}
  for i=0,across*down-1 do h[i],speed[i]=0,0 end
  local drops,wait=7,0
  for _=1,ticks do
    local old={}
    for i=0,across*down-1 do old[i]=h[i] end
    if drops>0 then
      if wait==0 then h[412],wait,drops=0x400,8,drops-1
        if drops==0 then return h end
      else wait=wait-1 end
    end
    for i=0,across*down-1 do
      local x,y=i%across,floor(i/across)
      if x>0 and x<across-1 and y>0 and y<down-1 then
        speed[i]=speed[i]+towardZero((old[i-1]+old[i+1]+old[i-across]+old[i+across])/4)-h[i]
        h[i]=max(-0x1000,min(0x1000,h[i]+speed[i]))
      end
    end
  end
  return h
end

local function rippled(_,tick)
  local h,out=Encounter.ripple(min(tick+1,55)),{}
  local function point(x,y) return {x-16,12-y,h[y*across+x]/64,x/32,y/32} end
  for y=0,down-2 do
    for x=0,across-2 do quad(out,point(x,y),point(x+1,y),point(x+1,y+1),point(x,y+1)) end
  end
  return out,33
end

local function cut(scene,tick)
  local out,b,cols={},scene.blocks,scene.cols
  local half=b.size/2
  for i=0,cols*scene.rows-1 do
    local n=max(0,tick+1-scene.order[i])
    local right,near,angle=b.turn(n)
    local c,s=math.cos(angle*2*math.pi),math.sin(angle*2*math.pi)
    local col,row=i%cols,floor(i/cols)
    -- Only the front of a block has a picture.
    if c>0 then
      local x,y=col*b.size+half-128+right,96-row*b.size-half
      local function corner(dx,dy)
        return {x+dx*half,y+dy*half*c,near+dy*half*s,(col+(dx+1)/2)*b.size/256,(row+(1-dy)/2)*b.size/256}
      end
      quad(out,corner(-1,1),corner(1,1),corner(1,-1),corner(-1,-1))
    end
  end
  return out,264
end

local function effect(g,scene,tick,drawField)
  local lg=love.graphics
  if not scene.screen then capture(g,scene,drawField) end
  local vertices,eye=(scene.model and bent or scene.blocks and cut or rippled)(scene,tick)
  local shade=scene.white and 1 or 0
  lg.clear(shade,shade,shade,1,false,true)
  if #vertices==0 then return end
  local mesh=lg.newMesh(format,vertices,"triangles","stream")
  mesh:setTexture(scene.screen)
  if scene.mesh then scene.mesh:release() end
  scene.mesh=mesh
  lg.push("all")
  lg.setDepthMode("lequal",true)
  lg.setColor(1,1,1,1)
  lg.setShader(scene.shader)
  scene.shader:send("eye",eye)
  lg.draw(mesh)
  lg.pop()
end

-- 0x021c1e7c puts the faces and the names into the textures of the model.
local function faces(g,scene)
  local row=cutins[scene.opening]
  if scene.dressed or not row[2] then return end
  scene.dressed=true
  local own={trwb_face001=Art.tiles(g.cart,"a/1/8/0",row[2],row[3],16,16)}
  local names={name_up=g.text:get(176,row[4])}
  if row.vs then
    local hero=g.player.gender=="girl" and 1 or 0
    own.trwb_hero_ine=Art.tiles(g.cart,"a/1/8/0",hero,22+hero,16,16)
    names.name_down=g.player.name
  end
  local lg=love.graphics
  for name,text in pairs(names) do
    local canvas=lg.newCanvas(128,16,{dpiscale=1})
    canvas:setFilter("nearest","nearest")
    lg.push("all")
    lg.reset()
    lg.setCanvas(canvas)
    lg.clear(0,0,0,0)
    local player=name=="name_down"
    g.font:draw(text,player and 60 or 0,0,{align=player and "right" or "left",color={1,1,1,1},shadow={0,0,0,1}})
    lg.pop()
    own[name]=canvas
  end
  local base=require("src.core.game5.field.Scene").image
  scene.cutin.image=function(set,tex,...)
    for name,image in pairs(own) do if tex==set.textures[name] then return image end end
    return base(set,tex,...)
  end
end

function Encounter.draw(g,index,drawField)
  local lg,scene=love.graphics,g.encounter
  local tick=floor((g.time-scene.started)*60+1e-6)
  local frame,level=Encounter.phase(scene,tick,index==2)
  if index==2 then g.menu:idle(g.player)
  elseif level<1 or not frame then
    if scene.cutin or not frame then drawField(g) end
    if frame and scene.cutin then
      faces(g,scene)
      lg.push("all")
      Cutin.render(scene.cutin,min(frame,scene.length-1))
      lg.pop()
    elseif frame then effect(g,scene,frame,drawField) end
  end
  if level>0 then
    local shade=(not frame or scene.white) and 1 or 0
    lg.setColor(shade,shade,shade,level)
    lg.rectangle("fill",0,0,256,192)
    lg.setColor(1,1,1)
  end
end

return Encounter
