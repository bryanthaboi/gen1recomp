-- The big buttons that take the lower screen while someone wants an answer:
-- YES and NO, or a list of two to eight (field/touchscreen_choice_menu.c).
-- With one screen there is no room beside the question, so Hud.lua draws small
-- windows there. The choice itself stays in game.list, or game.prompt and no.
local Art=require("src.core.game4.UiArt")
local Font=require("src.core.game4.Font")
local Movement=require("src.core.game4.field.Movement")
local Sound=require("src.core.game4.field.Sound")
local Widgets=require("src.core.game4.battle.Widgets")
local Choices={}
local path="a/2/3/7"
-- How long the outline of the chosen button blinks.
local blink=14

-- By the number of buttons: where they begin (the text is 16 lower, or 8 with
-- two columns) and the first and last line that a touch may have. A number that
-- is odd leaves out the left button of the last row.
local rows={
  one={[2]={48,96},[3]={24,72,120},[4]={0,48,96,144}},
  two={[5]={24,72,120},[6]={24,72,120},[7]={0,48,96,144},[8]={0,48,96,144}}}
local hits={
  [2]={{50,92},{99,140}},[3]={{27,68},{74,115},{123,164}},[4]={{2,43},{52,92},{99,140},{148,188}},
  [5]={{25,68},{75,115},{123,163}},[7]={{3,44},{51,91},{100,139},{147,188}}}
hits[6],hits[8]=hits[5],hits[7]

-- The column, or nil if all are in one, and the row of a button from 1.
local function cell(count,i)
  if count<=4 then return nil,i end
  if i==count and count%2==1 then return 1,(count+1)/2 end
  return (i-1)%2,math.floor((i+1)/2)
end

local neighbor={}
-- An odd list's last button is alone, and has no way to the side.
function neighbor.up(count,i)
  if count<=4 then return i-1 end
  if i==2 and count%2==0 then return 1 end
  return i==count and count%2==1 and i-1 or i-2
end
function neighbor.down(count,i)
  if count<=4 then return i+1 end
  -- From the left of the row above, too.
  return i+2>count and i<count and count%2==1 and count or i+2
end
function neighbor.left(count,i) return count>4 and i%2==0 and i-1 or i end
function neighbor.right(count,i) return count>4 and i%2==1 and i<count and i+1 or i end

-- Whether the list that is open has buttons, and whether they ask for YES or NO.
function Choices.list(game)
  return game.dualScreen and game.list and game.list.items.buttons and #game.list.items<=8 and #game.list.items>1
end
local function asks(game)
  return game.dualScreen and game.prompt and game.events and game.events.thread
    and not game.pages[1] and not game:isPrinting()
end

-- A script puts the field's menu away before it asks, and brings it back later.
-- What is still to be read comes first.
function Choices.hide(game,away,later)
  game.menuAway=away and game.events and game.events.thread or nil
  game.awayLater=away and later or nil
end
function Choices.shown(game)
  return Choices.list(game) or asks(game)
    or game.dualScreen and game.menuAway and not game.awayLater and game.events and game.events.thread==game.menuAway
end

-- What a button says, with its marks: a place to go on from, and the middle.
function Choices.label(game,bank,id,values)
  local marks={}
  local text=game.dialogue:message(bank,id,values,marks)
  return {text=text or "",align=marks.align}
end

local function press(game,i)
  game:effect(Sound.select)
  local list=Choices.list(game) and game.list
  if list then list.cursor=i else game.no=i==2 end
  game.pressing={list=list or nil,tick=0,at=i}
end

local function finish(game)
  local list=game.pressing.list
  game.pressing=nil
  if list then
    if game.list~=list then return end
    game.list=nil
    return list.done(list.items[list.cursor].value)
  end
  if not game.prompt then return end
  local after,yes=game.after,not game.no
  game.dialog,game.after,game.pages,game.prompt=nil,nil,nil,nil
  if after then after(yes) end
end

function Choices.update(game,dt)
  local pressing=game.pressing
  if not pressing then return end
  pressing.tick=pressing.tick+dt*Movement.rate
  if pressing.tick>=blink then finish(game) end
end

-- Whether a key was for the buttons.
function Choices.action(game,key)
  if game.pressing then return true end
  local list=Choices.list(game) and game.list
  if not list and not asks(game) then return end
  local count,at=list and #list.items or 2,list and list.cursor or game.no and 2 or 1
  if key=="z" then press(game,at)
  elseif key=="x" or key=="escape" then
    -- B takes the last one, as far as there is a way out.
    if not (list and list.must) then press(game,count) end
  elseif neighbor[key] then
    local to=neighbor[key](count,at)
    if to<1 or to>count or to==at then return true end
    if list then list.cursor=to else game.no=to==2 end
    game:effect(Sound.select)
  end
  return true
end

-- Whether a touch on the lower screen was for the buttons.
function Choices.pointer(game,x,y)
  if game.pressing then return true end
  local list=Choices.list(game) and game.list
  if not list and not asks(game) then return end
  local count=list and #list.items or 2
  for i=1,count do
    local column,row=cell(count,i)
    local line=hits[count][row]
    local left,right=column==1 and 131 or 3,column==0 and 123 or column==1 and 252 or 251
    if x>=left and x<=right and y>=line[1] and y<=line[2] then press(game,i) break end
  end
  return true
end

-- ------- drawing
local function load(game)
  local art=game.choiceArt
  if art then return art end
  local cart=game.cart
  local ink=Widgets.colors(cart,path,0)
  art={base=Art.screen(cart,path,1,9,0,{opaque=true}),panels={},font=Font.new(cart,4),
    ink={color=ink[66],shadow=ink[65]}, -- palette 4
    -- The outline of a button in two columns, and of one over the whole width.
    [0]=Art.cell(cart,path,12,13,0,11),[1]=Art.cell(cart,path,12,13,1,11)}
  game.choiceArt=art
  return art
end

-- "\1" and a byte stand for a place in the window, in pixels.
local function write(art,label,left,top,width)
  local y=top
  for line in (label.text.."\n"):gmatch("(.-)\n") do
    local x=label.align=="center" and math.floor((width-art.font:width(line))/2) or 0
    local head,to,rest=line:match("^(.-)\1(.)(.*)$")
    art.font:draw(head or line,left+x,y,art.ink)
    if head then art.font:draw(rest,left+to:byte(),y,art.ink) end
    y=y+16
  end
end

function Choices.draw(game)
  local g,art=love.graphics,load(game)
  g.setColor(1,1,1)
  g.draw(art.base)
  local list=Choices.list(game) and game.list
  if not list and not asks(game) then return end
  local count=list and #list.items or 2
  local file=list and count or 10
  art.panels[file]=art.panels[file] or Art.screen(game.cart,path,1,file,0)
  g.draw(art.panels[file])
  local lines=rows[count>4 and "two" or "one"][count]
  for i=1,count do
    local column,row=cell(count,i)
    if list then
      write(art,list.items[i].button,column==1 and 144 or 16,lines[row]+(column and 8 or 16),
        column and (count==5 and 104 or 96) or 224)
    else
      art.words=art.words or {Choices.label(game,191,46),Choices.label(game,191,47)}
      write(art,art.words[i],96,lines[row]+16,64)
    end
  end
  local pressing=game.pressing
  if pressing and math.floor(pressing.tick/4)%2==0 then return end
  local column,row=cell(count,list and list.cursor or game.no and 2 or 1)
  g.setColor(1,1,1)
  art[column and 0 or 1](column and 64+128*column or 128,lines[row]+24)
end

return Choices
