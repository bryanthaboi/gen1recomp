-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/frontier_hall_board_test.lua
-- The Battle Hall's type board by pad and by touch, and the rules behind it:
-- levels, ranks, who comes with what.
local T=require("tests.harness").suite("HeartGold Battle Hall board")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local F=require("tests.gen4.support.frontier")
local Binary=require("src.import.gen5.Binary")
local Board=require("src.core.game4.frontier.HallBoard")
local Commands=require("src.core.game4.frontier.Commands")
local Hall=require("src.core.game4.frontier.Hall")
local Save=require("src.core.game4.frontier.Save")
local Script=require("src.core.game4.frontier.Script")
local eq,check=T.eq,T.check

for name in pairs((Script.commands(cart,3))) do check(Commands[name],"the Hall's script has "..name) end

-- The sparks of the rooms, the stage's among them, can all be read.
for member=0,6 do
  check(pcall(require("src.core.game4.battle.Particles").decode,cart:member("a/1/8/8",member)),"sparks "..member)
end

-- Everybody who comes has all the pictures of walking.
local Room=require("src.core.game4.frontier.Room")
local Trainers=require("src.core.game4.frontier.Trainers")
local Cells=require("src.import.gen5.Cells")
local room=setmetatable({cart=cart,sets={},objects={}},{__index=Room})
for id=0,308 do
  local o=room:add({id=id,sprite=Trainers.sprite(cart,Trainers.record(cart,id).class),x=0,y=0,dir=1},1)
  local tiles=(#cart:member("a/1/7/9",o.char*2+14)-48)/32
  for _,cell in pairs(Cells.parse(require("src.core.game4.UiArt").member(cart,"a/1/7/9",o.cells)).cells) do
    for _,part in ipairs(cell.oams) do
      check(part.tile_index*4+part.width*part.height/64<=tiles,"trainer "..id.." has every picture")
    end
  end
end

-- ------- the board

local heard
local function open(wins,ranks,dual)
  local p=F.player(cart)
  heard={}
  local game={dualScreen=dual,audio={effect=function(_,id) heard[#heard+1]=id end,stopEffect=function() end,cry=function() end,play=function() end}}
  local hall=Hall.new(cart,p,false,0,{0})
  hall.wins=wins or 0
  for cell,rank in pairs(ranks or {}) do hall.ranks[cell]=rank end
  local board=Board.new({game=game,cart=cart,p=p},hall)
  for _=1,60 do if board.ready then break end board:frame({}) end
  check(board.ready,"the board opens")
  return board,hall
end
local function press(board,...)
  for _,key in ipairs({...}) do
    board:frame({[key]=true})
    board:frame({})
  end
end
local function wait(board,test,limit)
  for i=1,limit or 400 do if test() then return i end board:frame({}) end
  error("The board waits for something else")
end
local function touch(board,x,y) board:frame({touch={x,y}}) board:frame({}) end

local board=open()
eq(board.light.sub,0,"it is lit")
local function walk(from,keys,to)
  board.cursor=from
  press(board,unpack(keys))
  eq(board.cursor,to,table.concat(keys," ").." from "..from)
end
walk(0,{"left"},3) walk(3,{"right"},0) walk(5,{"right"},6) walk(4,{"up"},0)
walk(0,{"up"},16) walk(3,{"up"},19) walk(16,{"down"},0) walk(19,{"down"},3)
walk(16,{"left"},19) walk(19,{"right"},16)
walk(16,{"right"},17) eq(board.seq,2,"the button has a frame of its own")
walk(17,{"right"},19) eq(board.seq,1,"which it loses again")
walk(19,{"left"},18) walk(18,{"left"},16)
walk(13,{"down","up"},13) walk(14,{"down","up"},14) walk(16,{"right","up"},13) walk(19,{"left","up"},14)
eq(heard[1],1500,"every step is heard")

-- Refused: ??? and what is at the highest rank.
board=open(0,{[4]=10})
eq(board.looks[4],"off","rank 10 is gray") eq(board.looks[19],"off","as is ???")
touch(board,10,40)
eq(heard[#heard],1523,"a buzz for rank 10")
touch(board,250,170)
eq(heard[#heard],1523,"and for ???")
check(not board.prompt and board.dim==0,"no question")
touch(board,0,1)
check(not board.prompt,"the edge is no cell")

-- One is chosen, thought better of, and chosen again.
touch(board,140,45)
eq(board.cursor,6,"touched")
eq(heard[#heard],1501,"heard")
wait(board,function() return board.prompt end)
eq(board.dim,8,"the rest is dark") eq(board.seq,0,"the frame is gone") eq(board.looks[6],"chosen","the cell is marked")
check(board.message:find("Rank 1",1,true),"the question names the rank")
press(board,"b")
eq(heard[#heard],1508,"the answer is heard")
wait(board,function() return board.ready end)
check(board.dim==0 and not board.message and board.looks[6]=="on" and board.seq==1,"all as before")
press(board,"a")
wait(board,function() return board.prompt end)
press(board,"down") check(board.prompt.no,"NO can be reached")
press(board,"up") check(not board.prompt.no,"and left")
touch(board,200,90)
wait(board,function() return board.over end)
eq(board.result,6,"the type is chosen")
eq(board.light.main,-16,"and it is dark")
eq(board.light.sub,-16,"on both screens")
check(not board.met,"nobody interrupted")

-- The button shows the player's Pokémon and comes back.
for _,dual in ipairs({true,false}) do
  board=open(0,{},dual)
  touch(board,100,180)
  eq(board.cursor,17,"the button")
  wait(board,function() return board.summary end)
  for _=1,40 do board:frame({}) end
  board:frame({right=true})
  for _=1,40 do board:frame({}) end
  eq(board.summary.page,1,"its pages can be turned")
  board:frame({a=true})
  for _=1,20 do board:frame({}) end
  eq(board.summary.info,"shown","and its moves read")
  eq(board.summary.switch,nil,"but not switched")
  board:frame({b=true})
  for _=1,20 do board:frame({}) end
  board:frame({b=true})
  wait(board,function() return board.ready and not board.summary end)
  eq(board.light.sub,0,"the board is back")
end

-- On one screen SELECT shows the other. The next key only brings it back if it
-- was a touch.
board=open()
press(board,"select") check(board.other,"the other screen")
touch(board,140,45) check(not board.other and not board.prompt,"a touch leaves it")
press(board,"select","right") check(not board.other and board.cursor==1,"a key is used too")
board=open(0,{},true)
press(board,"select") check(not board.other,"two screens need no such thing")

-- Argenta takes the place of the 50th.
board=open(49,{[2]=9})
check(not board.met,"she waits until a type is chosen")
board.cursor=2
press(board,"a")
wait(board,function() return board.prompt end)
check(board.message:find("Rank 10",1,true),"the highest")
press(board,"a")
wait(board,function() return board.words end)
for _=1,3000 do if not board.words then break end board:frame({a=true}) board:frame({}) end
wait(board,function() return board.ready end)
eq(board.cursor,19,"she is at ???")
eq(board.looks[19],"on","which is open now")
for i=0,16 do eq(board.looks[i],"off","and nothing else, "..i) end
touch(board,10,10)
eq(heard[#heard],1523,"really")
touch(board,250,170)
wait(board,function() return board.prompt end)
check(board.message:find("Hall Matron",1,true),"the question names her")
press(board,"a")
wait(board,function() return board.over end)
eq(board.result,2,"the type of before counts")

-- ------- levels

local function level(own,rank,types) return Hall.levelFor(own,rank,types,Hall.root(own)) end
eq(Hall.root(100),40960,"the root of 100 in 4096ths")
eq(Hall.root(50),28963,"and that of 50, rounded")
eq(level(100,0,1),70,"level 100 begins against 70")
eq(level(50,0,1),29,"level 50 against 29")
eq(level(30,9,17),30,"never above the player's")
for own=30,100 do
  local last=0
  for rank=0,9 do
    local now=level(own,rank,1)
    check(now>=last and now<=own and now>0,("level %d, rank %d"):format(own,rank))
    last=now
  end
end

-- ------- ranks

local p=F.player(cart)
local hall=Hall.new(cart,p,false,0,{0})
hall:chose(16)
for _=1,12 do hall:raise() end
eq(hall.ranks[16],10,"a rank ends at 10")
hall:reopen()
eq(hall.ranks[16],10,"and stays there while others are open")
for cell=0,16 do hall.ranks[cell]=10 end
hall:reopen()
eq(hall.ranks[0]+hall.ranks[16],18,"all open again once all are there")
hall.ranks[3],hall.ranks[4],hall.ranks[5]=1,2,3
hall.wins=7
hall:finish()
Save.setGoing(p,"hall",0,true)
local again=Hall.new(cart,p,false,0,{0})
eq(again.wins,7,"the streak is kept")
for cell,rank in pairs({[3]=1,[4]=2,[5]=3,[16]=9}) do eq(again.ranks[cell],rank,"with rank "..cell) end
local double=Hall.new(cart,p,false,1,{0,1})
eq(double.wins+double.ranks[3],0,"apart from double battles")

-- Points: by rounds, with twenty for the Matron.
for wins,points in pairs({[10]=1,[40]=2,[50]=20,[170]=20,[180]=12,[900]=12}) do
  hall.wins,hall.round=wins,math.min(18,wins/10)
  eq(hall:points(),points,wins.." wins")
end

-- ------- who comes with what

local types=Binary.reader(cart:table("hall.types"))
local ranks=Binary.reader(cart:table("hall.ranks"))
local ivs=Binary.reader(cart:table("hall.ivs"))
local cells=Binary.reader(cart:table("hall.cells"))
math.randomseed(8)
for own=1,3 do
  for rank=0,10 do
    for cell=0,16 do
      hall=Hall.new(cart,p,false,own==3 and 1 or 0,{own-1,own==3 and 2 or nil})
      hall:chose(cell)
      eq(hall.kind,cells.u8(cell),"the type of a cell")
      hall.ranks[cell]=rank
      local seen,here={},math.min(9,rank)
      for battle=0,9 do
        hall.battle=battle
        hall:meet()
        local id=hall.sets[battle*2+1]
        local set=Hall.set(cart,id)
        check(types.u16((id-1)*4)==hall.kind or types.u16((id-1)*4+2)==hall.kind,"of the chosen type")
        check(set.species~=hall:mon().species,"never the player's species")
        check(id>=ranks.u16(here*4) and id<=ranks.u16(here*4+2),"from the part of its rank")
        local trainer=hall:foe()
        local mon=trainer.party[1]
        eq(mon.species,set.species,"that one comes")
        eq(mon.iv,ivs.u8(here*4),"as good as its rank")
        eq(mon.pid%25,set.nature,"with the nature of the set")
        eq(#trainer.party,own==3 and 2 or 1,"one, or two of a kind")
        eq(trainer.flags,rank>=7 and 7 or rank>=3 and 1 or 0,"cunning by rank")
        for i=1,#trainer.party do
          check(not seen[hall.trainers[battle*2+i]],"nobody twice")
          seen[hall.trainers[battle*2+i]]=true
        end
      end
    end
  end
end
-- Argenta has nothing of the player's species, whichever it is.
for _,species in ipairs({1,25,130,149,157,248,289}) do
  local q=F.player(cart)
  q.party[1].species=species
  for _,wins in ipairs({49,169}) do
    hall=Hall.new(cart,q,false,0,{0})
    hall.wins,hall.round,hall.battle=wins,math.floor(wins/10),9
    hall:chose(0)
    hall:meet()
    eq(hall:opponent(),wins==49 and 307 or 308,"Argenta")
    local id=hall.sets[19]
    check(Hall.set(cart,id).species~=species,"not the same species")
    check(wins==49 or id>=376,"the best for the gold print")
    eq(hall:foe().party[1].level,60,"at the player's level")
  end
end

T.finish()
