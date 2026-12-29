-- Every trophy the player has (pokeathlon_trophies.c).
local Records=require("src.core.game4.pokeathlon.Records")
local g=love and love.graphics
local Trophies={}
Trophies.__index=Trophies

function Trophies.new(ui)
  local cart,p=ui.cart,ui.player
  local self=setmetatable({ui=ui},Trophies)
  self.courses,self.events,self.medals=Records.sums(p)
  self.total=self.courses+self.events+self.medals
  -- From above: Collective, Trust, Potential and Friendship.
  self.rows={Records.collective(p),Records.trust(cart,p),Records.potential(cart,p),Records.friendship(self.total)}
  self.count=0
  for _,n in ipairs(self.rows) do self.count=self.count+n end
  return Records.screen(self)
end

function Trophies:key(key) if key=="x" then self.left=true end end
function Trophies:touch(x,y) if Records.onReturn(x,y) then self.left=true end end

function Trophies:row(n,x,y)
  local art=Records.cursor(self.ui)
  for i=0,9 do art:draw(i<n and 1 or 0,self.ui.tick,x+i*16,y) end
end

function Trophies:bottom()
  local ui=self.ui
  g.draw(Records.image(ui,57,58,56),0,0)
  Records.write(ui,11,{ui.player.name},0,0,1)
  for i=0,3 do
    Records.write(ui,12+i,nil,1,2+4*i)
    self:row(self.rows[i+1],16,40+32*i)
  end
  Records.write(ui,32,nil,24,18,2)
  -- What the player may be called.
  ui:message(314,33+math.floor(self.count/2),nil,8,144,176)
  Records.back(ui)
  local female=ui.player.sprite==97 and 1 or 0
  ui:sprites(Records.path,16,17,18,19):draw(female,ui.tick,216,40,{palette=female})
  ui:sprites(Records.path,8,9,10,11):number(self.count,232,112,2,32)
end

function Trophies:top()
  local ui=self.ui
  g.draw(Records.image(ui,60,61,59),0,0)
  Records.write(ui,16,nil,1,0)
  Records.write(ui,17+self.rows[4],nil,1,2)
  for i,n in ipairs{self.courses,self.events,self.medals} do
    -- The number moves the cursor to the right half of the line first.
    local label,rest=ui:text(314,27+i,{("\t%4d"):format(n)}):match("^(.-)\t(.*)$")
    ui:write(label,8,16+24*i)
    ui:write(rest,8+176,16+24*i)
  end
  Records.write(ui,31,nil,3,14)
  Records.write(ui,1,nil,24,22)
  self:row(self.rows[4],96,120)
  ui:sprites(Records.path,8,9,10,11):number(self.total,176,160,4,32)
end

return Trophies
