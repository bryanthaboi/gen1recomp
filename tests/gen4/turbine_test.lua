-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/turbine_test.lua
local T = require("tests.harness").suite("New Bark Town wind turbines")
local Turbine = require("src.core.game4.field.Turbine")

-- Repeated placements and intermediate display frames share the pose.
local updates = 0
local fake = setmetatable({
  model={count=1, nodes={[0]={bind=7}},
    pose=function(self, i, value) self.value = value end,
    skin=function(self) updates=updates+1; return self.value end},
  joints={frames=3, sample=function(_, frame, i, bind) return frame+bind end},
}, Turbine)
T.eq(fake:sample(0),7,"first pose")
for i=1,4 do fake:sample(1/60) end
T.eq(updates,1,"reuse across four turbines and the next display frame")
T.eq(fake:sample(1/30),8,"advance once per field update")
T.eq(fake:sample(3/30),7,"loop at the clip length")

local path = os.getenv("HEARTGOLD_ROM")
if path and path ~= "" then
  local f = assert(io.open(path,"rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local set = require("src.core.game4.Nitro").textures(cart:member("a/0/7/0",0))
  local turbine = Turbine.new(cart:member("a/0/4/0",27),set,cart)
  local parts = turbine:sample(0)
  T.eq(#parts,3,"mast, head and rotor")
  T.eq(turbine.joints.frames,240,"eight-second loop")
  for i,part in ipairs(parts) do
    T.check(part.node==i-1 and part.lights==1 and part.polygonId==1,"field material and joint")
    assert(set.textures[part.texture] and set.palettes[part.palette])
  end
  local mast,head,rotor = parts[1].vertices[1],parts[2].vertices[1],parts[3].vertices[1]
  local mx,hx,rx,ry = mast[1],head[1],rotor[1],rotor[2]
  local moved,turned = false,false
  for tick=1,239 do
    assert(turbine:sample(tick/30)==parts and turbine.frame==tick)
    assert(mast[1]==mx)
    if math.abs(head[1]-hx)>1 then moved=true end
    if math.abs(rotor[2]-ry)>0.5 then turned=true end
    for _,v in ipairs(parts[3].vertices) do
      assert(v[2]>=69 and v[2]<=91)
      assert(math.abs(v[10]^2+v[11]^2+v[12]^2-1)<0.01)
    end
  end
  T.check(moved and turned,"the head turns and the rotor spins above the mast")
  turbine:sample(8)
  T.check(rotor[1]==rx and rotor[2]==ry and head[1]==hx,"same pose at the loop boundary")
end
T.finish()
