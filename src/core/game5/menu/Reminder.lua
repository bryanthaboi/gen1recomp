-- The moves that a Pokémon can remember. Archive a/1/2/4 and text bank 204.
local Animation=require("src.import.gen5.Animation")
local Art=require("src.core.game4.UiArt")
local Evolution=require("src.core.game5.Evolution")
local Progression=require("src.core.game5.Progression")
local Services=require("src.core.game5.menu.Services")
local Reminder={}
local path,common,bank="a/1/2/4","a/0/8/3",204
local floor=math.floor
local ink={color={90/255,82/255,82/255},shadow={165/255,165/255,173/255}}
local white={color={1,1,1},shadow=ink.shadow}
-- ARM9 0x020275ec
local typeBank={[0]=0,0,1,1,0,0,2,1,0,0,1,2,0,1,1,2,0}

local function art(g,s)
  if s.art then return s.art end
  local a={cells={}}
  s.art=a
  a.upper=Art.screen(g.cart,path,1,4,0)
  a.lower=Art.screen(g.cart,path,1,2,0)
  a.cursor=assert(Animation.nanr(Art.member(g.cart,path,12)))
  function a.cell(from,tiles,cells,index,pal,x,y,stride,palette)
    local key=tiles..":"..index
    a.cells[key]=a.cells[key] or Art.cell(g.cart,from,tiles,cells,index,pal,palette,stride)
    a.cells[key](x,y)
  end
  a.buttons=require("src.core.game5.menu.Buttons").new(g.cart,g.font)
  return a
end

local function put(g,text,x,y,look,align)
  g.font:draw(text,x,y,{color=look.color,shadow=look.shadow,align=align,spacing=16})
  love.graphics.setColor(1,1,1)
end

local function row(g,a,id,pp,icon,x,y,ppx,ppy)
  local move=g.battle:move(id)
  a.cell(common,34+move.kind,61,0,33,icon,y+8,nil,typeBank[move.kind])
  put(g,move.name,x,y,white)
  put(g,g.text:get(bank,25),ppx,ppy,ink)
  local most=g.battle.data:pp(type(pp)=="table" and pp or {id=id})
  local text=(type(pp)=="table" and pp.pp or most).."/"..most
  put(g,text,ppx+25+(tonumber(text:match("%d+"))<10 and g.font:width("0") or 0),ppy,ink)
end

function Reminder.upper(g)
  local s=g.service or g.stage
  local a=art(g,s)
  love.graphics.setColor(1,1,1)
  love.graphics.draw(a.upper,0,0)
  put(g,g.text:get(bank,39),8,4,white)
  put(g,g.battle:name(s.mon.id,s.mon.form),168,32,ink)
  put(g,g.text:get(bank,38):gsub("{0202:0}",("%3d"):format(s.mon.level)),240,48,ink,"right")
  for i,move in ipairs(s.mon.moves) do row(g,a,move.id,move,38,56,8+32*i,64,24+32*i) end
  g.battle:sprite(s.mon,208,158,1,g.time,false,true)
end

