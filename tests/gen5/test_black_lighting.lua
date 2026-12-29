local T=require("tests.harness")
local Lighting=require("src.core.game5.battle.Lighting")
local Arena=require("src.core.game5.battle.Arena")

-- A small light bank with a negative minute offset before sunset.
local function entry(key,minute,red,green,blue)
  local color=red+32*green+1024*blue
  return string.char(key,0,minute%256,math.floor(minute/256)%256,0,0,0,0,
    color%256,math.floor(color/256))..string.rep("\0",42)
end
local bank=entry(4,0,1,2,3)..entry(0,0,4,5,6)..entry(2,-90,24,22,20)
local fixture={member=function() return bank end}
local function color(season,hour,minute)
  return Arena.color(fixture,{light=0},season,{hour=hour,min=minute})
end
T.same(color(1,4,59),{4,5,6},"spring dawn")
T.same(color(2,4,59),{24,22,20},"earlier summer dawn")
T.same(color(1,15,29),{24,22,20},"negative offset before sunset")
T.same(color(1,15,30),{1,2,3},"select next entry at exact threshold")
T.same(color(4,23,59),{1,2,3},"night wraps to first record")

local material={lights=0,diffuse={25/31,25/31,25/31},ambient={1,1,1}}
local vertex={[11]=1}
local function tint(light)
  Lighting.shade(material,vertex,light)
  return {vertex[6]*63,vertex[7]*63,vertex[8]*63}
end
local noon={24,22,20}
T.same(tint(noon),{51,51,51},"bedroom material is unlit")
material.lights=1
T.same(tint(noon),{63,63,63},"flat grass saturates in direct sunlight")
vertex[11]=0
T.same(tint(noon),{47,43,39},"sky receives ambient light")
vertex[11]=-1
T.same(tint({11,11,16}),{21,21,31},"night ambient only on downward faces")

local battle={p={},effect={kind="move",move={id=43}}}
local function fade(tick)
  battle.elapsed=tick/60
  return Lighting.fade(battle)
end
T.eq(fade(-1),0,"the text lead-in stays bright")
T.eq(fade(1),0,"Leer waits a tick between palette changes")
T.eq(fade(2),1,"first step toward black")
T.eq(fade(24),12,"maximum fade at the end of the pan")
T.eq(fade(88),12,"hold through target shake")
T.eq(fade(100),6,"restore palette over 24 ticks")
T.eq(fade(112),0,"restore the unmodified field")
battle.p.noScene=true
T.eq(fade(40),0,"battle scenes disabled")
battle.p.noScene=false
battle.effect.move.id=39
T.eq(fade(40),0,"Tail Whip leaves field and stage alone")

-- Project a vertical strip of an actor onto the same plane used by
-- MCSS_Draw, independently of LÖVE's vertex rasterization.
do
  local Camera=require("src.core.game5.battle.Camera")
  local camera=Camera.project(Camera.action)
  local shader,mesh={},{}
  function shader:send(name,value) self[name]=value end
  function mesh:setTexture(image) self.image=image end
  function mesh:setVertices(vertices) self.vertices=vertices end
  local lighting=setmetatable({camera=camera,shader=shader,silhouette=mesh},Lighting)
  local atlas={image={getDimensions=function() return 128,128 end},origin=0,baseline=32}
  local quad={getViewport=function() return 64,32,8,32 end}
  local frame={rotation=0,scale_x=4096,scale_y=4096,translate_x=0,translate_y=0}
  local saved=love
  local function skip() end
  love={graphics={setShader=skip,getShader=skip,draw=skip}}
  lighting:shadow(atlas,quad,frame,false,false,camera.foeX,camera.foeY,1)
  love=saved
  local head,feet=mesh.vertices[1],mesh.vertices[3]
  T.same(shader.offset,{-0.25,0,-0.375},"Pokémon ground offset")
  T.eq(head[4],0.5,"shadow samples current atlas column")
  T.eq(head[5],0.25,"shadow samples current atlas row")
  T.eq(feet[3],0,"base stays on ground")
  T.check(head[3]<feet[3],"shadow projects away from viewer")
  T.check(head[1]*camera.right.x+head[3]*camera.right.z>0,"shadow extends right of feet")
end

local path=os.getenv("BLACK_ROM")
if path then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  for season=1,4 do
    T.same(Arena.color(cart,{light=31+season},season,{hour=13,min=10}),noon,"Route 1 daylight "..season)
    local night=season==4 and {9,10,20} or {11,11,16}
    T.same(Arena.color(cart,{light=31+season},season,{hour=1,min=0}),night,"Route 1 night "..season)
  end
  for _,inside in ipairs({true,false}) do
    local place=inside and {background=9,terrain=1} or Arena.route
    local field,joints,stage=Lighting.models(cart,place,1)
    T.eq(stage.parts[1].texture,inside and "batt_stage04" or "batt_stage24","platform")
    T.eq(field.parts[1].texture,inside and "batt_field10" or "batt_field01","ground")
    T.eq(field.parts[2].texture,inside and "batt_sky10" or "batt_sky01","sky")
    T.eq(#field.parts,inside and 8 or 6,"all translucent planes loaded")
    T.eq(joints.frames,1601,"sky animation length")
    local i=inside and 3 or 4
    local function brush(tick)
      return (joints:sample(tick,i,field.nodes[i].bind))
    end
    T.neq(brush(60)[1],brush(0)[1],"brush moves around field")
    T.same(brush(1601),brush(0),"camera-independent animation loop")
  end
end
T.finish("Black battle lighting")
