-- The Pokémon Storage System, with the mode that OpenPCBox of the field
-- script gives it: 0 deposit, 1 withdraw, 2 move Pokémon, 3 move items
-- (src/application/pc_box). The parts are in boxes/: Storage for what may go
-- where, Grid for touch and keys, Board and Draw for what lies on the
-- screens, Info for who is shown, and a file for each way of using them.
local Flow = require("src.core.game4.Flow")
local Grid = require("src.core.game4.boxes.Grid")
local Sound = require("src.core.game4.field.Sound")
local Storage = require("src.core.game4.boxes.Storage")
local PC = {}
Flow.into(PC)
local own={}
for _,part in ipairs({"Board","Grid","Draw","Info","Steps","Move","Tray","Actions","Lists","Withdraw","Deposit","Items","TrayItems"}) do
  for name,method in pairs(require("src.core.game4.boxes."..part)) do
    if type(method)=="function" and name~="load" then
      assert(not own[name],"Two parts of the Boxes have the same method")
      own[name],PC[name]=true,method
    end
  end
end
PC.__index = PC

function PC.new(game,onClose,mode)
  local self=setmetatable({game=game,cart=game.cart,player=game.player,onClose=onClose,mode=mode or 2,
    store=Storage.new(game.cart,game.player),places=Grid.load(game.cart),time=0,tick=0,dark=16,view=2},PC)
  self:clean()
  self:run(function() self:main() end)
  return self
end

function PC:effect(id) return Sound.effect(self.game,id) end

-- The summary and the Bag have methods for keys and the mouse, the names are
-- written on a screen that the field uses.
function PC:action(key)
  local sub=self.detail
  if key=="escape" and not (sub and sub.pointer) then key="x" end
  if not sub then return self:keypressed(key) end
  if sub.keypressed then return sub:keypressed(key) end
  return sub:action(key=="escape" and "start" or key)
end
function PC:pointer(x,y)
  local sub=self.detail
  if not sub then return self:mousepressed(2*x,2*y,1) end
  if sub.mousepressed then return sub:mousepressed(2*x,2*y,1) end
  return sub:pointer(x,y)
end

function PC:update(dt)
  local game,sub=self.game,self.detail
  if sub then
    if sub.update then sub:update(dt) end
    -- What Sound.update does for the names of the field.
    if sub.pageSoundAt and game.time>=sub.pageSoundAt then
      sub.pageSoundAt=nil
      self:effect(1690)
    end
  elseif game.extraKey=="y" then
    -- Y of the DS is the button for SUMMARY beside the tray.
    self:keypressed("y")
  end
  game.extraKey=nil
  return Flow.update(self,dt)
end

function PC:draw()
  local g,game,sub=love.graphics,self.game,self.detail
  if sub then
    if game.dualScreen and sub.pointer then game:screen(1) end
    return sub:draw()
  end
  if self:dual() then
    game:screen(1)
    self:upper()
    self:shade()
    game:screen(2)
    self:lower()
  elseif self.view==1 then self:upper()
  else self:lower() end
  self:shade()
  g.setColor(1,1,1)
end

return PC
