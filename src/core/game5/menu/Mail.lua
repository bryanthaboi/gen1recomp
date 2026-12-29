-- Mail from the Bag, a Pokémon that holds a letter, and the PC's Mailbox.
-- Overlay 136, text banks 59, 60, 157 and 314.
local Inventory=require("src.core.game5.Inventory")
local Mail=require("src.core.game5.Mail")
local Letter=require("src.core.game5.menu.Letter")
local Computer=require("src.core.game5.field.Computer")
local Mailbox={}
local floor=math.floor
local READ,ERASE,GIVE,CANCEL=1,2,3,4
local rows,page=5,10

local function choose(g,title,list) return require("src.core.game5.menu.Services").choose(g,title,list) end
local function name(g,mon) return g.battle:label(mon) end
local function say(g,id,...) return g:say(Inventory.say(g.battle.data,id,...)) end
local function plain(g,id) return (g.text:get(157,id):gsub("\n"," ")) end

-- A letter is written before the Pokémon takes it.
function Mailbox.give(g,mon,item)
  if not mon or mon.egg then return end
  if Mail.is(mon.item) then return say(g,57) end
  local p,label=g.player,g.text:get(54,item)
  local old=mon.item~=0 and mon.item or nil
  if old then
    local text=Inventory.say(g.battle.data,58,name(g,mon),g.text:get(54,old))
    local first,question=text:match("^(.-)\f(.*)$")
    if first then g:say(first) end
    if not g:ask(question or text) then return end
  end
  local letter=Letter.compose(g,item)
  if not letter then return end
  if Inventory.count(p,item)==0 then return end
  if old then
    local ok,reason=Inventory.add(p,old)
    if not ok then return g:say(reason) end
  end
  Inventory.remove(p,item)
  Mail.give(mon,letter)
  return say(g,86,name(g,mon),label)
end

local function pick(g,switchPage)
  g.usingPotion,g.mode,g.cursor=true,"party",1
  local index=coroutine.yield()
  if switchPage then switchPage(g) end
  g.usingPotion=nil
  return index and g.player.party[index]
end

function Mailbox.check(g,item) return Letter.read(g,Mail.new(g.player,item),true) end

function Mailbox.hand(g,item,switchPage)
  if #g.player.party==0 then return end
  local mon=pick(g,switchPage)
  if mon then return Mailbox.give(g,mon,item) end
end

function Mailbox.use(g,item,switchPage)
  while true do
    local action=choose(g,g.text:get(54,item),{g.text:get(3,16),g.text:get(59,7),g.text:get(59,8)})
    if action==1 then Mailbox.check(g,item)
    elseif action==2 then return Mailbox.hand(g,item,switchPage)
    else return end
  end
end

-- The rows for a Pokémon with a letter.
function Mailbox.held(g,mon)
  local p=g.player
  while true do
    local action=choose(g,name(g,mon),{g.text:get(157,112),g.text:get(157,113),g.text:get(59,8)})
    if action==1 then Letter.read(g,Mail.held(mon))
    elseif action==2 then
      if g:ask(plain(g,23)) then
        return say(g,Mail.store(p,mon) and 26 or 30)
      end
      if not g:ask(plain(g,27),true) then return end
      if Mail.remove(p,mon) then return say(g,31) end
      return g:say(g.text:get(10,13))
    else return end
  end
end

-- The Mailbox screen: ten letters to a page, in two columns.
Mailbox.quiet=true
local dark={color={0.3,0.3,0.3},shadow={0.7,0.7,0.7}}
local common="a/0/8/3"
local NEXT,BACK=0x54d,0x551

local function art(g,s)
  local Art=require("src.core.game4.UiArt")
  local cart,path=g.cart,Mail.art
  s.art={slots=Art.screen(cart,path,0x26,0x25,0x27,{opaque=true}),
    letter=Art.screen(cart,path,0x26,0x28,0x27),panel=Art.screen(cart,path,0x2a,0x29,0x2b,{opaque=true}),icons={}}
  -- The outline fades through its four colors.
  for i=1,4 do s.art[i]=Art.cell(cart,path,0x2c,0x2d,7+i,0x2f) end
  for _,i in ipairs({0,1,4,5}) do s.art.icons[i]=Art.cell(cart,common,20,21,i,19) end
  return s.art
