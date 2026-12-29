-- The statistics on the machines of the Dome's ground floor, a window over
-- the field (command 743, pokeathlon_records.c). Most lines stay hidden until
-- the player has bought their Data Card.
local Save=require("src.core.game4.pokeathlon.Save")
local Sound=require("src.core.game4.field.Sound")
local Window={}
Window.__index=Window
-- Which Data Card shows each line, from 1; 0 is shown to everybody.
local cards={[0]=0,1,2,25,21,22,0,19,20,27,5,7,18,8,9,17,6,16,10,24,26,3,4,14,23,13,11,12,15}
local lines={[0]=10,10,9}
-- What line 10 and on count, after the ten events.
local names={[0]="joined","first","last","bonuses",nil,"eventLast","linkJoined","linkFirst","linkLast",nil,
  [20]="instructions",[21]="dashes",[22]="jumps",[23]="tackles",[24]="switches",[25]="selfImpedes",[26]="points",
  [27]="failures",[28]="falls"}

function Window.value(p,line)
  if line==4 then
    local n=0
    for event=0,9 do n=n+Save.count(p,"event"..event) end
    return n
  elseif line>=10 and line<20 then return Save.count(p,"event"..line-10) end
  return Save.count(p,names[line])
end
function Window.shown(p,line) return cards[line]==0 or Save.card(p,cards[line]-1) end

function Window.new(game,page,done)
  local self=setmetatable({game=game,page=page,done=done},Window)
  game.menu,game.fieldPanel=self,true
  return self
end
function Window:update() end
function Window:close()
  Sound.effect(self.game,1501)
  self.game.menu,self.game.fieldPanel=nil,nil
  self.done()
end
function Window:keypressed(key)
  if key=="z" or key=="x" or key=="return" or key=="space" or key=="escape" or key=="backspace" then self:close() end
end
function Window:mousepressed() self:close() end

-- The label and the value of one line.
function Window:line(line)
  local p,text=self.game.player,self.game.dialogue
  if not Window.shown(p,line) then return text:message(277,3),"" end
  local label=text:message(277,line+4)
  if line==9 then
    local minutes=Save.count(p,"playTime")
    return label,text:message(277,2,{("%3d"):format(math.floor(minutes/60)),("%02d"):format(minutes%60)})
  end
  return label,tostring(math.min(9999999,Window.value(p,line)))
end

function Window:draw()
  local g,game=love.graphics,self.game
  -- The field goes on below it, as it does without a menu.
  g.push("all");g.origin()
  game.menu,game.fieldPanel=nil,nil
  game:field()
  game.menu,game.fieldPanel=self,true
  g.pop()
  if game.dualScreen then game:screen(1) end
  game.hud:window(16,8,224,176)
  local font=game.hud.regular
  for i=0,lines[self.page]-1 do
    local label,value=self:line(self.page*10+i)
    font:draw(label,24,16+16*i)
    font:draw(value,232,16+16*i,{align="right"})
  end
end

return Window
