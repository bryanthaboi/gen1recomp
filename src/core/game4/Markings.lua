-- The six marks a player can put on a Pokémon to tell it from others: circle,
-- triangle, square, heart, star and diamond, bit 0 to 5 of record.markings
-- (pc_box_states.c, pc_box_ui.c). The summary and the Boxes show them.
local Markings = {}
Markings.__index = Markings
local floor = math.floor

function Markings.on(record,i) return floor((record.markings or 0)/2^i)%2==1 end

-- What the player is choosing. Nothing changes before CONFIRM.
function Markings.menu(record)
  return setmetatable({record=record,value=record.markings or 0,at=0,from=4},Markings)
end
function Markings:has(i) return floor(self.value/2^i)%2==1 end

-- Top, bottom, left and right of the six marks, CONFIRM and CANCEL
-- (sPCBoxMarkingGridHitboxes), and where the keys go: up, down, left, right.
Markings.boxes={{60,75,188,203},{60,75,220,235},{84,99,188,203},{84,99,220,235},{108,123,188,203},{108,123,220,235},
  {130,157,178,245},{162,189,178,245}}
local ways={[0]={0,2,0,1},{1,3,0,1},{0,4,2,3},{1,5,2,3},{2,6,4,5},{3,6,4,5},{4,7,6,6},{6,7,7,7}}
local directions={up=1,down=2,left=3,right=4}

-- Both answer with a sound and whether the menu is done.
local function pick(self,at)
  if at==6 then
    self.record.markings=self.value>0 and self.value or nil
    return 1501,true
  elseif at==7 then return 1500,true end
  self.value=self.value+(self:has(at) and -1 or 1)*2^at
  return 1501
end
-- For a screen that has its own cursor, as the Boxes do.
function Markings:pick(at) return pick(self,at) end
function Markings:action(key)
  if key=="z" then return pick(self,self.at)
  elseif key=="x" then return pick(self,7) end
  local way=directions[key]
  if not way then return end
  local to=ways[self.at][way]
  -- CONFIRM remembers which column the cursor came from.
  if self.at==6 and way==1 then to=self.from end
  if to==6 and self.at<6 then self.from=self.at end
  if to==self.at then return end
  self.at=to
  return 1500
end
function Markings:touch(x,y)
  for i,box in ipairs(Markings.boxes) do
    if y>=box[1] and y<=box[2] and x>=box[3] and x<=box[4] then
      self.at=i-1
      return pick(self,i-1)
    end
  end
end

return Markings
