-- The Battle Competition of the main menu: entering with the Battle Box, two games that meet, and leaving.
local path=os.getenv("BLACK_ROM")
if not path then print("[skip] Black's Battle Competition (set BLACK_ROM)") return end
love=require("tests.love_stub")
local T=require("tests.harness")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Cast=require("tests.gen5._black_matchup")
local Caps=require("src.online.union.Caps")
local Competition=require("src.core.game5.global.Competition")
local Link=require("src.core.game5.global.Link")
local Live=require("src.online.global.Live")
local Scenes=require("src.core.game5.Scenes")
local Server=require("tests.gen4.support.live")
Scenes.cover,Scenes.reveal=function() end,function() end

local server
local fresh=Live.new
Live.new=function(...)
  local live=fresh(...)
  live.clock=function() return server.now end
  return live
end
local function numbers(seed) return function(n) seed=seed*48271%2147483647 return seed%n+1 end end
local function game(name,ids,seed)
  local roll=numbers(seed)
  local g=Cast.game(cart,name,{495},function(g,what,subject)
    if what=="ask" then
      if g.refuse and subject:find(g.refuse,1,true) then return false end
      return not subject:find("ontinue",1,true)
    end
    if what=="commands" then return 1 end
    return roll(subject.count)
  end)
  g.version="black"
  g.font.width=function(_,s) return #s*6 end
  g.player.battleBox={mons={}}
  for i,id in ipairs(ids) do g.player.battleBox.mons[i]=g.battle:mon(id,60) end
  function g:scene(to) self.background=to end
  -- Each word names the row to choose; nothing left means Back.
  function g:pick(s)
    if not s.plain then return s.rows and roll(#s.rows) or 1 end
    local want=self.plan[1]
    for i,row in ipairs(s.rows) do
      if want and row==want then table.remove(self.plan,1) return i end
    end
  end
  return g
end
local function run(games,plans)
  for i,g in ipairs(games) do g.plan,g.lines,g.lists,g.continue=plans[i],{},{},g.player end
  Cast.run(games,Competition.run,function(step) if step%5==0 then server.now=server.now+1 end end)
end
local function said(g,words) return table.concat(g.lines,"|"):gsub("%s+"," "):find(words,1,true)~=nil end
local function listed(g,words)
  for _,s in ipairs(g.lists) do for _,row in ipairs(s.rows or {}) do if row:find(words,1,true) then return true end end end
  return false
end
local function text(bank,id) return (require("src.core.game5.Text").new(cart):get(bank,id):gsub("{.-}",""):gsub("%s*\n%s*"," ")) end
local visit,participate,battle,withdraw=text(4,2),text(4,7),text(210,75),text(210,76)

server=Server.new()
Link.transport,Link.write=server.transport,function() return true end
local a,b=game("Ann",{495,498,501,504},5),game("Bobby",{500,503,497,508},9)

server.contests=false
run({a},{{visit}})
T.check(said(a,"not available") and not a.player.battleBox.locked,"a server without competitions closes the counter")
server.contests=true

run({a},{{visit}})
T.check(listed(a,"Closes in 2 h") and not a.player.battleBox.locked,"looking takes nothing")

local mods=Caps.gameplayMods
Caps.gameplayMods=function() return true end
run({a},{{visit,participate}})
T.check(said(a,Caps.MODS_TEXT) and not a.player.battleBox.locked,"nobody enters with mods that change battles")
Caps.gameplayMods=mods

local full=a.player.battleBox.mons
a.player.battleBox.mons={}
run({a},{{visit,participate}})
T.check(not a.player.battleBox.locked,"an empty Battle Box can't enter")
a.player.battleBox.mons=full

server.opens=90000
run({a,b},{{visit,participate},{visit,participate}})
T.check(a.player.battleBox.locked and b.player.battleBox.locked,"both enter before it opens, and the Battle Boxes close")
run({a},{{visit,battle}})
T.check(not a.fought,"no battles yet")

server.opens=0
Caps.gameplayMods=function() return true end
run({a},{{visit,battle}})
T.check(said(a,Caps.MODS_TEXT) and not a.fought,"nor battles with such mods")
Caps.gameplayMods=mods

local party=a.player.party
run({a,b},{{visit,battle},{visit,battle}})
T.check(a.fought and b.fought and a.fought.name=="Bobby","they meet")
local ends={win="lose",lose="win",draw="draw"}
T.check(ends[server.results[0] or ""]==server.results[1],"with one result: "..tostring(server.results[0]))
T.check(a.player.party==party and #party==1 and a.background=="title" and not a.home,"and return to the title with the party as before")

run({a},{{visit,withdraw}})
T.check(not a.player.battleBox.locked,"giving up opens the Battle Box")
run({a},{{visit}})
T.check(not listed(a,participate),"and it can't be entered again")

server.last={rule=0,card={rating=1532,battles=4,wins=3,losses=1},rank=2,of=9}
run({b},{{text(4,4)}})
T.check(listed(b,"Place: 2 of 9") and listed(b,"1532"),"the last result has a place")
T.finish()
