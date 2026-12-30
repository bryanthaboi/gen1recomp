-- Battle Competition on the main menu, banks 4 and 210. The server holds one
-- each week for the Pokémon in the Battle Box.
local Contests=require("src.online.global.Contests")
local Link=require("src.core.game5.global.Link")
local Matchup=require("src.core.game5.global.Matchup")
local Regulation=require("src.core.game5.battle.Regulation")
local Scenes=require("src.core.game5.Scenes")
local Services=require("src.core.game5.menu.Services")
local Strings=require("src.core.Strings")
local Train=require("src.core.game5.activities.WifiTrain")
local Wait=require("src.core.game5.global.Wait")
local Competition={}
local menu,wifi,first=4,210,15
local info=Strings.source("A competition is held every weekend, from Friday to Monday. The kind of battle changes each time.\fOnly the Pokémon in your Battle Box take part. They stay there until the competition is over.\fYou can meet the same Trainer three times.")
local closed=Strings.source("Battle Competitions are not available right now.")
local opens,closes=Strings.source("Opens in %s"),Strings.source("Closes in %s")
local days,hours,minutes=Strings.source("%d days"),Strings.source("%d h"),Strings.source("%d min")
local place=Strings.source("Place: %d of %d")
local before=Strings.source("Last time: %s")

local function text(g,id,from)
  return (g.text:get(from or wifi,id):gsub("\n?{be01:0}\n?","\f"):gsub("{.-}",""):gsub("\f$",""))
end
local function row(g,id,from) return (text(g,id,from):gsub("%s*[\n\f]%s*"," ")) end

local function trouble(g) g:say((g.text:get(471,8,true):gsub("{.-}",""))) end

local function span(seconds)
  if seconds>=2*86400 then return Strings.get(days):format(math.floor(seconds/86400)) end
  if seconds>=7200 then return Strings.get(hours):format(math.floor(seconds/3600)) end
  return Strings.get(minutes):format(math.max(1,math.floor(seconds/60)))
end

local function kind(g,rule) return row(g,2+rule) end

local function busy(g,line,work) return Wait.run(g,row(g,4,179),row(g,line),work) end

local function lock(g,on)
  local box=g.player.battleBox
  if not box or (box.locked==true)==on then return true end
  local was=box.locked
  box.locked=on or nil
  if Link.write(g) then return true end
  box.locked=was
  return false
end

-- The Battle Box is free again once its competition is over.
local function follow(g,on)
  local taking=on.own~=nil and not on.own.out
  local held=require("src.core.game5.Storage").locked(g.player)
  if held~=taking and lock(g,taking) and held then
    if not on.own then g:say(text(g,80)) end
    g:say(text(g,81))
  end
end

local function look(g,line)
  local contests=Contests.new(Link.terminal(g),5,g)
  local features=busy(g,line,function() return contests.terminal:features() end)
  if not features then return trouble(g) end
  if not features.contests then return g:say(Strings.get(closed)) end
  local on=busy(g,line,function() return contests:now() end)
  if not on then return trouble(g) end
  follow(g,on)
  return on,contests
end

