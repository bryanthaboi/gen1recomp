-- The INFO page, overlay 208 0x021bea04, and its panel, overlay 206.
local Species = require("src.core.game5.Species")
local Art=require("src.core.game4.UiArt")
local Binary=require("src.import.gen5.Binary")
local Records=require("src.core.game5.menu.Records")
local Info={}
local path="a/1/5/9"
local floor=math.floor
local TURN=0x54a

local function rgb(r,g,b) return {r/255,g/255,b/255} end
local ink={color=rgb(90,82,82),shadow=rgb(165,165,173)}
local light={color=rgb(255,255,255),shadow=ink.shadow}

-- The buttons in order, the bit of each in the save, its place in the text
-- banks 0x021bc1c4, its words 0x021bc184 and its type names 0x021bc128.
local languages={
  {bit=0,cell=9,x=2,bank=4,height=201,weight=208,types=21},
  {bit=2,cell=11,x=17,bank=1,height=196,weight=203,types=18},
  {bit=4,cell=13,x=38,bank=2,height=197,weight=204,types=19},
  {bit=3,cell=15,x=59,bank=3,height=198,weight=205,types=20},
  {bit=5,cell=17,x=80,bank=6,height=199,weight=206,types=23},
  {bit=6,cell=19,x=101,bank=5,height=200,weight=207,types=22},
}
Info.languages=languages
local buttonY=91

local function known(g,id,language)
  local mask=(g.player.dexLanguages or {})[tostring(id)] or 0
  return Records.caught(g.player)[id]~=nil and floor(mask/2^language.bit)%2==1
end

local function current(s) return s.list[s.index] end

function Info.enter(g,s,fresh)
  if fresh or s.language and not known(g,current(s),languages[s.language]) then s.language=nil end
end

local function choose(g,s,i)
  if s.language==i then return end
  s.language=i
  g.audio:effect(TURN)
end

-- 0x021bf088
function Info.press(g,s,key)
  if key~="a" and key~="l" and key~="r" then return end
  local by=key=="l" and s.language and -1 or 1
  local at=s.language or 0
  for _=1,6 do
    at=(at-1+by)%6+1
    if known(g,current(s),languages[at]) then choose(g,s,at) break end
  end
  return true
end

function Info.tap(g,s,x,y)
  if y<buttonY or y>=buttonY+16 then return end
  for i,language in ipairs(languages) do
    local width=i==1 and 16 or 19
    if x>=language.x and x<language.x+width and known(g,current(s),language) then
      choose(g,s,i)
      return true
    end
  end
end

-- The shape of a Pokémon can change its height, weight and types. The chain
-- of a/0/9/8 leads from a species to the text of each form.
local function metric(g,id,form)
  if form==0 or id>Species.LAST then return id end
  g.dexForms=g.dexForms or Binary.reader(Art.member(g.cart,"a/0/9/8",0))
  local at=id
  for _=1,form do
    at=g.dexForms.u16(2*at)
    if at==0 then return id end
  end
  return at
end
Info.metric=metric

function Info.shown(g,id)
  local p,key=g.player,tostring(id)
  local own=p.dexShown and p.dexShown[key]
  if own then return own.form,own.look end
  local looks=p.seenLooks and p.seenLooks[key]
  local mask=p.seenForms and p.seenForms[key] or 1
  local form=0
  while mask>0 and floor(mask/2^form)%2==0 do form=form+1 end
  if looks then
    for _,look in ipairs({1,2,4,8}) do if floor(looks/look)%2==1 then return form,look end end
  end
  return form,g.battle.data:personal(id).genderRatio==254 and 2 or 1
end

function Info.mon(g,id,form,look)
  if not form then form,look=Info.shown(g,id) end
  return {id=id,form=form,gender=(look==2 or look==8) and 1 or 0,shiny=look>2}
end

-- Bit 6 of byte 33 keeps a Pokémon from being mirrored.
function Info.mirrored(g,id)
  return floor(Binary.reader(g.cart:member("a/0/1/6",id)).u8(33)/64)%2==0
end

function Info.sprite(g,mon,x,y)
  local lg=love.graphics
  lg.push()
  lg.translate(x,y)
  if Info.mirrored(g,mon.id) then lg.scale(-1,1) end
  g.battle:still(mon,0,0)
  lg.pop()
