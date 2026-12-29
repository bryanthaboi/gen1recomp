-- The line under "X used Y!". Rules.attack gives a message number, who it is
-- about and a value; here it gets its names and the wording for the side.
local Font = require("src.core.game4.Font")
local Holding = require("src.core.game4.battle.Holding")
local Rules = require("src.core.game4.battle.Rules")
local Report = {}

-- Messages naming both sides come in groups of seven.
local function pairing(battle,first,second)
  local a,b=battle:side(first),battle:side(second)
  if a==0 then return b end
  return (a==1 and 3 or 5)+(b==0 and 0 or 1)
end

local function ability(battle,mon) return Rules.message(battle.cart,720,mon.ability) end
local function moveName(battle,id) return Rules.message(battle.cart,750,id) end

-- Each returns which wording to use and the names. r has user, target, move,
-- subject and value. Any other number is about the subject, with the value.
local forms={}
local function form(ids,fn) for _,id in ipairs(ids) do forms[id]=fn end end

form({427,428,720,774,779,780,799,818},function() return 0 end)
form({46,448},function(_,r) return 0,tostring(r.value) end)
form({345,836},function(b,r) return b:side(r.user),{r.user.name,r.value} end)
form({366},function(b,r) return b:side(r.target),{r.target.name,moveName(b,r.value) or ""} end)
form({503},function(b,r) return pairing(b,r.user,r.subject),{r.user.name,r.subject.name} end)
form({628},function(b,r)
  return pairing(b,r.subject,r.user),{r.subject.name,ability(b,r.subject),r.user.name,r.move.name}
end)
form({714},function(b,r) return b:side(r.target),{r.target.name,ability(b,r.target),r.move.name} end)
form({235,248,255},function(b,r) return pairing(b,r.target,r.user),{r.target.name,r.user.name} end)
form({417,432,545},function(b,r) return pairing(b,r.user,r.target),{r.user.name,r.target.name} end)
form({21,644,647,653,656,659,689,704,734},function(b,r)
  return b:side(r.target),{r.target.name,ability(b,r.target),r.value}
end)
form({50,66,88,123,707},function(b,r)
  return pairing(b,r.target,r.user),{r.target.name,ability(b,r.target),r.user.name}
end)
form({190,194,198},function(b,r) return b:isAlly(r.user) and 0 or 1,r.move.name end)
form({1093},function(b,r) return b:side(r.subject),{r.subject.name,ability(b,r.subject),r.value} end)
form({398},function(b,r)
  return b:side(r.target),{r.target.name,moveName(b,tonumber(r.target.volatile.lastMove)),tostring(r.value)}
end)

-- Joins messages into one text. Each gets the window, which holds two rows, to
-- itself: one of a single row is followed by an empty one. Also returns how
-- many windows each fills.
function Report.pages(battle,texts)
  local counts={}
  if #texts==0 then return nil,counts end
  battle.fieldFont=battle.fieldFont or (battle.hud and battle.hud.font) or Font.new(battle.cart,1)
  for i,text in ipairs(texts) do
    local rows=#battle.fieldFont:wrap(text,216)
    counts[i]=math.ceil(rows/2)
    if i<#texts and rows%2==1 then texts[i]=text.."\n" end
  end
  return table.concat(texts,"\n"),counts
end

-- The text of every message and, beside it, the message itself. One that is
-- made of others gives way to them.
function Report.lines(battle,lines,r,texts,told)
  texts,told=texts or {},told or {}
  for _,line in ipairs(lines) do
    local id=line[2]
    if type(id)=="table" and id.lines then Report.lines(battle,id.lines,r,texts,told)
    else
      local text=Report.line(battle,id,{user=r.user,target=r.target,move=r.move,subject=line[3],value=line[4]})
      if text then texts[#texts+1],told[#told+1]=text,line end
    end
  end
  return texts,told
end

function Report.line(battle,id,r)
  if type(id)=="table" and id.lines then return (Report.pages(battle,(Report.lines(battle,id.lines,r)))) end
  if type(id)=="table" and id.text then return id.text end
  if type(id)=="table" then
    local of=id.of
    local offset=of and (of.hp and battle:side(of) or pairing(battle,of[1],of[2])) or 0
    return battle:_text(id.id+offset,id.names)
  end
  if type(id)~="number" then return nil end
  if type(r.value)=="string" then r.value=Rules.statName(battle.cart,r.value) end
  if forms[id] then
    local offset,names=forms[id](battle,r)
    return battle:_text(id+offset,names)
  end
  return battle:_text(id+battle:side(r.subject),r.subject and {r.subject.name,r.value} or nil)
end

-- Why a Pokémon did not get to use its move.
function Report.refusal(battle,user,words,id,name)
  if type(id)=="table" then return id.text end
  if id==609 or id==613 or id==616 or id==1001 then return battle:_text(id+battle:side(user),{user.name,name},words) end
  if id==911 then
    local _,bound=Holding.locked(user)
    return battle:_text(id,{user.holds and Holding.name(battle.cart,user.holds.id),bound and bound.name},words)
  end
  if id==1057 then
    return battle:_text(id+battle:side(user),{user.name,Rules.message(battle.cart,750,377),name},words)
  end
  return battle:_text(id+((id==797 or id==823) and 0 or battle:side(user)),user.name,words)
end

return Report
