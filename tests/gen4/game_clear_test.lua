-- Set HEARTGOLD_ROM or SOULSILVER_ROM before running.
-- After the Champion: the real script of the Hall of Fame, the registration,
-- the save, the credits, the title and waking up in the bedroom. Then a second
-- win, a win over Red, a disk that is full, the PC's list and the boards.
-- The whole game runs with its own title and saves, on a disk in memory and
-- with nothing drawn. The League's maps are opened here only.
local Johto=require("tests.gen4.support.johto")
local T=require("tests.harness").suite(Johto.label.." Hall of Fame and credits")
local cart,bytes=Johto.open()
if not cart then T.finish();return end
local check,eq=T.check,T.eq
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  if Maps.region[id]=="league" or Maps.region[id]=="silver" then Maps[id]=row end
end

local files,full={},nil
local thing
thing=setmetatable({},{__index=function(_,name)
  if name=="getDimensions" then return function() return 256,192 end end
  if name=="getWidth" or name=="getHeight" then return function() return 256 end end
  if type(name)=="string" and name:match("^is") then return function() return false end end
  return function() return thing end
end})
local function quiet() return setmetatable({},{__index=function() return function() end end}) end
local graphics=setmetatable({getDimensions=function() return 1024,768 end,getWidth=function() return 1024 end,
  getHeight=function() return 768 end,getColor=function() return 1,1,1,1 end,
  getSystemLimits=function() return {multicanvas=1} end,getSupported=function() return {} end,
  getCanvasFormats=function() return {} end},
  {__index=function(_,name) return name:match("^new") and function() return thing end or function() end end})
