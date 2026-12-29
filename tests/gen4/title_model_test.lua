-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/title_model_test.lua
local T = require("tests.harness").suite("HeartGold title models")
local Model = require("src.core.game4.title.Model")
local Nitro = require("src.core.game4.Nitro")
local Binary = require("src.import.gen5.Binary")

T.raises(function() Model.new("BTX0") end, "Invalid title model", "reject a texture-only block")

-- The segment starts at the parent's scaled endpoint, but its own length
-- is independent of the parent's scale.
local parent = {bind={0,-3,0,10, 2,0,0,20, 0,0,4,30, scale={2,3,4}},scale={}}
local child = {parent=0,compensate=true,scale={},
  bind={1,0,0,1, 0,1,0,2, 0,0,1,3, scale={1,1,1}}}
local rig = setmetatable({nodes={[0]=parent,child},world={[0]={},{}}}, Model)
rig:pose(0)
T.same(rig:pose(1),{0,-1,0,4, 1,0,0,22, 0,0,1,42},"Maya scale compensation")
rig:pose(0,{4,0,0,0, 0,5,0,0, 0,0,6,0},4,5,6)
T.same(rig:pose(1),{1,0,0,4, 0,1,0,10, 0,0,1,18},"animated parent scale")

-- Draw a strip, changing joint after the first vertex. Packed normals
-- use signed 1.9 fixed point, positions here use VTX_10.
local function word(v)
  return string.char(v%256,math.floor(v/256)%256,math.floor(v/65536)%256,math.floor(v/16777216)%256)
end
local data = string.char(0x40,0x21,0x24,0x14)..word(2)..word(512)..word(0)..word(5)
  ..string.char(0x1b,0x24,0x24,0x24)..word(8192):rep(3)..word(32)..word(32768)..word(32800)
local vertices = Nitro.triangles(Binary.reader(data),0,#data,2/4096,nil,{slot=1,stack={[5]=2}})
T.eq(#vertices,6,"strip emits two triangles")
T.eq(vertices[1][10],-1,"signed normal")
T.eq(vertices[1].binding,1,"initial joint")
T.eq(vertices[2].binding,2,"matrix restored inside the display list")
T.eq(vertices[2][1],1,"position scaled once")
T.check(vertices[4]==vertices[3] and vertices[5]==vertices[2],"strip winding is consistent")

local path = os.getenv("HEARTGOLD_ROM")
if path and path ~= "" then
  local f = assert(io.open(path,"rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local Joints = require("src.core.game4.title.Joints")
  local function loadModel(id, count, shapes, triangles)
    local model = Model.new(cart:member("a/0/4/6",id))
    local joints = Joints.new(cart:member("a/0/4/6",id+1))
    T.eq(model.count,count,"title joints")
    T.eq(joints.count,model.count,"model and animation agree")
    local parts = model:skin()
    T.eq(#parts,shapes,"all shapes drawn")
    local total = 0
    for _,part in ipairs(parts) do
      assert(model.nodes[part.node] and model.set.textures[part.texture] and model.set.palettes[part.palette])
      for _,v in ipairs(part.vertices) do
        assert((part.lights==0 and #v==9) or (part.lights>0 and #v==12))
      end
      total = total + #part.vertices/3
    end
    T.eq(total,triangles,"display list geometry")
    return model,joints
  end
  local bird,joints = loadModel(25,28,20,1690)
  T.eq(#bird.mixes,4,"four wing blends")
  for _,mix in ipairs(bird.mixes) do
    -- At rest each world transform cancels the inverse bind envelope,
    -- within the quantization of the cart's 20.12 coefficients.
    for i=1,12 do
      local expected = (i==1 or i==6 or i==11) and 1 or 0
      assert(math.abs(mix.matrix[i]-expected) < (i%4==0 and 0.011 or 0.0002))
    end
  end
  local function sample(frame)
    for i=0,bird.count-1 do bird:pose(i,joints:sample(frame,i,bird.nodes[i].bind)) end
    return bird:skin()[1].vertices[1]
  end
  local v = sample(0)
  local y = v[2]
  T.check(math.abs(v[1]-97.334)<0.01 and math.abs(y-69.092)<0.01,"sampled tail position")
  T.check(sample(30)==v and math.abs(v[2]-y)>10,"animation reuses the transformed vertex")
  local particles = loadModel(38,32,31,62)
  for i=1,31 do assert(particles.nodes[i].billboard and particles.nodes[i].parent==0) end
  T.check(not particles.nodes[0].billboard,"only particle children use camera orientation")
end
T.finish()
