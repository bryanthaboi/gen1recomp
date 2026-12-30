-- Capture the title's actual button bounds without a cartridge or GPU.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black title")
local View=require("src.core.game5.View")
local Opening=require("src.core.game5.Opening")
local Records=require("src.core.game5.menu.Records")
local opening=Opening.new()
T.check(not opening:resumeTitle(11,"a"),"A starts from the idle title")
T.check(not opening:resumeTitle(12,"down"),"directions do not stop the demo")
T.check(opening:resumeTitle(12,"start"),"Start exits the title tour")
T.check(not opening:resumeTitle(13,"start"),"the next press can open the menu")

local tick=1/60
local function skip(at)
  local opening=Opening.new()
  local heard=opening:skip(at*tick)
  if not opening.skipping then return heard end
  for i=0,120 do
    local to=opening:skipped((at+i)*tick)
    if to then return heard,i,math.floor(to*60+0.5) end
  end
end
local ending=math.floor(Opening.duration*60+0.5)
T.eq(skip(100),false,"the publisher card cannot be skipped")
T.eq(skip(300),false,"nor can the copyright card")
T.same({skip(600)},{true,71,ending},"the first clip leads to the title")
T.same({skip(1300)},{true,11,3817},"the second clip leads to the third")
T.same({skip(4000)},{true,71,ending},"the third clip leads to the title")
T.same({skip(900)},{false,60,ending},"no wait once the score has ended")
T.eq(Opening.music(360*tick),nil,"silence while the first clip loads")
T.eq(Opening.music(361*tick),1173,"first clip")
T.eq(Opening.music(1033*tick),1003,"second clip")
T.eq(Opening.music(3838*tick),1004,"third clip")
T.eq(math.floor(Opening.again*60+0.5),171,"an idle title goes back to the copyright card")
T.eq(math.floor(Opening.titleReady*60+0.5),23,"the title takes keys after its fade")
T.eq(math.floor(Opening.titleFade*60+0.5),4705,"length of the idle title")

