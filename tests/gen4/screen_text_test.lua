-- luajit tests/gen4/screen_text_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local bit=require("bit")
local T=require("tests.harness").suite("HeartGold screen text")
local colors,drawn
local g=setmetatable({getColor=function() return 1,1,1,1 end,setColor=function(c) colors=c end,
  draw=function(_,id) if drawn then drawn[#drawn+1]={id,colors} end end},{__index=function() return function() end end})
love={graphics=g}
local Dialogue=require("src.core.game4.Dialogue")
local Font=require("src.core.game4.Font")
local Shading=require("src.core.game4.field.Shading")
local Menu=require("src.core.game4.FieldMenu")
local Script=require("src.core.game4.field.Script")
local LinkList=require("src.core.game4.field.LinkList")
local Title=require("src.core.game4.Title")
local Input=require("src.core.Input")
Input.isDown=function() return false end

for setting,rate in pairs({[0]=7.5,15,60}) do
  local list=setmetatable({text=("a"):rep(100),shown=0,game={player={settings={setting}}}},LinkList)
  list:update(1)
  T.eq(list.shown,rate,"letters a second at text speed "..setting)
end

local function bank(codes)
  local function u16(v) return string.char(v%256,math.floor(v/256)%256) end
  local tag=765%65536
  local function u32(v) return u16(bit.bxor(v,tag))..u16(tag) end
  local out={u16(1),u16(1),u32(12),u32(#codes)}
  for i,c in ipairs(codes) do out[#out+1]=u16(bit.bxor(c,(596947+(i-1)*18749)%65536)) end
  return table.concat(out)
end
local a=0x145
local function reader(codes)
  local data=bank(codes)
  return Dialogue.new({member=function() return data end})
end
local yesNo={a,0xfffe,0x200,1,0,0xffff}
local layout={plain=true}
T.eq(reader(yesNo):message(1,0,{},layout),"a","a focus mark is no letter")
T.eq(layout.focus,true,"the message asks for the marks")
layout={plain=true}
reader({a,0xffff}):message(1,0,{},layout)
T.eq(layout.focus,nil,"no marks without the code")
local red={0xfffe,0xff00,1,1,a,0xfffe,0xff00,1,0,a,0xffff}
T.eq(reader(red):message(1,0,{},{inks=true}),"\0041a\0040a","colors are kept for a text with inks")
T.eq(reader(red):message(1,0,{},true),"aa","and dropped for others")
local function color(n) return 0xfffe,0xff00,1,n end
local function codes(...) return {...} end
local named=codes(0xfffe,0xff00,1,2,0xfffe,0x108,1,0,0xfffe,0xff00,1,0,a,0xffff)
local raw={plain=true,inks="raw"}
T.eq(reader(named):message(1,0,{"\0042i\0040n"},raw),"\0042\0042i\0040n\0040a","a name in a colored text keeps its own colors")
T.eq(reader(named):message(1,0,{"\0042i\0040n"},true),"ina","and loses them in a plain one")
T.eq(reader(codes(0xfffe,0xff00,1,101,0xfffe,0xff00,1,255,a,0xffff)):message(1,0,{},raw),"\4b\4sa","the codes that keep a color")
T.eq(Dialogue.settle("\0042\0042i\0040n\0040a"),"\0042i\0040na","a color is set once")
T.eq(Dialogue.settle("a\4b\4sb\4sc"),"a\0041b\0040c","a kept color comes back")
T.eq(Dialogue.settle("a\4sb\0040"),"ab","with none kept the color stays")
T.eq(Font.cut("a\0042é\0040b",3),"a\0042é\0040","a printed part counts letters, not colors")
T.eq(Font.cut("a\0042é\0040b",2),"a\0042","and never half a letter")

local Game4=require("src.core.Game4")
local lined=setmetatable({hud={font={wrap=function(_,line) return {line} end}}},Game4)
Game4.say(lined,"a \0042b\nc\rd\0040e")
T.eq(lined.dialog,"a \0042b\n\0042c","the next line goes on in the color")
T.eq(lined.pages[1],"\0042d\0040e","so does the next page")
lined.textTime=5
T.eq(lined:isPrinting(),false,"a color takes no time to print")
local talk=setmetatable({marks=true,hud={font={wrap=function(_,line) return {line} end}}},Game4)
Game4.say(talk,"One\r")
T.eq(talk.more,true,"a text that waits at its end has an arrow")
T.eq(talk.marks,nil,"the last text's marks are gone")
Game4.say(talk,"One\rTwo")
T.eq(talk.more,false,"one that only stops has none")

local function printed(game) return Font.cut(game.dialog,math.floor(game.textTime)) end
local function nextPage(game) game.textTime=math.huge;game:advance("z") end
local scroll=setmetatable({hud=talk.hud},Game4)
Game4.say(scroll,"One\nTw\0042o\fThree\fFour\rFive\nSix")
T.eq(printed(scroll),"","a message starts empty")
nextPage(scroll)
T.eq(scroll.dialog,"Tw\0042o\n\0042Three","a scroll keeps the lower line")
T.eq(Font.plain(printed(scroll)),"Two\n","and doesn't print it again")
T.eq(scroll:isPrinting(),true,"only the new line is printed")
nextPage(scroll)
T.eq(Font.plain(printed(scroll)),"Three\n","nor does a second scroll")
nextPage(scroll)
T.eq(Font.plain(printed(scroll)),"","a new page starts empty")
nextPage(scroll)
T.eq(scroll.dialog,nil,"the message ends")
Game4.say(scroll,"Seven")
T.eq(printed(scroll),"","and the next one starts empty")

local Intro=require("src.core.game4.field.Intro")
local oak=setmetatable({title={mode="tutorial",index=3},game={time=0,hud=talk.hud,audio={play=function() end},
  effect=function() end,dialogue={message=function() return "One\nTwo\fThree\rFour" end}}},Intro)
oak:action("z")
T.eq(oak.line:sub(1,oak.shown),"","Oak's speech starts empty")
oak.shown=#oak.line
oak:action("z")
T.eq(oak.line,"Two\nThree","his speech scrolls too")
T.eq(oak.line:sub(1,oak.shown),"Two\n","without printing the line again")
oak.shown=#oak.line
oak:action("z")
T.eq(oak.line,"Four","then a new page")
T.eq(oak.shown,0,"which starts empty")

local thin="\226\128\137"
T.eq(reader({0x1e2,a,0xffff}):message(1,0,{},true),thin.."a","a figure's blank is kept")
local glyphs={0x1de,0x1e2}
local spaces=setmetatable({atlas={},quads=setmetatable({},{__index=function() return {} end}),
  widths=0,r={u8=function(id) return id==glyphs[1]-1 and 4 or id==glyphs[2]-1 and 6 or 5 end}},Font)
T.eq(spaces:width(thin)-spaces:width(" "),2,"and is wider than a space")

local Hud=require("src.core.game4.Hud")
local spots={}
local hud=setmetatable({frame=function() return function() end end,font={wrap=function(_,line) return {line} end,
  draw=function(_,line,x,y) spots[#spots+1]=line.." "..x.." "..y end}},Hud)
hud:message("talk")
hud:message("sample",0,4)
T.same(spots,{"talk 16 152","sample 20 152"},"the window sample starts 4 pixels in")

local prints={}
require("src.core.game4.dex.Entry").measures({data={},message=function(_,id) return id end},
  {print=function(_,...) prints[#prints+1]={...} end,text={message=function(_,id) return id end}},1)
T.same(prints[3],{815,188,88,18,1,2,1},"height")
T.same(prints[4],{813,188,104,18,1,2,1},"weight, in the same column and colors")

local font=setmetatable({atlas={},quads=setmetatable({},{__index=function() return {"ink","shadow"} end}),
  widths=0,r={u8=function() return 5 end}},Font)
T.eq(font:width("\0041a\0040a"),10,"a color has no width")
drawn={}
font:draw("\0041a\na\0040a",0,0,{color="c1",shadow="c2",inks={"c1","c2","c3","c4"}})
local seen={}
for _,d in ipairs(drawn) do seen[#seen+1]=d[1].." "..d[2] end
T.same(seen,{"shadow c4","ink c3","shadow c4","shadow c2","ink c3","ink c1"},"a color lasts over a line's end")
drawn=nil

local sent={}
local entry={lights={},diffuse={},ambient={},specular={},emission={}}
for i=1,4 do entry.lights[i]={dir={},color={}} end
local bind=Shading.bind({send=function(_,name,...) sent[name]={...} end},entry,1,false)
bind({lights=4})
T.same(sent.lightOn,{0,0,1,0},"window glass takes the third light alone")
bind({lights=9})
T.same(sent.lightOn,{1,0,0,1},"two lights")

local heard=0
local function menu()
  local self=setmetatable({icons={[3]={},[5]={}},cursor=3,time=0},Menu)
  local game={dualScreen=true,menu=self,player={shoes=true},effect=function() heard=heard+1 end}
  return self,game
end
local m,game=menu()
local acted
m.action=function(_,_,key) acted=key end
m:pointer(game,200,160)
T.eq(acted,nil,"no A button beside the open menu")
m:pointer(game,200,100)
T.eq(game.player.run,nil,"no shoes button either")
m:pointer(game,80,4)
T.eq(acted,"x","its heading closes it")
m,game=menu()
m:move(game,"right")
T.eq(game.lastSelection,5,"the menu remembers every move")

local player={flags={},vars={}}
game={player=player,cart={},lastSelection=5,events={thread=true}}
local script=Script.new(game)
script:flag(0x11B,true)
T.eq(game.events.menuGranted,true,"a new icon lights the menu")
T.eq(game.lastSelection,nil,"and the cursor starts over")
game.events.menuGranted=nil
script:flag(0x11B,true)
T.eq(game.events.menuGranted,nil,"an old one does not")

local texts={}
local function draw(save)
  texts={}
  local white={}
  local function noop() end
  local title=setmetatable({mode="menu",index=1,since=0,save=save,labels={"","","","",""},
    menu={window=noop,arrows={noop,noop},male=white,female=white},
    fields=nil,font={width=function() return 0 end,draw=function(_,text) texts[#texts+1]=text end}},Title)
  title.fields={"PLAYER","TIME","BADGES","DEX"}
  title:draw({time=0,screen=noop})
end
draw({name="A",badges=2,playtime=3660,caught={}})
T.same(texts,{"","","","PLAYER","A","TIME","1:01","BADGES","2"},"no Pokédex row before there is one")
draw({name="A",badges=2,dex=true,caught={["1"]=true}})
T.same({texts[#texts-1],texts[#texts]},{"DEX","1"},"it is the last row")
T.finish()
