-- Random Matchup at the counter of the Global Terminal: its rules, and two games that meet.
local path=os.getenv("BLACK_ROM")
if not path then print("[skip] Black's Random Matchup (set BLACK_ROM)") return end
love=require("tests.love_stub")
local T=require("tests.harness")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Cast=require("tests.gen5._black_matchup")
local Commands=require("src.core.game5.script.Commands")
local Link=require("src.core.game5.global.Link")
local Live=require("src.online.global.Live")
local Matchup=require("src.core.game5.global.Matchup")
local Regulation=require("src.core.game5.battle.Regulation")
local Server=require("tests.gen4.support.live")

-- ------- the rules

local want={[15]={3,3,0,120},[16]={4,4,1,180},[17]={6,6,2,180},[18]={4,4,3,180},[19]={6,6,2,180}}
for id,row in pairs(want) do
  local r=Regulation.read(cart,id)
  T.eq(table.concat({r.least,r.most,r.format,r.turn}," "),table.concat(row," "),"rule "..id)
  T.check(r.level==50 and r.scale==3 and r.battle==3600 and r.pick==90,"levels and times of rule "..id)
  T.check(r.mons[441] and r.mons[150] and not r.mons[380] and r.items[225] and not r.sameMon and not r.sameItem,"bans of rule "..id)
end
local rule=Regulation.read(cart,15)
local function fits(...) return rule:fits({...}) end
T.check(fits({id=1},{id=2},{id=3}),"three different ones")
T.check(not fits({id=1},{id=2}),"two are too few")
T.check(not fits({id=1},{id=2},{id=2}),"no two alike")
T.check(not fits({id=1,item=5},{id=2,item=5},{id=3}),"no item twice")
T.check(not fits({id=1},{id=2},{id=441}),"no Chatot")
T.check(not fits({id=1},{id=2},{id=3,egg=true}),"no Egg")
T.eq(rule:levelOf({level=100})..rule:levelOf({level=30}),"5030","only higher levels change")

-- ------- the counter

local function slots(g,op,...)
  local at,args,out=0,{...},{}
  local s={g=g,member=op==0x1b9 and 875 or 870,limit={},slots={},word=function() at=at+1 return args[at] end}
  function s:value() return self:word() end
  function s:write(id,value) out[id]=value end
  Commands[op](s)
  return out,s
end
local alone=Cast.game(cart,"Hilbert",{495,498,501},function() return true end)
alone.pick=function() return 2 end
T.eq(slots(alone,0x1ba,15,1)[1],0,"a party that fits")
T.eq(slots(alone,0x1ba,17,1)[1],3,"one that is too small")
alone.player.battleBox={mons={alone.battle:mon(1,5)}}
T.eq(slots(alone,0x1ba,15,1)[1],3,"the Battle Box is looked at when chosen")
alone.pick=function() return 1 end
T.eq(slots(alone,0x1ba,15,1)[1],0,"or the party")
alone.pick=function() end
T.eq(slots(alone,0x1ba,15,1)[1],2,"and back")
alone.player.seen={["150"]=true,["441"]=true,["7"]=true}
local out,s=slots(alone,0x1b9,15,1)
T.check(out[1]==2 and s.slots[0]=="Mewtwo" and s.slots[1]=="Chatot","known ones that may not come")

-- ------- two games

