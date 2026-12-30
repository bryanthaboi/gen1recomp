-- The best total of each course, with its team (pokeathlon_course_record.c).
local Portrait=require("src.core.game4.battle.Portrait")
local Data=require("src.core.game4.pokeathlon.Data")
local Records=require("src.core.game4.pokeathlon.Records")
local Save=require("src.core.game4.pokeathlon.Save")
local Scores=require("src.core.game4.pokeathlon.Scores")
local floor=math.floor
local g=love and love.graphics
local Courses={}
Courses.__index=Courses
local back=5
local buttons={[0]={208,16},{240,48},{208,80},{240,112},{208,144}}
local portraits={{96,64},{56,104},{136,104}}
-- The white plates below the text have the last bank for themselves.
local plates={bank=15,key="plates"}

function Courses.new(ui)
  local self=setmetatable({ui=ui,cursor=0,page=0,shift=0,records={}},Courses)
  for course=0,4 do self.records[course]=Save.course(ui.player,course) end
  if self.records[0] then self.shift=256 end
  return Records.screen(self)
end

function Courses:go(to,touch)
  self.ui:effect(self.ui.sounds.select)
  if to==self.cursor then self.touched=touch or self.touched;return end
  local forward=to>self.cursor
  self.cursor,self.touched=to,touch or self.touched and to~=back
  -- Back from RETURN the same course is still there.
  if to==back or to==self.page then return end
  self.page=to
  -- Its team slides in from the side the cursor went to.
  self.shift=self.records[to] and (forward and 256 or -256) or 0
end
function Courses:tick()
  -- A quarter of the way is left each time; from the left that rounds away
  -- from the middle, so it ends a pixel off and then jumps.
  local x=-self.shift
  local to=floor(x/4)
  self.shift=x==to and 0 or -to
end
function Courses:key(key)
  -- Nobody leaves while a team is sliding in.
  if key=="x" or key=="z" and self.cursor==back then self.left=self.shift==0
  elseif (key=="right" or key=="down") and self.cursor<back then self:go(self.cursor+1)
  elseif (key=="left" or key=="up") and self.cursor>0 then self:go(self.cursor-1) end
end
function Courses:touch(x,y)
  if Records.onReturn(x,y) then self.cursor,self.touched,self.left=back,true,self.shift==0;return end
  for i=0,4 do
    local dx,dy=x-buttons[i][1],y-buttons[i][2]
    if dx*dx+dy*dy<=256 then return self:go(i,true) end
  end
end

function Courses:bottom()
  local ui,page,record=self.ui,self.page,self.records[self.page]
  g.draw(Records.image(ui,31,32,30),0,0)
  local art,medals=Records.cursor(ui),ui:sprites(Records.path,4,5,6,7)
  local digits=ui:sprites(Records.path,20,21,22,23)
  if record then g.draw(Records.image(ui,62,63+page,30),self.shift,0) end
  g.draw(Records.image(ui,37,38,36,plates),0,0)
  for course=0,4 do
    local at,own=buttons[course],self.records[course]
    if own then
      medals:draw(course,ui.tick,at[1],at[2],{palette=course})
      local medal=Scores.medal(own.total)
      if medal>0 then art:draw((medal==2 and 5 or 2)+course%2,ui.tick,at[1],at[2]) end
    end
  end
  if record then
    for i,at in ipairs(portraits) do
      local mon=record.mons[i]
      g.draw(Portrait.get(ui.cart,Portrait.of(mon),false,1,mon.gender==1,mon.shiny),at[1]-40+self.shift,at[2]-40)
    end
    digits:number(record.total,120+self.shift,152,3,16,{zeros=true})
    digits:draw(10,ui.tick,128,56);digits:draw(11,ui.tick,40,96);digits:draw(12,ui.tick,128,152)
  end
  Records.write(ui,2,nil,0,0,1)
  Records.write(ui,4,{ui:text(313,15+page)},0,22,1)
  Records.back(ui)
  if self.cursor==back then art:draw(12,ui.tick,224,176)
  else
    local at=buttons[self.cursor]
    art:draw(self.touched and 9 or 8,ui.tick,at[1],at[2])
  end
end

function Courses:top()
  local ui,page,record=self.ui,self.page,self.records[self.page]
  g.draw(Records.image(ui,34,35,33),0,0)
  if record then g.draw(Records.image(ui,68,69+page,33),self.shift,0) end
  g.draw(Records.image(ui,40,41,39,plates),0,0)
  Records.write(ui,3,{ui:text(313,page)},16,0,0,0,{align="center"})
  if Records.goals(ui.player) then
    local medal=Scores.medal(record and record.total or 0)
    if medal<2 then Records.write(ui,5+medal,nil,16,2,0,0,{align="center"}) end
  end
  local events=Data.course(ui.cart,page)
  for i=1,3 do
    Records.write(ui,10,{tostring(i),ui:text(313,20+events[i])},3,4+2*i)
    if record then Records.write(ui,8,{("%3d"):format(record.scores[i])},22,4+2*i)
    else Records.write(ui,9,nil,22,4+2*i) end
  end
  Records.write(ui,7,nil,7,12)
  if not record then Records.write(ui,9,nil,22,12);return end
  -- The bonuses are what the events leave of the total.
  local bonus=record.total-record.scores[1]-record.scores[2]-record.scores[3]
  Records.write(ui,8,{("%3d"):format(bonus)},22,12)
  Records.write(ui,1,nil,26,22)
  for i=1,3 do
    local mon=record.mons[i]
    ui:write(ui:text(237,mon.species),(3+i)*8,(13+3*i)*8)
    ui:icon(mon,-8+8*i,88+24*i,ui.tick/30)
  end
  ui:sprites(Records.path,8,9,10,11):number(record.total,208,149,3,32,{zeros=true})
end

return Courses
