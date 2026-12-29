-- Mail from the Bag, a Pokémon that holds a letter, and the PC's Mailbox.
-- Overlay 136, text banks 59, 60, 157 and 314.
local Inventory=require("src.core.game5.Inventory")
local Mail=require("src.core.game5.Mail")
local Letter=require("src.core.game5.menu.Letter")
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

-- The Mailbox screen: ten letters to a page.
Mailbox.quiet=true

local function art(g,s)
  local Art=require("src.core.game4.UiArt")
  local cart,path=g.cart,Mail.art
  s.art={slots=Art.screen(cart,path,0x26,0x25,0x27,{opaque=true}),
    letter=Art.screen(cart,path,0x26,0x28,0x27),panel=Art.screen(cart,path,0x2a,0x29,0x2b,{opaque=true})}
  -- The outline fades through its four colors.
  for i=1,4 do s.art[i]=Art.cell(cart,path,0x2c,0x2d,7+i,0x2f) end
  return s.art
end

function Mailbox.release(s)
  for _,key in ipairs({"slots","letter","panel"}) do if s.art then s.art[key]:release() end end
  if s.sheet then Letter.release(s.sheet) end
  s.art,s.sheet=nil,nil
end

local function box(i) return floor((i-1)/rows)%2*128+8,(i-1)%rows*32 end
local function pages(g) return math.max(1,math.ceil(#(g.player.mailbox or {})/page)) end
local function first(s) return floor((s.index-1)/page)*page end

function Mailbox.draw(g)
  local s=g.service
  local a=s.art or art(g,s)
  local lg=love.graphics
  local list=g.player.mailbox or {}
  local white={color={1,1,1},shadow={0.35,0.35,0.35}}
  lg.setColor(1,1,1)
  lg.draw(a.slots)
  for i=1,page do
    local letter=list[first(s)+i]
    if letter then
      local x,y=box(i)
      lg.draw(a.letter,x,y)
      g.font:draw(letter.author,x+24,y+8,white)
    end
  end
  if list[s.index] then
    local x,y=box(s.index-first(s))
    a[({1,2,3,4,3,2})[floor(g.time*60/8)%6+1]](x+56,y+16)
  end
  local buttons=g.options.buttons
  if pages(g)>1 then
    buttons:draw("<",0,168,40,false)
    buttons:draw(">",120,168,40,false)
  end
  g.font:draw((floor(first(s)/page)+1).."/"..pages(g),80,174,{color={1,1,1},shadow=false,align="center"})
  buttons:draw(g.text:get(59,8),184,168,72,false,true)
  if not s.menu then return end
  lg.setColor(0,0,0,0.6)
  lg.rectangle("fill",0,0,256,192)
  require("src.core.game5.View").frame(g,0,0,256,48)
  local text=g.text:get(59,9):gsub("{0100:0}",function() return list[s.index].author end)
  g.font:draw(text,12,8,{color={0.3,0.3,0.3},shadow={0.7,0.7,0.7}})
  for i=READ,CANCEL do buttons:draw(g.text:get(59,4+i),168,72+24*i,88,s.menu==i,i==CANCEL) end
end

function Mailbox.upper(g)
  local s=g.service
  local a=s.art or art(g,s)
  local lg=love.graphics
  local letter=s.menu and (g.player.mailbox or {})[s.index]
  lg.setColor(1,1,1)
  if letter then
    if not s.sheet then s.sheet={letter=letter,since=g.time} end
    return Letter.paper(g,s.sheet)
  end
  lg.draw(a.panel)
  g.font:draw(g.text:get(59,0),12,8,{color={0.3,0.3,0.3},shadow={0.7,0.7,0.7}})
end

function Mailbox.press(g,key)
  local s=g.service
  local n=#(g.player.mailbox or {})
  local audio=g.audio
  if s.menu then
    if key=="up" or key=="down" then
      s.menu=(s.menu+(key=="up" and -2 or 0))%CANCEL+1
      return audio:effect(0x548)
    elseif key=="a" and s.menu~=CANCEL then
      audio:effect(0x54d)
      return g:resume(s.menu)
    elseif key=="a" or key=="b" then
      if s.sheet then Letter.release(s.sheet) end
      s.menu,s.sheet=nil,nil
      return audio:effect(0x551)
    end
    return
  end
  if key=="b" or key=="start" then
    audio:effect(0x551)
    return g:resume()
  elseif n==0 then return
  elseif key=="a" then
    s.menu=READ
    return audio:effect(0x54d)
  end
  local row,column=(s.index-1)%rows,floor((s.index-1)/rows)
  local to
  if key=="up" and row>0 then to=s.index-1
  elseif key=="down" and row<rows-1 then to=s.index+1
  elseif key=="left" and column>0 then to=s.index-rows
  elseif key=="right" and column*rows+rows<n then to=math.min(n,s.index+rows) end
  if to and to<=n then
    s.index=to
    return audio:effect(0x548)
  end
end

function Mailbox.tap(g,x,y)
  local s=g.service
  local n=#(g.player.mailbox or {})
  if s.menu then
    if x>=168 and y>=96 then
      s.menu=math.min(CANCEL,floor((y-72)/24))
      return Mailbox.press(g,"a")
    end
    return
  end
  if y>=168 then
    if x>=184 then return Mailbox.press(g,"b") end
    local to=x<40 and s.index-page or x>=120 and x<160 and s.index+page
    if to and to>=1 and first({index=to})<n then
      s.index=math.min(n,to)
      g.audio:effect(0x548)
    end
    return
  end
  local i=first(s)+(x>=128 and rows or 0)+floor(y/32)+1
  if y<160 and i<=n then
    s.index=i
    return Mailbox.press(g,"a")
  end
end

local function lines(text) return (text:gsub("\n"," ")) end

function Mailbox.open(g)
  local p=g.player
  if Mail.missing(g) then return end
  local index=1
  while true do
    local s={index=math.max(1,math.min(index,#(p.mailbox or {})))}
    local action=require("src.core.game5.menu.Services").open(g,Mailbox,s)
    if not action then return end
    index=s.index
    local letter=p.mailbox[index]
    if action==READ then Letter.read(g,letter)
    elseif action==ERASE then
      if g:ask(lines(g.text:get(59,10)),true) then
        table.remove(p.mailbox,index)
        g:say(g.text:get(59,Inventory.add(p,Mail.item(letter)) and 13 or 14))
      end
    elseif action==GIVE and g:ask(lines(g.text:get(59,12))) then
      local mon=pick(g)
      if mon and not mon.egg then
        if mon.item and mon.item~=0 then say(g,99)
        else
          table.remove(p.mailbox,index)
          Mail.give(mon,letter)
          say(g,98)
        end
      end
    end
  end
end

-- Bank 314: Someone's PC and the player's own.
local function line(g,id) return (g.text:get(314,id,true):gsub("{be01:0}",""):gsub("{0100:0}",function() return g.player.name end)) end

function Mailbox.pc(g)
  g:say(line(g,0))
  while true do
    local own=choose(g,line(g,1),{line(g,2),line(g,4),line(g,8)})
    if own==1 then require("src.core.game5.menu.Services").pc(g)
    elseif own==2 then
      g:say(line(g,26))
      while choose(g,line(g,4),{line(g,27),line(g,28)})==1 do Mailbox.open(g) end
    else return end
  end
end

return Mailbox
