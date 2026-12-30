-- Random Matchup, overlay 21 command 0x164 with bank 210.
local Caps=require("src.online.union.Caps")
local Duel=require("src.core.game5.battle.Duel")
local Exchange=require("src.battle.duel.Exchange")
local Link=require("src.core.game5.global.Link")
local Live=require("src.online.global.Live")
local Phrases=require("src.core.game5.script.Phrases")
local Regulation=require("src.core.game5.battle.Regulation")
local Services=require("src.core.game5.menu.Services")
local Strings=require("src.core.Strings")
local Train=require("src.core.game5.activities.WifiTrain")
local Wait=require("src.core.game5.global.Wait")
local Matchup={}
local bank,first=210,15

local function words(g,id,name,from)
  return (g.text:get(from or bank,id):gsub("{0100:0}",function() return name end):gsub("{.-}",""))
end
local function flat(s) return (s:gsub("%s*\n%s*"," ")) end
local function row(g,id,name,from) return flat(words(g,id,name,from)) end

-- Changed numbers of Pokémon, moves or items would set the two games apart,
-- and an older import has no rules.
local function closed(g)
  if Caps.gameplayMods(g) then
    g:say(Strings.get(Caps.MODS_TEXT))
    return true
  end
  local ok,why=pcall(g.cart.archive,g.cart,Regulation.archive)
  if not ok then g:say((tostring(why):gsub("^.-:%d+: ",""))) end
  return not ok
end

-- ------- the team

local function members(g,box)
  local own=g.player.battleBox
  return box and (own and own.mons or {}) or g.player.party
end

-- Command 0x1ba: 0 for the party, 1 for the Battle Box, 2 to go back and 3 for
-- a team that the rules turn away.
function Matchup.team(g,kind)
  if closed(g) then return 2 end
  local rule=Regulation.read(g.cart,kind)
  local pick=1
  if #members(g,true)>0 then
    g:say(words(g,113,nil,209))
    pick=Services.choose(g,"",{row(g,102,nil,209),row(g,103,nil,209)})
    if not pick then return 2 end
  end
  return rule:fits(members(g,pick==2)) and pick-1 or 3
end

