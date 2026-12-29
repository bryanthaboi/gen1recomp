-- The numbers after a level: first how much each stat rose, then what they
-- are now (STATE_GET_EXP_LEVEL_UP_SUMMARY). Each page waits for a button.
local Art = require("src.core.game4.UiArt")
local Rules = require("src.core.game4.battle.Rules")
local Widgets = require("src.core.game4.battle.Widgets")
local LevelWindow = {}
LevelWindow.__index = LevelWindow

-- The names are rows of message bank 443.
local rows={{"maxHp",8},{"attack",1},{"defense",2},{"specialAttack",4},{"specialDefense",5},{"speed",3}}
local obj="a/0/0/8"

-- old and new are the Pokémon before and after. One that isn't out gets a
-- plate with its name.
function LevelWindow.show(battle,old,new,plate,after)
  if not battle.animated then return after() end
  local window=setmetatable({old=old,new=new,plate=plate,start=battle.time},LevelWindow)
  battle.levelWindow=window
  local function wait(done)
    battle.phase,battle.actor,battle.timer="action",nil,nil
    battle.resume=function()
      battle.audio:effect(1500)
      done()
    end
  end
  wait(function()
    window.totals=true
    wait(function()
      battle.levelWindow=nil
      after()
    end)
  end)
end

-- The palette keeps only the banks it uses, so the size in its header is
-- larger than the data that follows it.
local function packed(cart,id)
  local data=Art.member(cart,obj,id)
  local size=data:byte(21)+data:byte(22)*256-24
  return data:sub(1,32)..string.char(size%256,math.floor(size/256)).."\0\0"..data:sub(37)
end

local function nameplate(self,battle,ui)
  local cart,mon=battle.cart,self.new
  if not self.box then
    local palette=packed(cart,82)
    local colors=Widgets.colors(cart,obj,palette)
    self.box=Art.cell(cart,obj,256,257,0,palette,0,2)
    self.ink,self.shade=colors[17],colors[18]
    local gender=Widgets.gender(mon)
    self.label=Rules.message(cart,197,gender==0 and 944 or gender==1 and 945 or 946,
      {ui:species(mon),tostring(mon.level)})
  end
  self.box(128,0)
  ui:icon(mon,136,8,battle.time-self.start)
  ui.normal:draw(self.label,176,8,{color=self.ink,shadow=self.shade})
end

function LevelWindow:draw(battle,ui)
  local g,font=love.graphics,ui.normal
  if self.plate then nameplate(self,battle,ui) end
  battle.hud:window(136,56,112,96)
  g.setColor(1,1,1)
  g.rectangle("fill",136,56,112,96)
  for i,row in ipairs(rows) do
    local y=40+16*i
    font:draw(Rules.message(battle.cart,443,row[2]),136,y)
    if self.totals then font:draw(tostring(self.new[row[1]]),244,y,{align="right"})
    else
      -- A number of one digit keeps the place of the other.
      font:draw("+",216,y)
      font:draw(tostring(self.new[row[1]]-self.old[row[1]]),216+font:width("+00"),y,{align="right"})
    end
  end
end

return LevelWindow