-- A window resize can arrive between two draws of the same animation tick.
do
  local Title=require("src.core.game5.opening.Title")
  local demo,game=Opening.new(),{modelDpi=1.5}
  local empty={model={count=0,skin=function() return {} end}}
  local camera={u32=function(at) return at==0 and 10000 or 0 end}
  local function noop() end
  local title=setmetatable({camera=camera,shader={send=noop},dragon=empty,reflection=empty,stage=empty},Title)
  demo.title=title
  local g,alpha=love.graphics,{}
  love.graphics=setmetatable({
    setDepthMode=noop,setMeshCullMode=noop,
    newCanvas=function(w,h,opts)
      local canvas=g.newCanvas(w,h)
      canvas.dpi=opts.dpiscale
      return canvas
    end,
    draw=function(image)
      if image==title.canvas and g.getCanvas()==title.capture then
        alpha[#alpha+1]=select(4,g.getColor())
      end
    end,
  },{__index=g})
  local function draw(frame) demo:draw("cry",frame/60,nil,nil,nil,nil,nil,2,game) end
  draw(30)
  local canvas,capture=title.canvas,title.capture
  T.check(canvas.dpi==1.5 and capture.dpi==1.5,"both title targets match the display")
  draw(30)
  T.check(canvas==title.canvas and capture==title.capture,"same size reuses both targets")
  game.modelDpi=2.375
  draw(30)
  T.check(canvas.released and capture.released,"resize retires the old targets")
  T.check(title.canvas.dpi==2.375 and title.capture.dpi==2.375,"title follows fractional DPI changes")
  T.check(title.camera==camera and title.dragon==empty and title.scroll==30,"resize preserves the shot")
  draw(31)
  T.same(alpha,{1,1,0.5},"resize fills the capture immediately, then resumes cry blending")
  game.modelDpi=nil
  draw(32)
  T.check(title.canvas.dpi==1 and title.capture.dpi==1,"default title uses the original resolution")
  love.graphics=g
end

do
  local Game5=require("src.core.Game5")
  local calls={}
  local game=setmetatable({mode="title",background="title",time=1,since=0,opening=Opening.new(),menu={},
    audio={fadeMusic=function() calls[#calls+1]="fade" end,cry=function(_,id) calls[#calls+1]=id end}},{__index=Game5})
  game:press("a")
  T.check(game.mode=="title" and #calls==0,"the title answers A two ticks later")
  T.eq(math.floor((game.titleStart-game.time)*60+0.5),2,"two ticks")
  game.titleStart,game.time=nil,0.2
  game:press("a")
  T.eq(game.titleStart,nil,"no key counts during the fade")
end
local art={short={},selectedLong={},avatarGender="boy",avatar=function() end}
local labels={}
local g={mode="titlesave",background="titlesave",menu={},cursor=1,hasFile=true,
  dualScreen=false,canvas={},startArt=art,continue={name="Test",map="route",stage=5,
    gender="boy",playtime=0,party={{id=495}},seen={["495"]=true,["506"]=false},
    caught={["495"]=true,["498"]=true},badges={true,false,true}},
  text={get=function(_,bank,id)
    if bank==89 and id==5 then return "Test location" end
    if bank==179 and id==11 then return "Badges {0201:0}" end
    if bank==179 and id==10 then return "Seen {0202:0}" end
    return ""
  end},
  font={draw=function(_,s) labels[s]=true end},press=function(self,key) self.pressed=key end}
local rows={}
love.graphics.draw=function(image,_,y,_,_,scale)
  if image==art.short or image==art.selectedLong then
    local height=(image==art.short and 24 or 112)*(scale or 1)
    rows[#rows+1]={top=y,bottom=y+height}
  end
end
View.draw(g)
T.check(labels["Badges 2"] and labels["Seen 1"],"Continue shows earned badges and seen entries")
T.eq(Records.count(Records.caught(g.continue)),2,"count stored catches without duplicating the party")
T.eq(#rows,5,"Continue and all four commands are drawn")
T.check(labels["EXIT GAME"],"EXIT GAME is drawn")
local bottom=0
for i,row in ipairs(rows) do
  T.check(row.top>=bottom and row.bottom<=192,"complete, separate row "..i)
  bottom=row.bottom
  g.pressed=nil
  View.tap(g,128,(row.top+row.bottom)/2)
  T.check(g.pressed=="a" and g.cursor==i,"tap matches row "..i)
end
g.dualScreen,g.cursor=true,1
local single=rows
rows={}
View.draw(g)
T.same(rows,single,"both layouts show every row")
View.tap(g,128,180)
T.eq(g.cursor,5,"stacked EXIT GAME")
g.cursor=1
g.field={zone=function(_,map) if map=="zone:397" then return {place=5} end end}
g.continue.map="zone:397"
View.draw(g)
T.check(labels["Test location"],"Continue uses the imported zone name")
g.continue,g.hasFile=nil,false
for _,dual in ipairs({true,false}) do
  g.dualScreen,g.pressed,g.cursor=dual,nil,2
  View.tap(g,128,28)
  T.check(g.pressed=="a" and g.cursor==1,"New Game occupies the first row without a save")
  g.pressed=nil
  View.tap(g,128,52)
  T.check(g.pressed=="a" and g.cursor==2,"EXIT GAME follows it")
  g.pressed=nil
  View.tap(g,128,72)
  T.eq(g.pressed,nil,"nothing else without a save")
end
g.hasFile=true
g.refused="future"
View.draw(g)
T.check(labels["Save requires a newer version."],"unsupported saves have a visible warning")
for kind,name in pairs({rail="rail",lift="lift",ice="Gym switch",cannon="cannon",dragon="dragon puzzle"}) do
  g.refused=kind
  labels={}
  View.draw(g)
  T.check(labels["Missing or damaged "..name.." data."] and labels["Please re-import Black."]
    and not labels["Save data is damaged."],kind.." data is separate from the save")
  g.pressed=nil
  View.tap(g,128,65)
  T.eq(g.pressed,nil,"re-import instructions cannot launch a game")
  View.tap(g,128,88)
  T.eq(g.pressed,"b","re-import warning keeps the return prompt active")
end
g.refused="damaged"
labels={}
View.draw(g)
T.check(labels["Save data is damaged."] and labels["B to return to the title"],"damaged slots explain how to exit")
g.pressed=nil
View.tap(g,128,28)
T.eq(g.pressed,nil,"a damaged save cannot be continued")
View.tap(g,128,105)
T.eq(g.pressed,nil,"refused slots cannot start New Game")
View.tap(g,128,88)
T.eq(g.pressed,"b","tap the title return prompt")
View.tap(g,128,130)
T.check(g.pressed=="a" and g.cursor==1,"a damaged save still has EXIT GAME")

-- A re-import notice can exceed the width of the field overlay.
local box,notice
love.graphics.rectangle=function(_,x,y,w,h) box={x=x,y=y,w=w,h=h} end
g.small={h=12,wrap=require("src.core.game5.Font").wrap,
  width=function(_,s) return #s*5 end,
  draw=function(_,s,x,y) notice={text=s,x=x,y=y} end}
g.hint="Missing or damaged Gym switch data. Please re-import Black."
View.draw(g)
T.eq(notice.text,"Missing or damaged Gym switch data.\nPlease re-import Black.","wrap at sentence boundary")
T.check(box.x>=0 and box.x+box.w==256 and box.h==30,"both lines fit the notice box")
T.check(notice.x==247 and notice.y==box.y+3,"notice alignment")
g.hint="Game saved"
View.draw(g)
T.check(notice.text==g.hint and box.h==18,"short notice remains one line")
T.finish()
