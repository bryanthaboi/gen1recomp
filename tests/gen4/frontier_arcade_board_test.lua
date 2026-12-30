-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/frontier_arcade_board_test.lua
-- The Battle Arcade's game board by pad and by touch, which events it holds,
-- and what each of the 32 does.
local T=require("tests.harness").suite("HeartGold Battle Arcade board")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local F=require("tests.gen4.support.frontier")
local Arcade=require("src.core.game4.frontier.Arcade")
local Binary=require("src.import.gen5.Binary")
local Board=require("src.core.game4.frontier.ArcadeBoard")
local Commands=require("src.core.game4.frontier.Commands")
local Events=require("src.core.game4.frontier.ArcadeEvents")
local Rooms=require("src.core.game4.frontier.ArcadeRooms")
local Script=require("src.core.game4.frontier.Script")
local eq,check=T.eq,T.check

for name in pairs((Script.commands(cart,2))) do check(Commands[name],"the Arcade's script has "..name) end

-- ------- a challenge without its rooms

local function challenge(round,opts)
  opts=opts or {}
  local p=opts.p or F.player(cart)
  local app={cart=cart,p=p,game={dualScreen=opts.dual,audio={stopEffect=function() end}}}
  local heard={}
  app.game.audio.effect=function(_,id) heard[#heard+1]=id end
  local self=Arcade.new(app,false,opts.type or 0,opts.slots or {0,1,2})
  self.round=round or 0
  self.streak=opts.streak or self.round*7
  self:begin()
  return self,app,heard
end

-- ------- which events there are

local function pool(round,streak) return table.concat(Board.pool(cart,round,streak or round*7)," ") end
eq(pool(0),"1 2 3 6 10 11 12 15 24 25 26 30","the first battle of all")
eq(pool(0,6),"1 2 3 6 10 11 12 15 30","before the seventh nothing befalls both")
local seen={}
for round=0,8 do for at=0,6 do
  local list=Board.pool(cart,round,round*7+at)
  check(#list>8,"enough for a board")
  for i,id in ipairs(list) do
    seen[id]=true
    check(i==1 or id>list[i-1],"in order, so that each color is in one piece")
  end
end end
for id=0,31 do check(seen[id],"event "..id.." can come") end
eq(pool(6),pool(8),"from round 7 on they stay the same")
eq(pool(6,9999),pool(6,48),"a full counter is as the last battle")
eq(Events.color(8),0,"red") eq(Events.color(9),1,"blue") eq(Events.color(18),2,"yellow") eq(Events.color(27),3,"gray")

-- The better the last battle went, the worse the odds.
math.randomseed(1)
local odds=Binary.reader(cart:tableAt(84,0x1BD4,20))
for row,gain in ipairs({22,17,12,7,2}) do
  local count={[0]=0,0,0,0}
  local boards=600
  for _=1,boards do
    local panels=Board.fill(cart,6,42,gain,function() return math.random(0,65535) end)
    for i=0,15 do count[Events.color(panels[i])]=count[Events.color(panels[i])]+1 end
  end
  for color=0,3 do
    local want=odds.u8((row-1)*4+color)
    local got=count[color]/boards/16*100
    check(math.abs(got-want)<2.5,("gain %d: color %d %.1f%% of %d%%"):format(gain,color,got,want))
  end
end
-- No board has an event that isn't in the pool, however few there are.
for round=0,6 do for at=0,6 do
  local has={}
  for _,id in ipairs(Board.pool(cart,round,round*7+at)) do has[id]=true end
  for _=1,20 do
    local panels=Board.fill(cart,round,round*7+at,0,function() return math.random(0,65535) end)
    for i=0,15 do check(has[panels[i]],("round %d, battle %d: event %s"):format(round,at,tostring(panels[i]))) end
  end
end end

-- ------- a turn of it

local function step(board,keys) return board:frame(keys or {}) end
local function run(board,limit)
  for i=1,limit or 400 do if board.running then return i end step(board) end
  error("The board doesn't start")
end
math.randomseed(2)
local self,app,heard=challenge()
local board=self:shuffle(app)
eq(board.main,"upper","one screen shows the panels")
eq(board.light.main,-16,"it begins in the dark")
local start=run(board)
eq(board.light.main,0,"and is lit")
eq(table.concat(heard," "),"1544 1544 1544 1571","the panels turn over three times")
check(start>110 and start<125,"which takes its time ("..start..")")
for i=0,15 do eq(board.looks[i],board.panels[i],"each shows its event") end
-- Speeds 0 to 7 wait for 20, 16, 8, 4, 3, 2, 1 frames and none.
for speed,frames in pairs({[0]=20,16,8,4,3,2,1,1}) do
  self,app,heard=challenge()
  self.speed=speed
  board=self:shuffle(app)
  run(board)
  local at,moves=board.at,0
  for _=1,frames*20 do
    step(board)
    if board.at~=at then
      eq(board.at,(at+1)%16,"one after the other")
      at,moves=board.at,moves+1
    end
  end
  eq(moves,20,"speed "..speed)
  eq(heard[#heard],1509,"every step is heard")
end
-- Random: any panel, the same one included.
self,app=challenge()
self.random,self.speed=true,7
board=self:shuffle(app)
check(not self.random,"only this once")
run(board)
local jumps,at={},board.at
for _=1,400 do step(board) jumps[(board.at-at)%16]=true at=board.at end
for i=0,15 do check(jumps[i],"a jump by "..i) end

-- The button.
local function press(board,keys) step(board,keys) step(board) return board.stopped end
self,app,heard=challenge()
board=self:shuffle(app)
run(board)
local before=board.at
board:frame({a=true})
eq(heard[#heard],1508,"it clicks")
eq(board.button,1,"and goes down")
check(not board.stopped,"the cursor stops a frame later")
step(board)
check(board.stopped,"now")
eq(heard[#heard],1507,"with a chime")
eq(board.at,before,"where it was")
eq(board.event,board.panels[before],"that is the event")
for i=0,15 do eq(board.looks[i],board.event,"which all panels show") end
local left=0
while not board:frame({}) do left=left+1 assert(left<200) end
eq(board.light.main,-16,"then it is dark")
check(left>30 and left<45,"soon after ("..left..")")

-- By touch: with two screens only the button itself, with one the panels.
self,app=challenge(0,{dual=true})
board=self:shuffle(app)
eq(board.main,"lower","taps are for the lower screen")
run(board)
check(not press(board,{touch=true}),"the upper one has no button")
check(not press(board,{touch={128,60}}),"above it")
check(not press(board,{touch={161,96}}),"beside it")
check(not press(board,{select=true}) and not board.other,"SELECT is of no use")
check(press(board,{touch={128,120}}),"on it")
self,app=challenge()
board=self:shuffle(app)
run(board)
check(press(board,{touch={30,20}}),"anywhere on the panels")
-- SELECT shows the button on one screen.
self,app=challenge()
board=self:shuffle(app)
run(board)
step(board,{select=true})
eq(board.main,"lower","the other screen")
check(not press(board,{touch={20,20}}),"beside the button")
eq(board.main,"upper","only leads back")
step(board,{select=true})
check(press(board,{touch={128,96}}),"the button works there")
eq(board.main,"upper","and the panels show what came of it")
self,app=challenge()
board=self:shuffle(app)
run(board)
step(board,{select=true})
check(press(board,{a=true}),"as does A")

-- Nobody presses it: it stops by itself after 900 frames.
self,app,heard=challenge()
board=self:shuffle(app)
run(board)
local frames=0
while not board.stopped do step(board) frames=frames+1 assert(frames<2000) end
eq(frames,901,"half a minute")
check(heard[#heard]==1507 and heard[#heard-1]~=1508,"without a click")

-- ------- what the events do

local function apply(id,opts)
  opts=opts or {}
  local self,app=challenge(opts.round,opts)
  self.number=opts.number or 0
  if opts.before then opts.before(self,app) end
  Events.apply(self,id)
  return self,app
end
-- Typhlosion, Gyarados and Alakazam against three with neither types nor
-- abilities in the way.
local kinds={"poison","paralyze","burn"}
local plain={133,133,133}
local function meet(list)
  return function(self) for i,species in ipairs(list) do self.foes[i].species,self.foes[i].form=species,0 end end
end
for side=0,9,9 do
  local team=side==0 and "foes" or "party"
  local other=side==0 and "party" or "foes"
  local opts={before=meet(plain)}
  local self=apply(side,opts)
  for i,one in ipairs(self[team]) do
    local max=(side==0 and self:foe(i) or self:fighter(i)).maxHp
    eq(one.hp,max-(math.floor(max*1.2)-max),"a fifth of the HP is gone")
    eq((side==0 and self:foe(i) or self:fighter(i)).hp,one.hp,"in battle too")
  end
  for i in ipairs(self[other]) do
    local one=side==0 and self:fighter(i) or self:foe(i)
    eq(one.hp,one.maxHp,"nothing happens to the others")
  end
  for i,kind in ipairs(kinds) do
    self=apply(side+i,opts)
    local spared=side==9 and (kind=="burn" and 1) -- Typhlosion
    for at,one in ipairs(self[team]) do
      eq(one.status,at~=spared and kind or nil,kind.." for "..at)
      eq((side==0 and self:foe(at) or self:fighter(at)).status,one.status,"in battle too")
    end
    check(not self.failed,"which counts as an event")
  end
  for number=0,5 do
    for i,kind in ipairs({"sleep","freeze"}) do
      self=apply(side+3+i,{number=number,before=opts.before})
      local hit,count=nil,0
      for at,one in ipairs(self[team]) do if one.status==kind then hit,count=at,count+1 end end
      eq(count,1,"only one")
      eq(hit,number%3+1,"chosen by the board")
      if kind=="sleep" then
        local turns=self[team][hit].sleep
        check(turns>=1 and turns<=4,"asleep for a while")
      end
    end
  end
  for i,tables in ipairs({{{0x11FC8,8},{0x12052,20},{0x11FF8,10}},{{0x1200C,11},{0x12038,13},{0x12022,11}}}) do
    for round=0,8 do
      local row=tables[round<3 and 1 or round<6 and 2 or 3]
      local r=Binary.reader(cart:tableAt(80,row[1],row[2]*2))
      for number=0,row[2] do
        self=apply(side+5+i,{round=round,number=number})
        local want=r.u16(number%row[2]*2)
        check(want>0 and want<537,"an item")
        for at,one in ipairs(self[team]) do
          eq(one.item,want,"the same for all three")
          eq((side==0 and self:foe(at) or self:fighter(at)).item,want,"in battle too")
        end
        for _,one in ipairs(self[other]) do check((one.item or 0)==0,"none for the others") end
      end
    end
  end
  self=apply(side+8,opts)
  for at in ipairs(self[team]) do
    local one=side==0 and self:foe(at) or self:fighter(at)
    eq(one.level,53,"three levels more")
    eq(one.hp,one.maxHp,"in full health")
    self[team][at].level=50
    if side==9 then self[team][at].maxHp,self[team][at].hp=nil,nil self[team][at].experience=nil end
    check((side==0 and self:foe(at) or self:fighter(at)).maxHp<one.maxHp,"and with more of it")
  end
end
-- Nobody it works on.
for _,row in ipairs({{1,{109,109,109}},{2,{27,27,27}},{3,{4,4,4}},{5,{225,225,225}}}) do
  local self=apply(row[1],{before=meet(row[2])})
  check(self.failed,"event "..row[1].." finds nobody")
  for _,one in ipairs(self.foes) do check(not one.status,"nothing happens") end
end
local one=apply(5,{number=1,before=meet({133,225,225})})
eq(one.foes[1].status,"freeze","the next one it works on")
check(not one.failed,"is hit instead")

for id,kind in pairs({[18]="sun",[19]="rain",[20]="sand",[21]="hail",[22]="fog"}) do eq(apply(id).weather,kind,"weather "..id) end
check(apply(23).twisted,"Trick Room")
eq(apply(24).speed,4,"faster") eq(apply(25).speed,2,"slower")
eq(apply(24,{before=function(self) self.speed=7 end}).speed,7,"no faster than that")
eq(apply(25,{before=function(self) self.speed=0 end}).speed,0,"no slower than that")
check(apply(26).random,"random")
for id=27,31 do
  local self=apply(id)
  check(not self.failed and not self.weather and not self.random and self.speed==3,"event "..id.." is up to the scripts")
end
-- The next board ends all of it but the speed and what is held.
local again,where=apply(20)
again.failed=true
again:shuffle(where)
check(not again.weather and not again.failed and again.speed==3,"what the last one brought is over")

-- ------- what a battle was worth

local function worth(turns,...)
  local self=challenge()
  self:rate({...},turns)
  return self.gain
end
local fine={hp=100}
eq(worth(2,fine,fine,fine),24,"quick and unhurt")
eq(worth(3,fine,fine,fine),20,"three turns")
eq(worth(9,fine,fine,fine),14,"slow")
eq(worth(10,{hp=0},{hp=0},fine),2+8+0,"two fell")
eq(worth(10,{hp=0,status="burn"},{hp=5,status="sleep"},{hp=5,status="toxic"}),4,"all are ill")

-- ------- the pictures in the room

local room={cart=cart,id=16,objects={},layers={},params={},find=function(self,id) return self.objects[id] end,back=function() return "back" end,
  draw=function(_,_,over) if over then over(2,"pictures") end return "drawn" end}
self=challenge()
Rooms.mons(room,0,self.party) Rooms.mons(room,1,self.foes)
Rooms.items(room,0,self.party) Rooms.items(room,1,self.foes)
local own=room.arcade
eq(own.mons[0][1].x,33,"the player's are on the left") eq(own.mons[1][3].x,213,"the others on the right")
eq(own.mons[1][3].y,66,"in rows")
check(own.mons[0][1].on and not own.items[0][1].on,"nobody holds anything yet")
Rooms.show(room,"mons",0,1,false)
check(not own.mons[0][2].on,"one can be hidden")
Rooms.show(room,"mons",0,3,true)
Rooms.swap(room)
eq(own.mons[0][1].x,222,"they changed sides") eq(own.mons[1][1].x,33,"all of them")
Rooms.mons(room,0)
eq(#own.mons[0],0,"and leave")
Rooms.event(room,0)
eq(room.params.bg2.char,0x5D,"the picture of event 0") check(room.layers[2],"is seen")
Rooms.event(room,32)
check(not room.layers[2],"without an event there is none")
for id=0,31 do
  Rooms.event(room,id)
  for _,name in ipairs({"char","screen","palette"}) do
    check(#cart:member("a/1/8/3",room.params.bg2[name])>40,"event "..id.." has its "..name)
  end
end
room.objects[20]={}
Rooms.shade(room,8,20)
eq(room.objects[20].dark,8,"somebody in the dark")
local plainFiles=require("src.core.game4.frontier.Room").params(cart,16).bg3
Rooms.dim(room,8,1)
local dark=room.params.bg3
check(type(dark.palette)=="string" and #dark.palette==#cart:member("a/1/8/3",plainFiles.palette),"a darker palette as long")
local function color(data,i)
  local at=Binary.sections(data,"RLCN").TTLP.offset+24
  return Binary.reader(data).u16(at+i*2)
end
local light=cart:member("a/1/8/3",plainFiles.palette)
for i=0,255 do
  local a,b=color(light,i),color(dark.palette,i)
  if i<144 then eq(b%32,math.floor(a%32/2),"half as bright, color "..i) else eq(b,a,"color "..i.." glows on") end
end
eq(room:back(),"back","another screen")
eq(room.params.bg3.palette,plainFiles.palette,"ends that") check(not room.objects[20].dark,"for everybody")
T.finish()
