-- New Bark Town prop 27. The mast, head and rotor share one model.
-- The four placements use the same animation and pose every field tick.
local Joints = require("src.core.game4.title.Joints")
local Model = require("src.core.game4.title.Model")
local Movement = require("src.core.game4.field.Movement")
local Turbine = {}
Turbine.__index = Turbine

function Turbine.new(bytes, set, cart)
  local model = Model.new(bytes, set)
  -- The first animation ID in the prop list (a/1/0/7 member 27) is 5.
  local joints = Joints.new(cart:member("a/1/0/6", 5))
  assert(joints.count == model.count, "Mismatched turbine joints")
  return setmetatable({model=model, joints=joints}, Turbine)
end

function Turbine:sample(timeSeconds)
  local frame = math.floor(timeSeconds * Movement.rate + 1e-6) % self.joints.frames
  if frame ~= self.frame then
    local model = self.model
    for i=0,model.count-1 do
      model:pose(i, self.joints:sample(frame, i, model.nodes[i].bind))
    end
    self.parts = model:skin()
    self.frame = frame
  end
  return self.parts
end

return Turbine