local function standing(g,own)
  local rows=Matchup.numbers(g,own.card)
  if own.rank then rows[#rows+1]=Strings.get(place):format(own.rank,own.of) end
  return rows
end

local function times(on)
  return on.opens>0 and Strings.get(opens):format(span(on.opens)) or Strings.get(closes):format(span(on.closes))
end

local function join(g,on,contests)
  Services.choose(g,row(g,4,179),{kind(g,on.rule),times(on)})
  g:say(text(g,9,menu))
  if Services.choose(g,row(g,4,179),{row(g,7,menu),row(g,6,menu)})~=1 then return end
  if Matchup.closed(g) then return end
  local rule=Regulation.read(g.cart,first+on.rule)
  local mons=g.player.battleBox and g.player.battleBox.mons or {}
  if #mons==0 then return g:say(text(g,97)) end
  if not rule:fits(mons) then return g:say(text(g,73)) end
  if not g:ask(text(g,65)) then return end
  local team={}
  for i,mon in ipairs(mons) do team[i]=Matchup.entry(rule,mon) end
  if not Matchup.build(g,rule,team) then return g:say(text(g,71)) end
  local got,why=busy(g,70,function() return contests:enter(on.id,team) end)
  if not got or not got.own then
    if why=="over" then return g:say(text(g,109)) end
    return trouble(g)
  end
  if not lock(g,true) then return trouble(g) end
  g:say(text(g,72))
end

local function withdraw(g,on,contests)
  if not g:ask(text(g,83),true) or not g:ask(text(g,84),true) then return end
  local got=busy(g,107,function() return contests:withdraw(on.id) end)
  if not got then return trouble(g) end
  lock(g,false)
  g:say(text(g,81))
end

local function battle(g,on,contests)
  if on.opens>0 then return g:say(text(g,96)) end
  local rule=Regulation.read(g.cart,first+on.rule)
  local p,title=g.player,kind(g,on.rule)
  repeat
    if Matchup.closed(g) then return end
    local mine=Matchup.build(g,rule,on.own.team)
    if not mine then return g:say(text(g,71)) end
    local got,why=Matchup.search(g,title,contests,{mode="contest",look=Train.look(p),line=Train.line(p,1)})
    if not got then
      if why=="closed" then g:say(text(g,80)) elseif why then trouble(g) end
      return
    end
    g:say(text(g,87))
    local result=Matchup.meet(g,rule,contests,got,mine)
    local card,counted=busy(g,70,function() return contests:finish(got.match,result=="gone" and "win" or result) end)
    Link.write(g)
    if result=="gone" or result=="void" then trouble(g) end
    if card and counted then Services.choose(g,title,standing(g,{card=card})) end
  until not g:ask(text(g,92))
end

local function visit(g)
  local on,contests=look(g,91)
  if not on then return end
  if not on.own then return join(g,on,contests) end
  if on.own.out then return g:say(text(g,110)) end
  while true do
    g:say(text(g,74))
    local pick=Services.choose(g,kind(g,on.rule),{row(g,75),row(g,76),row(g,77)})
    if pick==1 then battle(g,on,contests)
    elseif pick==2 then withdraw(g,on,contests) end
    if pick~=1 then return end
    on,contests=look(g,91)
    if not on or not on.own or on.own.out then return end
  end
end

local function card(g)
  local on=look(g,54)
  if not on then return end
  if not on.own and not on.last then return g:say(text(g,111)) end
  local rows={}
  if on.own then
    rows={kind(g,on.rule),on.own.out and row(g,110) or times(on)}
    if not on.own.out then for _,line in ipairs(standing(g,on.own)) do rows[#rows+1]=line end end
  end
  if on.last then
    rows[#rows+1]=Strings.get(before):format(kind(g,on.last.rule))
    for _,line in ipairs(standing(g,on.last)) do rows[#rows+1]=line end
  end
  Services.choose(g,g.player.name,rows)
end

function Competition.run(g)
  local kept,season=g.player,g.season
  g.player,g.season=assert(g.continue),g.continue.season
  g.home="competition"
  Scenes.cover(g,"titlesave",6)
  g:scene("competition")
  Scenes.reveal(g,6)
  local ok,err=pcall(function()
    g:say(text(g,0,menu))
    while true do
      local pick=Services.choose(g,row(g,4,179),{row(g,2,menu),row(g,4,menu),row(g,5,menu),row(g,6,menu)})
      if pick==1 then visit(g)
      elseif pick==2 then card(g)
      elseif pick==3 then g:say(Strings.get(info))
      else break end
    end
  end)
  g.home,g.service=nil,nil
  g.player,g.season=kept,season
  if not ok then error(err,0) end
  Scenes.cover(g,"competition",6)
  g:scene("title")
  Scenes.reveal(g,6)
end

return Competition