end

function Mailbox.release(s)
  for _,key in ipairs({"slots","letter","panel"}) do if s.art then s.art[key]:release() end end
  if s.sheet then Letter.release(s.sheet) end
  s.art,s.sheet=nil,nil
end

local function box(i) return (i-1)%2*128+8,floor((i-1)/2)*32 end
local function list(g) return g.player.mailbox or {} end
local function pages(g) return math.max(1,math.ceil(#list(g)/page)) end
local function first(s) return floor((s.index-1)/page)*page end

local function entry(g,a,letter,x,y)
  love.graphics.setColor(1,1,1)
  love.graphics.draw(a.letter,x,y)
  local color=letter.gender=="girl" and {208/255,64/255,72/255} or {0,184/255,248/255}
  g.font:draw(letter.author,x+32,y+8,{color=color,shadow=false})
end

-- A step shows its line and then its answers.
local steps={menu={9,{5,6,7,8}},erase={10,{15,16}},erased={11},hold={12,{15,16}},bagged={13},full={14}}

local function show(g,s,step)
  s.step,s.choice,s.since=step,1,g.time
  s.text=step and steps[step] and g.text:get(59,steps[step][1])
    :gsub("{0100:0}",function() return s.letter.author end) or nil
end

-- Half a letter of the line for each tick.
local function typed(g,s)
  if not s.text then return end
  local out,left={},math.max(0,floor((g.time-s.since)*30+1e-6))
  for char in s.text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    if left<=0 then return table.concat(out),false end
    out[#out+1],left=char,left-1
  end
  return s.text,true
end

function Mailbox.draw(g)
  local s=g.service
  local a=s.art or art(g,s)
  local lg=love.graphics
  local letters=list(g)
  if s.step=="read" and not g.dualScreen then return Letter.paper(g,s.sheet) end
  lg.setColor(1,1,1)
  lg.draw(a.slots)
  for i=1,page do
    local letter=letters[first(s)+i]
    if letter then entry(g,a,letter,box(i)) end
  end
  lg.setColor(1,1,1)
  local at=first(s)
  if at+page<#letters then a.icons[5](32,168) end
  if at>0 then a.icons[4](8,168) end
  a.icons[0](188,168)
  a.icons[1](224,168)
  if not s.step then
    local x,y=box(s.index-at)
    return a[({1,2,3,4,3,2})[floor(g.time*60/8)%6+1]](x+56,y+16)
  end
  lg.setColor(0,0,0,0.5)
  lg.rectangle("fill",0,0,256,192)
  if s.letter then entry(g,a,s.letter,32,56) end
  lg.setColor(1,1,1)
  if s.step=="read" then return a.icons[1](224,168) end
  require("src.core.game5.View").frame(g,8,0,232,48)
  local text,over=typed(g,s)
  g.font:draw(text,16,8,dark)
  local answers=steps[s.step][2]
  if not over or not answers then return end
  for i,id in ipairs(answers) do
    if s.step=="menu" then g.options.buttons:draw(g.text:get(59,id),160,72+24*i,96,s.choice==i,i==CANCEL)
    else g.options.buttons:draw(g.text:get(59,id),168,40+24*i,80,s.choice==i) end
  end
end

function Mailbox.upper(g)
  local s=g.service
  local a=s.art or art(g,s)
  if s.step=="read" then return Letter.paper(g,s.sheet) end
  love.graphics.setColor(1,1,1)
  love.graphics.draw(a.panel)
  g.font:draw(g.text:get(59,0),60,8,{color=dark.color,shadow=dark.shadow,align="center"})
end

local function move(g,s,key)
  local at=s.index-first(s)
  local column,row=(at-1)%2,floor((at-1)/2)
  local to
  if key=="up" and row>0 then to=s.index-2
  elseif key=="down" and row<rows-1 then to=s.index+2
  elseif key=="left" then to=column==1 and s.index-1 or first(s)>0 and s.index-page
  elseif key=="right" then to=column==0 and s.index+1 or first(s)+page<#list(g) and s.index+page end
  if not to then return end
  s.index=to
  g.audio:effect(0x548)
end

local function answer(g,s,choice)
  local step=s.step
  if step=="menu" then
    if choice==READ then
      s.sheet={letter=s.letter,since=g.time}
      return show(g,s,"read")
    elseif choice==ERASE then return show(g,s,"erase")
    elseif choice==GIVE then return g:resume("give") end
  elseif step=="erase" and choice==1 then
    table.remove(g.player.mailbox,s.index)
    s.item,s.letter=Mail.item(s.letter),nil
    return show(g,s,"erased")
  elseif step=="hold" then
    if choice==1 then return g:resume("write") end
    return Mailbox.keep(g,s)
  end
  s.letter=nil
  show(g,s)
end

-- The blank Mail goes to the Bag if there is room.
function Mailbox.keep(g,s)
  local fits=Inventory.add(g.player,s.item)
  s.item=nil
  show(g,s,fits and "bagged" or "full")
end

local function step(g,s,key)
  if s.step=="read" then
    if key~="a" and key~="b" then return end
    g.audio:effect(BACK)
    Letter.release(s.sheet)
    s.sheet,s.letter=nil,nil
    return show(g,s)
  end
  local _,over=typed(g,s)
  if not over then
    if key=="a" or key=="b" then s.since=-math.huge end
    return
  end
  local answers=steps[s.step][2]
  if not answers then
    if key=="a" or key=="b" then show(g,s,s.step=="erased" and "hold" or nil) end
  elseif key=="up" or key=="down" then
    s.choice=(s.choice-1+(key=="up" and -1 or 1))%#answers+1
    g.audio:effect(0x548)
  elseif key=="a" or key=="b" then
    local choice=key=="a" and s.choice or #answers
    g.audio:effect(choice==#answers and BACK or NEXT)
    return answer(g,s,choice)
  end
end

function Mailbox.press(g,key)
  local s=g.service
  if s.step then return step(g,s,key) end
  if key=="b" or key=="start" then
    g.audio:effect(BACK)
    return g:resume(key=="start" and "leave" or nil)
  elseif key=="a" then
    s.letter=list(g)[s.index]
    if not s.letter then return end
    g.audio:effect(NEXT)
    return show(g,s,"menu")
  end
  return move(g,s,key)
end

function Mailbox.tap(g,x,y)
  local s=g.service
  if s.step then
    local answers=steps[s.step] and steps[s.step][2]
    local _,over=typed(g,s)
    if not answers or not over then return Mailbox.press(g,"a") end
    local at=floor((y-(s.step=="menu" and 72 or 40))/24)
    if x<160 or not answers[at] then return end
    s.choice=at
    return Mailbox.press(g,"a")
  end
  if y>=168 then
    if x>=224 then return Mailbox.press(g,"b") end
    if x>=184 then return Mailbox.press(g,"start") end
    local to=x<32 and s.index-page or x<64 and s.index+page
    if to and to>=1 and floor((to-1)/page)*page<math.max(1,#list(g)) then
      s.index=to
      g.audio:effect(0x548)
    end
    return
  end
  if y>=160 then return end
  s.index=first(s)+floor(y/32)*2+(x>=128 and 1 or 0)+1
  return Mailbox.press(g,"a")
end

-- Returns "leave" when the player turns the PC off from here.
function Mailbox.open(g)
  local p=g.player
  if Mail.missing(g) then return end
  local s={index=1}
  while true do
    local action=require("src.core.game5.menu.Services").open(g,Mailbox,s)
    if action~="give" and action~="write" then return action end
    local letter,item=s.letter,s.item
    s.letter,s.item=nil,nil
    show(g,s)
    local mon=pick(g)
    if action=="write" then
      if mon and not mon.egg then
        Inventory.add(p,item)
        Mailbox.give(g,mon,item)
      else
        s.item=item
        Mailbox.keep(g,s)
      end
    elseif mon and not mon.egg then
      if mon.item and mon.item~=0 then say(g,99)
      else
        table.remove(p.mailbox,s.index)
        Mail.give(mon,letter)
        say(g,98)
      end
    end
    s.index=math.min(s.index,pages(g)*page)
  end
end

-- Common member 868 and bank 314.
local function line(g,id) return (g.text:get(314,id,true):gsub("{be01:0}",""):gsub("{0100:0}",function() return g.player.name end)) end

local function tell(g,id)
  g.speaker="system"
  g:say(line(g,id))
  g.speaker=nil
end

-- Each row has a label, and the line that explains it.
local function menu(g,prompt,options,at)
  local labels,about={},{}
  for i,row in ipairs(options) do labels[i],about[i]=line(g,row[1]),row[2] and line(g,row[2]) end
  local index=require("src.core.game5.menu.Services").choose(g,line(g,prompt),labels,at,{about=about})
  return index and options[index][1],index
end

local modes={[14]="deposit",[15]="withdraw",[16]="move",[19]="battle",[17]="items"}

local function boxes(g)
  tell(g,13)
  local at
  while true do
    local choice,index=menu(g,7,{{14,20},{15,21},{16,22},{19,25},{17,23},{18,24}},at)
    if not modes[choice] then return index==false end
    at=index
    local Scenes=require("src.core.game5.Scenes")
    Scenes.cover(g,"field",12)
    Scenes.reveal(g,12)
    local result,screen=require("src.core.game5.menu.Boxes").open(g,modes[choice])
    g.service=screen
    Scenes.cover(g,"services",12)
    g.service=nil
    Scenes.reveal(g,12)
    if result=="close" then return true end
  end
end

local function help(g)
  tell(g,39)
  local Scenes=require("src.core.game5.Scenes")
  local Help=require("src.core.game5.menu.Help")
  Scenes.cover(g,"field",8)
  Scenes.reveal(g,8)
  local result,screen=Help.open(g)
  g.service=screen
  Scenes.cover(g,"services",8)
  g.service=nil
  Help.release(screen)
  Scenes.reveal(g,8)
  return result=="leave"
end

-- Returns true when the player leaves the PC.
local function records(g)
  local saved=(g.player.services or {}).postgame or {}
  tell(g,34)
  while true do
    local options={}
    if saved.firstClear then options[1]={31,35} end
    if saved.hallOfFame and #saved.hallOfFame>0 then options[#options+1]={32,36} end
    options[#options+1]={33,37}
    local choice=menu(g,40,options)
    if choice~=31 and choice~=32 then return false end
    local Scenes=require("src.core.game5.Scenes")
    local Fame=require("src.core.game5.menu.Fame")
    Scenes.cover(g,"field",8)
    Scenes.reveal(g,8)
    local result,screen=Fame.open(g,choice==31 and {saved.firstClear} or saved.hallOfFame,choice==31)
    g.service=screen
    Scenes.cover(g,"services",8)
    g.service=nil
    Fame.release(screen)
    Scenes.reveal(g,8)
    if result=="leave" then return true end
  end
end

local function front(g)
  local flags=g.player.flags or {}
  local options={{flags[0x96d] and 3 or 2},{4}}
  if flags[0x962] then options[#options+1]={5} end
  if flags[0x960] then options[#options+1]={6} end
  options[#options+1]={7}
  options[#options+1]={8}
  tell(g,0)
  while true do
    local own=menu(g,1,options)
    if own==2 or own==3 then
      g.audio:effect(0x55c)
      if boxes(g) then return true end
    elseif own==4 then
      g.audio:effect(0x55c)
      tell(g,26)
      while true do
        local choice=menu(g,40,{{27,29},{28,30}})
        if choice==27 and Mailbox.open(g)=="leave" then return true end
        if choice~=27 then break end
      end
    elseif own==5 then
      g.audio:effect(0x55c)
      tell(g,38)
      require("src.core.game5.Story").common(g,10382)
    elseif own==6 then
      g.audio:effect(0x55c)
      if records(g) then return true end
    elseif own==7 then
      g.audio:effect(0x55c)
      if help(g) then return true end
    else return false end
  end
end

function Mailbox.pc(g)
  Computer.on(g)
  Computer.off(g,front(g))
end

return Mailbox