local server
local function numbers(seed) return function(n) seed=seed*48271%2147483647 return seed%n+1 end end
local function meet(kind,mode,change)
  server=Server.new()
  Link.transport,Link.write=server.transport,function() return true end
  Live.new=(function(new) return function(...)
    local live=new(...)
    live.clock=function() return server.now end
    return live
  end end)(Live.old or Live.new)
  local teams={{495,498,501,504,506,509},{500,503,497,508,512,514}}
  local games={}
  for i,name in ipairs({"Ann","Bobby"}) do
    local roll=numbers(i*99+kind)
    local g=Cast.game(cart,name,teams[i],function(g,what,subject)
      if what=="ask" then return not subject:find("continue battling",1,true) and not subject:find("search",1,true) or subject:find("search",1,true) and true end
      if g.slow then return "slow" end
      if what=="commands" then
        local able=0
        for _,mon in ipairs(subject.p.party) do if mon.hp>0 then able=able+1 end end
        return roll(6)==1 and able>#subject.allies and 3 or 1
      end
      return roll(subject.count)
    end)
    g.pick=function(g,s)
      if s.plain then return #s.rows==3 and mode or 1 end
      if g.sleepy then return "slow" end
      return s.rows and roll(#s.rows) or 1
    end
    games[i]=g
  end
  if change then change(games,server) end
  local steps=Cast.run(games,function(g) Matchup.open(g,kind,false) end,function(step) if step%5==0 then server.now=server.now+1 end end)
  T.check(steps~=nil,"rule "..kind.." comes to an end")
  return games[1],games[2]
end
Live.old=Live.new
local function said(g,words) return table.concat(g.lines,"|"):find(words,1,true)~=nil end
local function titled(g,words)
  local n=0
  for _,list in ipairs(g.lists) do if list.title and list.title:find(words,1,true) then n=n+1 end end
  return n
end
local other={win="lose",lose="win",draw="draw"}
for kind=15,18 do
  local a,b=meet(kind,2)
  T.check(other[server.results[0] or ""]==server.results[1],"rule "..kind.." has one result: "..tostring(server.results[0]).." "..tostring(server.results[1]))
  T.eq(#a.own,Regulation.read(cart,kind).most,"that many fight")
  T.check(a.fought.name=="Bobby" and b.fought.name=="Ann","each meets the other")
  local levels=true
  for _,mon in ipairs(a.fought.party) do levels=levels and mon.level<=50 and not mon.nickname end
  T.check(levels,"nobody is above Level 50, or named")
  T.check(a.player.party[1].nickname=="ROCKY" and a.player.party[6].level==70 and a.player.party[1].hp==a.player.party[1].maxHp,"the party is as before")
  T.eq(titled(a,"Ann's Record"),2,"the record before and after")
  T.check(said(a,"Rating mode") and said(a,"An opponent has been found!"),"the words of the counter")
end
local a,b=meet(15,1)
T.eq(titled(a,"Ann's Record"),0,"Free mode shows no Rating")
T.check(a.fought and b.fought,"and has a battle")

-- ------- what may go wrong

a,b=meet(15,1,function(_,s) s.lose=5 end)
T.check(other[s and server.results[0]]==server.results[1],"answers that get lost are asked for again")
a,b=meet(15,2,function(_,s) s.left=1 end)
T.check(server.results[0]=="win" or server.results[1]=="win","whoever stays wins")
a,b=meet(15,1,function(games) games[1].sleepy=true end)
T.check(a.fought and #a.own==3,"one who doesn't choose gets the first three")
a,b=meet(15,1,function(games) games[2].slow=true end)
T.check(other[server.results[0]]==server.results[1],"one who never gives an order still fights to the end: "..tostring(server.results[0]))
a,b=meet(15,1,function(_,s) s.over=3 end)
T.check(other[server.results[0]]==server.results[1] and a.battle.turn<=3,"the server's time ends both")
for what,change in pairs({
  ["a banned one"]=function(team) team[2].id=150 end,["a level above the rules"]=function(team) team[1].level=100 end,
  ["a species twice"]=function(team) team[2].id=team[1].id end,["a move that isn't one"]=function(team) team[1].moves[1].id=900 end,
  ["an Ability that isn't its own"]=function(team) team[1].ability=25 end,["too few"]=function(team) team[3]=nil team[4]=nil team[5]=nil team[6]=nil end}) do
  a,b=meet(15,1,function(_,s)
    s.change=function(team,own)
      if own==1 then return team end
      local bad={}
      for i,mon in ipairs(team) do
        bad[i]={}
        for k,v in pairs(mon) do bad[i][k]=v end
        bad[i].moves={}
        for j,m in ipairs(mon.moves) do bad[i].moves[j]={id=m.id} end
      end
      change(bad)
      return bad
    end
  end)
  T.check(server.results[0]=="void" or server.results[1]=="void","turns away "..what)
end
do
  local function mods(registry,value)
    local manifest={id="m",version="1",affects_link=false}
    local loader={mods={m={manifest=manifest}},content={[registry]={ops={x={{owner="m",op="patch",value=value}}}}}}
    function loader:status() return {loaded={manifest}} end
    return loader
  end
  for registry,value in pairs({pokemon={baseStats={hp=255}},moves={pp=64},items={effect="x"}}) do
    server=Server.new()
    Link.transport=server.transport
    local g=Cast.game(cart,"Hilbert",{495,498,501},function() return true end)
    g.pick,g.mods=function() return 1 end,mods(registry,value)
    T.eq(slots(g,0x1ba,15,1)[1],2,"no team with a mod of "..registry)
    Cast.run({g},function() Matchup.open(g,15,false) end,function() server.now=server.now+1 end)
    local sought=false
    for _,route in ipairs(server.asked) do sought=sought or route=="live/seek" end
    T.check(not sought and not g.fought and said(g,"Mods that change link play"),"and no search either")
  end
  local old=setmetatable({archive=function(_,path) assert(path~="a/1/0/5","Missing or damaged battle rule data. Please re-import Black.") end},{__index=cart})
  local g=Cast.game(cart,"Hilbert",{495,498,501},function() return true end)
  g.cart,g.pick=old,function() return 1 end
  T.eq(slots(g,0x1ba,15,1)[1],2,"no team without the rules")
  T.check(said(g,"Missing or damaged battle rule data"),"an older import is named")
  a,b=meet(15,1,function(games) games[1].mods=mods("sprites",{png="a"}) end)
  T.check(a.fought and b.fought,"a mod of pictures may stay on")
end
server=nil
alone=Cast.game(cart,"Hilbert",{495,498,501},function() return true end)
alone.pick=function(_,s) return 1 end
server=Server.new()
Link.transport=server.transport
alone.quit=true
Cast.run({alone},function(g) Matchup.open(g,15,false) end,function() server.now=server.now+1 end)
T.check(server.stopped==1 and said(alone,"Quit searching"),"the search can be left")
alone.pick,alone.quit=function() return 1 end,nil
Link.transport={begin=function() return {status="error",err="offline"} end,poll=function(_,h) return h end,release=function() end}
Cast.run({alone},function(g) Matchup.open(g,15,false) end,function() server.now=server.now+1 end)
T.check(said(alone,"Communication error"),"a server that isn't there is said")

T.finish("Black Random Matchup")
