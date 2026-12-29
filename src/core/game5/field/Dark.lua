-- Overlay 21 0x021c7dac covers a dark cave outside a circle around the
-- player. Archive a/1/4/9 lists the zones, and a/0/7/4 is the shape.
local Binary=require("src.import.gen5.Binary")
local Dark={zones="a/1/4/9",shape="a/0/7/4"}
local floor=math.floor

local function load(field)
  if field.dark==nil then
    local ok,dark=pcall(function()
      local dark={}
      local r=Binary.reader(field.cart:member(Dark.zones,0))
      for at=0,r.size-4,4 do dark[r.u16(at)]=r.u16(at+2)%2==1 or nil end
      -- The first vertex of the shape is on the inner circle.
      local m=Binary.reader(field.cart:member(Dark.shape,0))
      local model=20+m.u32(28+m.u16(34)+4)
      local list=model+m.u32(model+12)
      assert(m.u32(model+28)==0x20000,"unexpected cave shape")
      local shape=list+m.u32(list+m.u16(list+6)+4)
      dark.radius=m.s16(shape+m.u32(shape+8)+12)/4096*32
      return dark
    end)
    field.dark=ok and dark or false
  end
  return field.dark
end

function Dark.uses(field,p)
  local dark=load(field)
  local zone=dark and field.zone and field:zone(p.map)
  return zone~=nil and zone~=false and dark[zone.id]==true
end

function Dark.lit(p) return p.services~=nil and p.services.flash==true end

-- 0x021c7f18: the circle grows for 15 ticks.
function Dark.light(g)
  g.field.flash=g.time
  g.player.services.flash=true
  g.audio:effect(0x767)
end

function Dark.radius(field,p,time)
  if not Dark.uses(field,p) then return 0 end
  local size=3
  if Dark.lit(p) then
    local t=field.flash and math.min(1,floor((time-field.flash)*30+1e-6)/15) or 1
    size=3+(10.625-3)*t
  end
  return field.dark.radius*size
end

-- The light lasts until the player enters a zone that isn't dark.
function Dark.arrive(g)
  if Dark.lit(g.player) and not Dark.uses(g.field,g.player) then
    g.player.services.flash,g.field.flash=nil,nil
  end
end

return Dark