function Reminder.draw(g)
  local s=g.service or g.stage
  local a=art(g,s)
  love.graphics.setColor(1,1,1)
  love.graphics.draw(a.lower,0,0)
  local id=s.ids[s.top+s.at]
  if id then
    local move=g.battle:move(id)
    local none=g.text:get(bank,33)
    put(g,g.text:get(202,id),8,0,ink)
    a.cell(common,56+move.category,61,0,33,33,56,nil,move.category==2 and 1 or 0)
    put(g,g.text:get(bank,23),64,48,ink)
    put(g,move.power<2 and none or tostring(move.power),136,48,ink,"right")
    put(g,g.text:get(bank,24),152,48,ink)
    put(g,(move.accuracy==0 or move.accuracy>100) and none or tostring(move.accuracy),240,48,ink,"right")
  end
  for i=0,3 do
    local known=s.ids[s.top+i]
    if known then row(g,a,known,nil,47,64,72+24*i,160,72+24*i) end
  end
  a.cell(path,11,10,Animation.frame(a.cursor,0,g.time*60).index,5,128,80+24*s.at,2)
  a.cell(common,20,21,s.top+3<#s.ids and 2 or 16,19,8,168)
  a.cell(common,20,21,s.top>1 and 3 or 17,19,40,168)
  a.cell(common,20,21,1,19,224,168)
end

-- The list stays behind the messages and the choices.
function Reminder.stage(g,index)
  if index==1 then return Reminder.upper(g) end
  Reminder.draw(g)
  if g.mode~="dialogue" and g.mode~="confirm" then return end
  local lg,a=love.graphics,g.stage.art
  local printing=g:printing()
  local choice=g.mode=="confirm" and not printing
  if choice then
    lg.setColor(0,0,0,0.5)
    lg.rectangle("fill",0,0,256,192)
    lg.setColor(1,1,1)
  end
  local View=require("src.core.game5.View")
  View.frame(g,8,144,232,48)
  View.lines(g,g.page,16,152,printing and floor(g.printTime*g.printRate) or nil)
  if choice then
    for i=1,2 do a.buttons:draw(g.text:get(bank,39+i),168,40+24*i,80,g.cursor==i) end
  elseif not printing and g.mode=="dialogue" then
    lg.setColor(1,1,1)
    lg.draw(g.arrow,223,174+floor(1.5*math.sin(6*g.time)))
  end
end

function Reminder.release(s)
  if s.keep or not s.art then return end
  s.art.upper:release()
  s.art.lower:release()
  s.art=nil
end

local function move(g,s,down)
  if down and s.at<3 then s.at=s.at+1
  elseif down and s.top+3<#s.ids then s.top=s.top+1
  elseif not down and s.at>0 then s.at=s.at-1
  elseif not down and s.top>1 then s.top=s.top-1
  else return end
  g.audio:effect(0x548)
end

function Reminder.press(g,key)
  local s=g.service
  if key=="up" or key=="down" then move(g,s,key=="down")
  elseif key=="a" and s.ids[s.top+s.at] then
    g.audio:effect(0x54d)
    g:resume(s.ids[s.top+s.at])
  elseif key=="b" then
    g.audio:effect(0x551)
    g:resume()
  end
end

function Reminder.tap(g,x,y)
  local s=g.service
  if y>=168 then
    if x>=224 then return Reminder.press(g,"b") end
    if x<64 then
      local down=x<32
      if down and s.top+3<#s.ids then s.top=s.top+1 g.audio:effect(0x548)
      elseif not down and s.top>1 then s.top=s.top-1 g.audio:effect(0x548) end
    end
  elseif y>=68 and y<164 and x>=21 and x<235 then
    s.at=floor((y-68)/24)
    Reminder.press(g,"a")
  end
end

local function teach(g,mon,id)
  local data,name=g.battle.data,g.battle:label(mon)
  local label=data:move(id).name
  local function say(line,other) Evolution.say(g,bank,line,name,other or label) end
  if #mon.moves<4 then
    assert(Progression.learn(data,mon,id))
    g.audio:fanfare(0x515)
    say(14)
    return true
  end
  while true do
    if Evolution.ask(g,bank,15,name,label) then
      local slot=require("src.core.game5.menu.Summary").pick(g,mon,id)
      if slot then
        local old=data:move(mon.moves[slot].id).name
        assert(Progression.learn(data,mon,id,slot))
        say(16,old)
        g.audio:fanfare(0x515)
        say(17)
        return true
      end
    end
    if Evolution.ask(g,bank,18,name,label) then
      say(19)
      return false
    end
  end
end

-- ids are the moves in the order of the list. Returns whether one was learned.
function Reminder.run(g,mon,ids)
  local s={screen=Reminder,mon=mon,ids=ids,top=1,at=0,keep=true}
  local speaker,talker=g.speaker,g.talker
  g.speaker,g.talker=nil,nil
  local done
  while done==nil do
    g.stage=nil
    local id=Services.open(g,Reminder,s)
    g.stage=s
    if id then
      if Evolution.ask(g,bank,12,g.battle:label(mon),g.battle.data:move(id).name) then done=teach(g,mon,id) end
    elseif Evolution.ask(g,bank,13,g.battle:label(mon)) then done=false end
  end
  g.stage,s.keep=nil,nil
  Reminder.release(s)
  g.speaker,g.talker=speaker,talker
  g.balloon=nil
  return done
end

return Reminder