end

-- 0x021bc150
local typeAt={[0]={0,0},{2,1},{2,0},{3,0},{1,2},{1,1},{2,3},{2,2},{3,2},{0,1},{0,2},{0,3},{1,0},{3,1},{1,3},{4,0},{3,3}}
local typeBank={[0]=0,0,1,1,0,0,2,1,0,0,1,2,0,1,1,2,0}

local function kind(g,a,language,id,x,y)
  if not language then return a.cell("a/0/8/3",34+id,61,0,33,x,y,typeBank[id]) end
  local at=typeAt[id]
  local image=a.image("type"..language.types..":"..id,function()
    return Art.tiles(g.cart,path,language.types,Art.member(g.cart,"a/0/8/3",33),32,10,{palette=typeBank[id]})
  end)
  local quad=a.image("quad"..id,function() return love.graphics.newQuad(at[2]*32,at[1]*16,32,16,256,80) end)
  love.graphics.draw(image,quad,x-16,y-8)
end

-- 0x021bafc4 puts the ball in the frame of whatever has been caught.
local function ball(g,a,y)
  local image=a.image("frame",function() return Art.tiles(g.cart,path,25,9,32,8,{palette=0}) end)
  local quad=a.image("ball",function() return love.graphics.newQuad(8,0,32,24,256,64) end)
  love.graphics.draw(image,quad,96,y+32)
end

function Info.panel(g,a,id,y,language)
  local text,p=g.text,g.player
  local caught=Records.caught(p)[id]
  local form,look=Info.shown(g,id)
  local put=require("src.core.game5.menu.DexDetail").put
  a.screen(25,40,9,0,y)
  if caught then ball(g,a,y) end
  local number=Species.national(id)
  if not p.nationalDex then number=Species.unova(g.cart,id) end
  local bank=language and language.bank
  number=number==999 and text:get(234,194) or ("%03d"):format(number)
  -- 0x021bacb0 writes the number in wide digits in Japanese.
  if bank==4 then number=number:gsub("%d",function(n) return "\239\188"..string.char(144+n) end) end
  put(g,number,136,y+37,ink)
  put(g,language and text:get(253+bank,id) or text:get(70,id),176,y+37,ink)
  put(g,text:get(language and 261+bank or 260,caught and id or 0),188,y+54,ink,"center")
  put(g,text:get(234,language and language.height or 10),144,y+100,ink)
  put(g,text:get(234,language and language.weight or 11),144,y+116,ink)
  local at=caught and metric(g,id,form) or 0
  put(g,text:get(language and 246+bank or 245,at),144+(language and (bank==4 and 93 or 94) or 101),y+100,ink,"right")
  put(g,text:get(language and 269+bank or 268,at),144+(language and 100 or 102),y+116,ink,"right")
  put(g,text:get(language and 237+bank or 236,caught and id or 0),20,y+141,light)
  love.graphics.setColor(1,1,1)
  if caught then
    local species=g.battle.data:personal(id,form)
    kind(g,a,language,species.kind,168,y+84)
    if species.secondary~=species.kind then kind(g,a,language,species.secondary,208,y+84) end
    local own=id==487 and form==1 and 0 or id==492 and form==1 and 1
    a.cell(own and "a/2/3/3" or "a/1/6/7",own or Species.base(id)+5,2,0,0,120,y+88,nil,4)
  end
  Info.sprite(g,Info.mon(g,id,form,look),50,y+72)
end

function Info.ground(g,s,a,upper)
  if upper and not Info.reading(g,s) then return a.wall(0) end
  a.slide(a.image("ground",function() return Art.screen(g.cart,path,25,31,9,{height=256}) end),upper and 0 or -24)
end

function Info.reading(g,s) return g.dualScreen and s.language~=nil end

function Info.draw(g,s,a,upper)
  local id=current(s)
  local chosen=s.language and languages[s.language]
  if upper then
    if chosen then Info.panel(g,a,id,0,chosen) end
    return
  end
  Info.panel(g,a,id,-24,not g.dualScreen and chosen or nil)
  for i,language in ipairs(languages) do
    if known(g,id,language) then a.button(language.cell,language.x,buttonY,s.language==i) end
  end
end

return Info
