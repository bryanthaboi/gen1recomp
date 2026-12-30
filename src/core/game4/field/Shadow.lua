local Movement=require("src.core.game4.field.Movement")
local Props=require("src.core.game4.Props")
local Shadow={}
Shadow.__index=Shadow

-- src/gf_rtc.c:165, src/field/field_shadow.c:104 and 110
local hours={{14,1,1},{18,1.25,1.25},{18,1.25,1},{8,1.125,1},{4,0.875,0.875}}
local steps={0x200/4096,0x10/4096,0x10/4096}

function Shadow.new() return setmetatable({},Shadow) end

function Shadow.rest(hour)
  local row=hours[hour<4 and 5 or Props.phase(hour)]
  return row[1],row[2],row[3]
end

local function toward(value,target,by)
  if value<target then return math.min(target,value+by) end
  return math.max(target,value-by)
end

-- src/field/field_shadow.c:173
function Shadow:at(time,hour)
  local tick=math.floor(time*Movement.rate+1e-6)
  local goal={Shadow.rest(hour)}
  if not self.now or tick<self.tick then self.now=goal
  else
    local by=tick-self.tick
    for i=1,3 do self.now[i]=toward(self.now[i],goal[i],steps[i]*by) end
  end
  self.tick=tick
  return math.floor(self.now[1]),self.now[2],self.now[3]
end

-- asm/overlay_01_sprite_data.s:22 and 436
local partners={{415,420},{428,1042},{1043,1049}}
local large={{418,420},{667,668},{710,711},{782,782},{843,845},{964,965},{967,969},{976,993},{1043,1045}}
local function within(list,id)
  for _,run in ipairs(list) do if id>=run[1] and id<=run[2] then return true end end
  return false
end

-- src/field/map_object_models.c:92
local leans={[true]={up={0,1},down={0,-1},left={10,0},right={-10,0}},
  [false]={up={0,0},down={0,0},left={2,0},right={-2,0}}}
function Shadow.lean(sprite,dir)
  if not within(partners,sprite) then return 0,0 end
  local by=leans[within(large,sprite)][dir or "down"]
  return by[1],by[2]
end

-- src/field/field_shadow.c:414
local offsets={up={0,2},down={0,-2},left={6,0},right={-6,0}}
function Shadow.offset(sprite,dir)
  if not within(large,sprite) then return 0,0 end
  local by=offsets[dir or "down"]
  return by[1],by[2]
end

return Shadow