-- Command 0x1b9: the species that a rule turns away and the player knows.
function Matchup.banned(g,kind)
  local out={}
  local mons=Regulation.read(g.cart,kind).mons
  for id=1,649 do if mons[id] and g.player.seen[tostring(id)] then out[#out+1]=id end end
  return out
end

-- Both games build both teams from what the server passed on.
local kept={"id","form","item","pid","otId","otSecret","friendship","ability","abilitySlot","gender","nature","shiny",
  "ivs","evs","iv"}
local function entry(rule,mon)
  local out={level=rule:levelOf(mon),moves={}}
  for _,key in ipairs(kept) do
    out[key]=type(mon[key])=="table" and {unpack(mon[key],1,6)} or mon[key]
  end
  for i,move in ipairs(mon.moves) do out.moves[i]={id=move.id,pp=move.pp,ppUps=move.ppUps} end
  return out
end

local function build(g,rule,team)
  local out={}
  for i,one in ipairs(team) do
    if type(one)~="table" or type(one.level)~="number" or one.level%1~=0 or one.level<1
        or rule:levelOf(one)~=one.level then return end
    local ran,mon=pcall(Train.build,g.battle.data,one,one.level)
    if not ran or not mon then return end
    mon.nickname=nil
    out[i]=mon
  end
  return rule:fits(out) and out or nil
end
Matchup.closed,Matchup.entry,Matchup.build=closed,entry,build

-- ------- waiting, with a way out

local Search=setmetatable({},{__index=Wait})
function Search.press(g,key)
  if key=="b" then return g:resume({quit=true}) end
end
function Search.tap(g,x,y)
  if y>=168 and x>=184 then return g:resume({quit=true}) end
end
function Search.draw(g)
  Wait.draw(g)
  g.options.buttons:draw(g.text:get(9,66),184,168,72,false,true)
end

local function search(g,title,live,wish)
  local job=Link.job(function() return {live:seek(wish)} end)
  while true do
    local got=Services.open(g,Search,{title=title,line=row(g,33),job=job})
    if not got.quit then return unpack(got,1,2) end
    if g:ask(words(g,35)) then
      live.terminal:cancel()
      Wait.run(g,title,row(g,42),function() return live:stop() end)
      return
    end
  end
end

-- ------- a battle

local function names(g,team)
  local out={}
  for i,mon in ipairs(team) do out[i]=("%s   Lv. %d"):format(g.battle:label(mon),mon.level) end
  return out
end

function Matchup.greeting(g,line)
  if type(line)~="table" or type(line.words)~="table" then return end
  local ran,said=pcall(function()
    assert(line.number<Phrases.sentences(g.text,line.bank))
    return Phrases.text(g.text,{kind=line.bank,id=line.number,line.words[1],line.words[2]})
  end)
  return ran and said or nil
end

local function numbers(g,card)
  return {row(g,8).."  "..card.rating,row(g,10).."  "..card.battles,row(g,12).."  "..card.wins,row(g,14).."  "..card.losses}
end

local function show(g,name,rows) Services.choose(g,row(g,7,name),rows) end

-- Which ones fight, in order. The first ones that are left when time is up.
local Choice={}
local function choose(g,rule,team,exchange,title,rival)
  local clock=exchange.link.live.clock
  local till=clock()+rule.pick
  local picked,taken={},{}
  local function ask(heading,rows)
    return Services.open(g,Choice,{title=heading,rows=rows,index=1,taken=#picked,till=till,clock=clock,link=exchange.link})
  end
  ask(title,rival)
  local count=math.min(rule.most,#team)
  while #picked<count do
    local rows=names(g,team)
    for order,i in ipairs(picked) do rows[i]=order..". "..rows[i] end
    local i=ask(row(g,36),rows)
    if i=="late" then
      for n=1,#team do if not taken[n] and #picked<count then picked[#picked+1],taken[n]=n,true end end
    elseif not i then
      if #picked>0 then taken[table.remove(picked)]=nil end
    elseif not taken[i] then picked[#picked+1],taken[i]=i,true end
  end
  return picked
end

local function plain(g,call)
  local s=g.service
  s.screen=nil
  call()
  if g.service==s then s.screen=Choice end
end
function Choice.press(g,key) plain(g,function() Services.press(g,key) end) end
function Choice.tap(g,x,y) plain(g,function() Services.tap(g,x,y) end) end
function Choice.draw(g)
  plain(g,function() Services.draw(g) end)
  g.small:draw(tostring(math.max(0,g.service.till-g.service.clock())),168,6,g.options.ink[8])
end
function Choice.release() end
function Choice.update(g)
  local s=g.service
  s.link:beat()
  if s.clock()>=s.till then g:resume("late") end
end

local function chosen(rule,team,picked)
  local count,out,seen=math.min(rule.most,#team),{},{}
  if type(picked)~="table" or #picked~=count then return end
  for i,at in ipairs(picked) do
    if type(at)~="number" or not team[at] or seen[at] then return end
    seen[at],out[i]=true,team[at]
  end
  return out
end

-- Answers "win", "lose", "draw", "gone", "lost" or "void".
local function meet(g,rule,live,got,mine)
  local theirs=build(g,rule,got.rival.team)
  if not theirs then return "void" end
  local rival=got.rival
  local lines=numbers(g,rival.card)
  local said=Matchup.greeting(g,rival.line)
  if said then lines[#lines+1]=flat(said) end
  for _,line in ipairs(names(g,theirs)) do lines[#lines+1]=line end
  local exchange=Exchange.new(live:link(got.match),got.seat)
  local picked={}
  if rule.pick>0 then picked=choose(g,rule,mine,exchange,row(g,7,rival.name),lines)
  else for i=1,#mine do picked[i]=i end end
  exchange:put(0,{team=picked})
  local answer,why=Wait.run(g,row(g,7,rival.name),row(g,43),function()
    while true do
      local choice,over=exchange:take()
      if choice then return choice end
      if over~="waiting" then return nil,over end
      coroutine.yield()
    end
  end)
  if not answer then return why=="gone" and "gone" or "void" end
  local own,other=chosen(rule,mine,picked),chosen(rule,theirs,answer.team)
  if not other then return "void" end
  local party=g.player.party
  g.player.party=own
  local trainer={id=0,name=rival.name,class=Train.class(rival.look),quotes={},party=other,format=rule.format}
  local ran,result=pcall(g.fight,g,"trainer",Duel.options(exchange,got.seed,trainer,rule.format,rule.turn>0 and rule.turn or nil))
  g.player.party=party
  if not ran then error(result,0) end
  require("src.online.global.Tally").battle(5,g.player,"far",result)
  if result=="win" or result=="lose" or result=="draw" or result=="gone" then return result end
  return "void"
end

Matchup.search,Matchup.numbers,Matchup.meet=search,numbers,meet

local modes={"free","rating"}
local function launch(g,rule,box,mode)
  local p,live=g.player,Live.new(Link.terminal(g),5,g)
  local title=row(g,mode-1)
  local function trouble() g:say((g.text:get(471,8,true):gsub("{.-}",""))) end
  local function record(card) show(g,p.name,numbers(g,card)) end
  local place=rule.id-first
  if mode==2 then
    local card=Wait.run(g,title,row(g,24),function() return live:card(place) end)
    if not card then return trouble() end
    record(card)
  end
  repeat
    if closed(g) then return end
    local wish={rule=place,mode=modes[mode],look=Train.look(p),line=Train.line(p,1),team={}}
    for i,mon in ipairs(members(g,box)) do wish.team[i]=entry(rule,mon) end
    local mine=assert(build(g,rule,wish.team),"a team that the counter let in")
    local got,why=search(g,title,live,wish)
    if not got then
      if why then trouble() end
      return
    end
    g:say(words(g,34))
    local result=meet(g,rule,live,got,mine)
    local ended=result=="gone" and "win" or result
    local card,counted=Wait.run(g,title,row(g,37),function() return live:finish(got.match,ended) end)
    if result=="gone" or result=="void" then trouble() end
    if mode==2 and card and counted then record(card) end
  until not g:ask(words(g,38))
end

function Matchup.open(g,kind,box)
  if closed(g) then return end
  local rule=Regulation.read(g.cart,kind)
  if not rule:fits(members(g,box)) then return end
  while true do
    g:say(words(g,25))
    local mode=Services.choose(g,"",{row(g,27),row(g,28),row(g,29)})
    if mode==1 or mode==2 then
      g:say(words(g,mode==1 and 26 or 41))
      return launch(g,rule,box,mode)
    end
    if g:ask(words(g,30)) then return end
  end
end

-- ------- with a friend

-- The rules of bank 209, 60 to 65: four formats without restrictions, then the
-- same with the flat rule.
function Matchup.friendly(rule) return rule<4 and 5+rule or 20+rule end

-- Answers the rules, what the other game hears of the team, and the team, or
-- nil when the player goes back.
function Matchup.gather(g,rule)
  if closed(g) then return end
  local own=Regulation.read(g.cart,Matchup.friendly(rule))
  local box=false
  if #members(g,true)>0 then
    g:say(words(g,113,nil,209))
    local pick=Services.choose(g,"",{row(g,102,nil,209),row(g,103,nil,209)})
    if not pick then return end
    box=pick==2
  end
  local team={}
  for _,mon in ipairs(members(g,box)) do if own:allows(mon) then team[#team+1]=mon end end
  if #team<own.least then return g:say(words(g,104,nil,209)) end
  if rule>=4 then
    g:say(words(g,own.most==3 and 146 or own.most==4 and 147 or 148,nil,209))
    local party=g.player.party
    g.player.party=members(g,box)
    local ran,order=pcall(require("src.core.game5.menu.Entry").pick,g,own.most,function(mon) return not own:allows(mon) end)
    team={}
    if ran and order then for i,at in ipairs(order) do team[i]=g.player.party[at] end end
    g.player.party=party
    if not ran then error(order,0) end
    if not order then return end
  end
  local out={}
  for i,mon in ipairs(team) do out[i]=entry(own,mon) end
  local mine=build(g,own,out)
  if not mine then return g:say(words(g,104,nil,209)) end
  return own,out,mine
end

-- Answers how it ended, "win", "lose", "draw", or anything else when it counts
-- for nothing.
function Matchup.friend(g,own,live,got,mine)
  local result=meet(g,own,live,got,mine)
  local ended=result=="gone" and "win" or result
  local card,counted=Wait.run(g,row(g,7,got.rival.name),row(g,37),function() return live:finish(got.match,ended) end)
  if result=="gone" then g:say(words(g,68,nil,209)) elseif result=="void" then g:say((g.text:get(471,9,true):gsub("{.-}",""))) end
  return card and counted and ended or "void"
end

return Matchup