love={graphics=graphics,image={newImageData=function() return thing end},filesystem={
    getInfo=function(name) return files[name] and {type="file",size=#files[name]} or nil end,
    read=function(name) return files[name] end,
    write=function(name,data)
      if full and name:find("saves/",1,true) then return false,"disk full" end
      files[name]=data
      return true
    end,
    remove=function(name) files[name]=nil;return true end,
    createDirectory=function() return true end,
    getDirectoryItems=function(dir)
      local list={}
      for name in pairs(files) do list[#list+1]=name:match("^"..dir.."/([^/]+)$") end
      return list
    end,
    getIdentity=function() return cart.version.."-test-clear" end,
    getSaveDirectory=function() return "/nowhere" end,getSource=function() return "." end,
    getSourceBaseDirectory=function() return "." end,isFused=function() return false end},
  window=setmetatable({getMode=function() return 1024,768,{} end,getDPIScale=function() return 1 end},
    {__index=function() return function() end end}),
  audio=quiet(),sound=quiet(),mouse=quiet(),touch={getTouches=function() return {} end},
  keyboard={isDown=function() return false end},joystick={getJoysticks=function() return {} end},
  system={getOS=function() return "Linux" end},event={quit=function() end},
  timer={getTime=os.clock,getDelta=function() return 1/60 end},math={random=math.random},data=quiet(),
  getVersion=function() return 11,5,0 end}

local Cart=require("src.import.gen4.Cart")
Cart.cached=function(version) return Cart.open(bytes,version) end
local heard,gone={},{}
package.loaded["src.core.game4.Audio"]={new=function()
  return setmetatable({play=function(_,id) heard[#heard+1]=id end,effect=function(_,id) heard[#heard+1]=id end,
    cry=function(_,id) gone[#gone+1]=id end},{__index=function() return function() return false end end})
end}
local SaveData=require("src.core.SaveData")
local Credits=require("src.core.game4.Credits")
local HallOfFame=require("src.core.game4.HallOfFame")
local Profile=require("src.core.game4.Profile")
local Records=require("src.core.game4.Records")
local Register=require("src.core.game4.hall.Register")
local Script=require("src.core.game4.field.Script")
local goldenrod=require("tests.gen4.support.goldenrod_save")

local date=os.date
os.date=function(format,time)
  if format=="%Y-%m-%d" then return "2026-12-28" end
  return date(format,time)
end

local function boot()
  SaveData.resetSlotState()
  local game=require("src.core.Game4").new(cart.version)
  game.returnToLauncher=function() end
  game:load()
  return game
end
local function run(game,frames,each)
  for i=1,frames do
    game:step(1/60)
    if each and each(i) then return i end
  end
end
local function said(list,id) for _,v in ipairs(list) do if v==id then return true end end end
-- From the title to the field with the save in the slot.
local function continue(game)
  local title=game.title
  title.opening,title.mode,title.index=nil,"menu",1
  title.save=title.save or error("No save to continue")
  title:action(game,"z")
  run(game,4)
end

-- 1. The list.
do
  local p=goldenrod(0,152)
  p.party={{species=250,level=70,moves={221,246,241,105},pid=5,nickname="ORE"},{species=175,egg=true,eggCycles=3,moves={}},
    {species=98,level=20,moves={11},otId=77,ot="KIM",form=0}}
  HallOfFame.add(p,true)
  local team=p.hallOfFame.teams[1]
  eq(#team.mons,2,"Eggs are left out")
  eq(team.mons[1].nickname,"ORE","The nickname is kept")
  eq(team.mons[1].ot,p.name,"The player is the first Trainer")
  eq(team.mons[2].ot,"KIM","A traded one keeps its Trainer")
  eq(team.mons[2].nickname,nil,"No nickname, no name")
  check(team.mons[1].moves~=p.party[1].moves,"The list has its own moves")
  for i=2,31 do p.party[1].level=i;HallOfFame.add(p) end
  eq(HallOfFame.count(p),31,"31 wins")
  eq(#p.hallOfFame.teams,30,"30 of them are kept")
  eq(p.hallOfFame.teams[1].mons[1].level,2,"The thirty-first takes the place of the first")
  eq(p.hallOfFame.teams[30].mons[1].level,31,"The newest is the last")
  local kept=SaveData.decode(SaveData.encode(p)).hallOfFame
  eq(kept.total,31,"The list goes into the save")
  p.hallOfFame.total=9999
  HallOfFame.add(p)
  eq(p.hallOfFame.teams[30].mons[1].level,31,"Nothing is added after 9999")
  HallOfFame.add(p,true)
  eq(HallOfFame.count(p),1,"The first win of a game starts the list")
end

-- 2. The first win, with the real script of the room.
local ROOM,BEDROOM=306,64
local function champion(starter)
  local p=goldenrod(97,starter)
  p.version=cart.version
  p.party={{species=152,level=50,moves={33},isStarter=true},{species=175,egg=true,eggCycles=3,moves={33}},
    {species=98,level=20,moves={11},otId=77,ot="KIM"}}
  p.map,p.x,p.z,p.y,p.dir,p.travel=ROOM,6,22,nil,"up",nil
  -- Everyone the win may bring back is hidden. Lugia was caught before.
  for _,id in ipairs({607,578,579,663,716,722,773,774,775,782,795,450,483,0x18B,0x117}) do
    p.flags[tostring(id)]=true
  end
  p.vars[tostring(0x4045)]=2 -- Raikou was beaten
  return p
end
local game=boot()
check(not game.title.save,"The slot is empty")
local p=champion(152)
game.title,game.player=nil,p
game:place(true)
eq(p.map,ROOM,"In the Hall of Fame")
local most=0
local ticks=run(game,6000,function()
  if game.world.heal then most=math.max(most,game.world.heal.balls);end
  if game.dialog then game.textTime=1e7;game:action("z") end
  return game.pc
end)
check(ticks,"The script leads to the registration")
eq(most,2,"One ball for each Pokémon that is no Egg")
eq(p.flags["2404"],true,"FLAG_GAME_CLEAR")
eq(p.flags["2406"],true,"Continue will start in the bedroom")
eq(p.flags["2456"],true,"FLAG_UNK_998 on the first win")
eq(p.flags["2430"],true,"FLAG_UNK_97E")
check(not p.flags["607"],"FLAG_UNK_25F: the way to Red is free")
for _,back in ipairs({{578,"Ho-Oh"},{716,"Pryce"},{722,"Rayquaza"},{773,"Mewtwo"},{774,"Articuno"},{775,"Moltres"},
    {450,"Sudowoodo"},{483,"the red Gyarados"},{0x18B,cart.version=="soulsilver" and "Groudon" or "Kyogre"}}) do
  check(not p.flags[tostring(back[1])],"Back again: "..back[2])
end
for _,away in ipairs({{579,"Lugia, who was caught"},{663,"Zapdos, before the Earth Badge"},{782,"Suicune"},
    {795,"Snorlax, who was never met"}}) do
  check(p.flags[tostring(away[1])],"Still away: "..away[2])
end
check(p.vars[tostring(0x4045)]~=2,"Raikou roams again")
eq(p.vars[tostring(0x4106)],3,"Professor Elm's present waits at home")
eq(Records.get(p,74),1,"GAME_STAT_LEAGUE_WINS")
eq(p.ropeExit.map..","..p.ropeExit.x..","..p.ropeExit.z,"60,695,397","The outside of the player's home")
eq(p.dynamicWarp.map,BEDROOM,"The way home")
eq(game:logicSpeed(),1,"These scenes never run fast")

local pc=game.pc
local party=run(game,4000,function(i)
  if i%97==0 then game:draw() end
  return pc.scene and pc.scene.mons
end)
check(party,"Two Pokémon, then the whole party")
check(said(heard,Register.music),"The music of the registration")
eq(table.concat(gone,","),"152,152,98,98","Each cries twice")
check(party and party>1100 and party<1160,"Two Pokémon take about 19 seconds: "..tostring(party))
local waited=run(game,900)
check(not waited and pc.scene and pc.scene.mons,"The picture waits for a button")
check(said(heard,2329) and said(heard,2330),"The flash and the cheers")
game:draw()
game:action("z")
check(run(game,400,function() return pc.window end),"Then the game is saved")
game:draw()
local before=0
for name in pairs(files) do if name:find("saves/",1,true) then before=before+1 end end
eq(before,0,"Not before the message is there")
check(run(game,1200,function() return pc.scene end),"And the credits come up")
check(getmetatable(pc.scene)==Credits,"The credits")
local heading=game.dialogue:message(440,pc.scene.text[1].message,nil,true)
check(heading:find(Johto.label,1,true),"the credits name the cartridge")
check(said(heard,1562),"With the sound of a save")

-- 3. Turning the game off here loses nothing.
run(game,900,function(i) if i%151==0 then game:draw() end end)
game:action("escape")
game:pointer(100,100)
eq(pc.scene.state,"names","The first time they can't be skipped")
local second=boot()
check(second.title.save,"There is a save to continue")
eq(HallOfFame.count(second.title.save),1,"With the team in it")
eq(#second.title.save.hallOfFame.teams[1].mons,2,"and without the Egg")
eq(second.title.save.map,ROOM,"It was made in the Hall of Fame")
continue(second)
local q=second.player
eq(("%d %d,%d %s"):format(q.map,q.x,q.z,q.dir),"64 6,6 down","The player wakes up in the bedroom")
check(not q.flags["2406"] and q.flags["2404"],"Only once")
check(not second.events.thread and not second.dialog,"Nobody is in the way")
check(second:write(),"The game can be saved there")
local third=boot()
continue(third)
eq(third.player.map,BEDROOM,"And continued as usual")
eq(HallOfFame.count(third.player),1,"The list stays")
eq(third.player.vars[tostring(0x4106)],3,"So does the present")

-- 4. The credits to their end, and the title.
local last=run(game,12000,function(i) return pc.scene.state=="theEnd" end)
check(last,"The credits end")
run(game,900)
check(said(heard,1017),"The music box")
game:draw()
eq(pc.scene.state,"theEnd","The End waits for a button")
game:action("z")
check(run(game,300,function() return game.title end),"The game starts over")
check(game.title.opening and not game.pc and not game.player and not game.events,"With its opening")
check(game.title.save~=p and HallOfFame.count(game.title.save)==1,"and the save from the disk")
run(game,30)
continue(game)
eq(game.player.map,BEDROOM,"Into the bedroom")

-- 5. A second win: a longer list, and credits that can be skipped.
local function again(red)
  local g=boot()
  continue(g)
  local own=g.player
  g.events.thread=nil
  local s=Script.new(g)
  g.events.thread=coroutine.create(function()
    require("src.core.game4.field.ops.League").ops[163].run(s,red)
    error("The script went on")
  end)
  g.events:update(0)
  assert(g.pc,"No scene")
  run(g,9000,function(i)
    if i%30==0 and g.pc.scene and g.pc.scene.mons then g:action("z") end
    return g.pc.scene and getmetatable(g.pc.scene)==Credits
  end)
  return g,own
end
local two,own=again(0)
eq(HallOfFame.count(own),2,"Two teams")
eq(Records.get(own,74),2,"Two wins")
run(two,200)
two:action("escape")
run(two,4)
eq(two.pc.scene.state,"fadeOut","Start ends the credits")
run(two,400,function() return two.pc.scene.state=="theEnd" end)
run(two,20)
two:pointer(100,100)
check(run(two,300,function() return two.title end),"A touch ends the picture")

-- 6. Red: no registration, no team, but the save and the credits.
heard={}
local three,his=again(1)
eq(HallOfFame.count(his),2,"Red adds no team")
eq(Records.get(his,74),2,"and no League win")
check(not said(heard,Register.music),"There is no registration")
check(his.flags["2406"] and his.flags["2404"],"The flags are the same")
eq(HallOfFame.count(boot().title.save),2,"and the game is saved")
check(three.pc.cleared,"Whoever meets Red has seen the credits")

-- 7. A full disk.
full=true
local kept=Records.get(boot().title.save,74)
local four,poor=again(0)
eq(HallOfFame.count(poor),2,"A team that wasn't saved isn't in the list")
eq(four.pc.text,nil,"The message is gone")
full=nil
eq(Records.get(boot().title.save,74),kept,"The old save is still there")

-- 8. What the PC and the boards show.
do
  local g=boot()
  continue(g)
  local me=g.player
  local s=Script.new(g)
  local ops=require("src.core.game4.field.ops.League").ops
  ops[550].run(s,0x8004)
  eq(s:get(0x8004),2,"The number of teams")
  ops[706].run(s,0x8004)
  eq(s:get(0x8004),0,"The list can be read")
  HallOfFame.add(me)
  local function open(op,...)
    local args={...}
    g.events.thread=nil
    local after=false
    g.events.thread=coroutine.create(function() ops[op].run(s,unpack(args));after=true end)
    g.events:update(0)
    run(g,20)
    g:draw()
    return function() return after end
  end
  local over=open(164)
  local view=g.pc
  eq(#view.teams,3,"Three teams")
  eq(view.team,me.hallOfFame.teams[3],"The newest first")
  eq(view.shown,1,"The first Pokémon")
  g:action("right");eq(view.at,2,"Right")
  g:action("right");eq(view.at,3,"Right again")
  eq(view.shown,nil,"No third Pokémon")
  g:action("right")
  run(g,20)
  eq(view.page,2,"The next page")
  g:draw()
  g:action("left");g:action("left");g:action("left")
  run(g,20)
  eq(view.page,1,"Back to the first")
  g:action("left")
  eq(view.state,"input","There is nothing before it")
  g:action("down");eq(view.at,4,"Down")
  g:action("down");eq(view.at,7,"The exit")
  g:action("up");eq(view.at,4,"Back where it came from")
  -- One screen: the lower half, at half size.
  view:pointer(64+244/2,96+104/2)
  run(g,20)
  eq(view.page,2,"A touch on the arrow")
  view:pointer(64+128/2,96+64/2)
  eq(view.at,2,"A touch on a Pokémon")
  g.dualScreen=true
  g:draw()
  view:pointer(12,104)
  run(g,20)
  eq(view.page,1,"With two screens too")
  g.dualScreen=false
  check(not over(),"The script waits")
  g:action("x")
  run(g,60)
  check(over() and not g.pc,"B goes back")

  me.records["10"]=42
  over=open(378,1,1)
  local board=g.pc
  eq(board.index,1,"The board that was asked for")
  g:action("left");eq(board.index,0,"Left")
  do
    local Frontier=require("src.core.game4.frontier.Save")
    local Records=require("src.core.game4.Records")
    local tower=setmetatable({board=getmetatable(board).new(g,0,0).board,game=g},getmetatable(board))
    Frontier.setStat(g.player,0,63);Frontier.setStat(g.player,1,12);Frontier.setStat(g.player,4,21)
    Records.add(g.player,16,3);Records.add(g.player,30,20)
    local values={}
    for index=0,5 do tower.index=index;values[index+1]=tower:value() end
    T.same(values,{63,0,21,0,0,6},"The Battle Tower's best streaks and the average")
    Frontier.of(g.player).stats=nil
  end
  g:action("left");eq(board.index,3,"and round")
  g:draw()
  g:action("select");eq(board.state,"delete","Which one to delete")
  g:action("down");g:action("down");g:action("z")
  eq(board.state,"refused","Not the player's own")
  g:draw()
  g:pointer(20,20)
  board:pointer(200,170)
  eq(board.state,"browse","Return")
  board:pointer(200,170)
  run(g,60)
  check(over() and not g.pc,"and out")

  over=open(514,6)
  local heal=g.world.heal
  eq(heal.machine,38,"The machine of the Hall of Fame")
  run(g,2*(1+17*6)-20)
  eq(heal.balls,6,"Six balls after 103 updates")
  run(g,2*75+4)
  check(over() and not g.world.heal,"They flash and are gone")
end

-- 9. Where a Pokémon says it has come from.
do
  local g={cart=game.cart,dialogue=game.dialogue,player=goldenrod(0,152)}
  local Loan=require("src.core.game4.field.Loan")
  local function from(record) return (Register.origin(g,record):gsub("\n"," ")) end
  eq(from({species=16,metLocation=177}),"Met at Route 29.","Caught")
  eq(from({species=16,metLocation=177,eggLocation=2000}),"Hatched at Route 29.","Hatched")
  eq(from({species=16,otId=1,ot="X",metLocation=177}),"Obtained in a link trade.","Traded")
  eq(from({species=251,fateful=true}),"Obtained in a fateful encounter.","From an event")
  local shuckie=Loan.record(g.cart,g.dialogue,6)
  shuckie.metLocation=136
  check(from(shuckie):find("^Received at"),"Shuckie")
end
T.finish()
