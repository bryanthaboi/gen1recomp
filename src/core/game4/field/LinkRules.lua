-- The Cups of the wireless Colosseum: their rules, their names, the window that
-- lists them and whether a party can form a team. From battle_regulation.c,
-- link_ruleset_data.c and battle_regulation_menu.c.
local Binary=require("src.import.gen5.Binary")
local Species=require("src.core.game4.Species")
local LinkRules={}

-- name is the message in bank 182. height and weight are limits in dex units
-- (0.1 m and 1 kg): negative for at most, positive for at least. evolved,
-- special, species and items say whether those are allowed. two allows two
-- special Pokémon, and no Soul Dew.
local function cup(name,count,level,total,height,weight,evolved,special,two)
  return {name=name,count=count,level=level,total=total,height=height,weight=weight,
    evolved=evolved,special=special,species=false,items=false,two=two}
end
local cups={
  [0]=cup(83,3,50,0,0,0,true,false),cup(84,3,30,80,-20,-20,false,false),cup(85,3,5,0,0,0,false,false),
  cup(86,3,50,0,0,-99,false,false),cup(87,4,50,0,0,0,true,false),
  [6]=cup(83,3,50,0,0,0,true,false),[7]=cup(88,3,100,0,0,0,true,false),[8]=cup(89,3,100,0,0,-99,false,false),
  [9]=cup(90,4,100,0,0,0,true,false),[10]=cup(91,4,200,0,0,0,true,false),[11]=cup(92,4,100,0,0,0,true,true,true),
}
LinkRules.cups=cups

function LinkRules.name(game,index)
  local rules=cups[index]
  return rules and game.dialogue:message(182,rules.name,nil,true) or ""
end

-- ------- who may take part

local function ids(list) local out={} for _,id in ipairs(list) do out[id]=true end return out end
local mythical=ids{151,251,385,386,489,490,491,492,493}
-- GetEggSpecies: these don't count as evolved, though they have a baby form.
local own=ids{185,183,122,113,143,226,202,315,358}

local function banned(cart,species)
  local list=Binary.reader(cart:table("frontier.banned"))
  for at=0,list.size-2,2 do if list.u16(at)==species then return true end end
  return false
end
-- The Spiky-eared Pichu stays out of the Frontier as well.
local function special(cart,mon)
  return banned(cart,mon.species) or mon.species==172 and mon.form==1
end

local function allowed(cart,rules,mon)
  if mon.level>rules.level or mon.egg then return false end
  if not rules.evolved and not own[mon.species] and cart:baby(mon.species)~=mon.species then return false end
  local function within(limit,member,scale)
    if limit==0 then return true end
    local value=Binary.reader(cart:member("a/0/7/4",member)).u32(4*Species.base(mon.species))
    if limit>0 then return value>=limit*scale end
    return value<=-limit*scale
  end
  if not within(rules.height,0,1) or not within(rules.weight,1,10) then return false end
  if rules.two then return not mythical[mon.species] end
  return rules.special or not special(cart,mon)
end

-- Whether count of them stay within so many levels together.
local function fits(levels,count,total)
  table.sort(levels)
  local sum=0
  for i=1,count do sum=sum+levels[i] end
  return sum<=total
end

-- BattleRegulation_CheckParty: 0 if a team is possible, 1 if too few qualify,
-- 2 if they have too many levels together. Then the number the message names.
function LinkRules.check(cart,index,party)
  -- The last double Cup has no rules in the original, so it only counts.
  if index==10 then
    local able=0
    for _,mon in ipairs(party) do if not mon.egg then able=able+1 end end
    if able<2 then return 1,2 end
    return 0
  end
  local rules=cups[index]
  if not rules then return 0 end
  local team={}
  for i,mon in ipairs(party) do team[i]=allowed(cart,rules,mon) and mon or false end
  -- Of two that are the same, the lower level stays out.
  for i=1,#team-1 do
    for j=i+1,#team do
      if team[i] and team[j] and team[i].species==team[j].species then
        if team[i].level>team[j].level then team[i]=false else team[j]=false end
      end
    end
  end
  local levels,specials={},0
  for _,mon in ipairs(team) do
    if mon then
      if rules.two and banned(cart,mon.species) then specials=specials+1 end
      if not (rules.two and banned(cart,mon.species) and specials>2) then levels[#levels+1]=mon.level end
    end
  end
  if #levels<rules.count then return 1,rules.count end
  if rules.total>0 and not fits(levels,rules.count,rules.total) then return 2,rules.total end
  return 0
end

-- ------- the window with the rules

-- The nine values, as message numbers of bank 182 and what goes into them.
function LinkRules.values(rules)
  local floor,abs=math.floor,math.abs
  local out={{102,{tostring(rules.count)}},{103,{tostring(rules.level)}},
    rules.total==0 and {114} or {104,{tostring(rules.total)}}}
  local inches=floor((floor(abs(rules.height)*10000/254)+5)/10)
  out[4]=inches==0 and {114} or {rules.height<0 and 105 or 106,
    {tostring(floor(inches/12)),("%02d"):format(inches%12)}}
  local pounds=floor((abs(rules.weight)*220462+50000)/100000)
  out[5]=pounds==0 and {114} or {rules.weight<0 and 107 or 108,{tostring(pounds)}}
  out[6]={rules.evolved and 109 or 110}
  out[7]={rules.two and 115 or rules.special and 109 or 110}
  out[8]={rules.species and 109 or 110}
  out[9]={rules.items and 111 or 112}
  return out
end

-- 24 by 19 tiles at (4,2), so its last line stays above the lower edge.
local function window(hud,game,index)
  local rules=cups[index]
  local font,text=hud.regular,game.dialogue
  hud:window(32,16,192,152)
  font:draw(text:message(182,113,{LinkRules.name(game,index)},true),89,16)
  for i,value in ipairs(LinkRules.values(rules)) do
    local y=17+15*i
    font:draw(text:message(182,92+i,nil,true),34,y)
    font:draw(text:message(182,value[1],value[2],true),32+191,y,{align="right"})
  end
end

-- It stands over the field until A, B or a touch.
local Window={overField=true}
Window.__index=Window
LinkRules.Window=Window
function LinkRules.show(game,index,done)
  if not cups[index] then return done() end
  game.menu=setmetatable({game=game,index=index,done=done},Window)
  game.fieldPanel=true
end

function Window:keypressed(key)
  if key~="z" and key~="x" then return end
  self.game.menu=nil
  self.done()
end
function Window:mousepressed() self:keypressed("z") end
function Window:update() end
function Window:draw()
  local game=self.game
  if game.dualScreen then
    require("src.core.game4.FieldMenu").drawLower(game)
    game:screen(1)
  end
  window(game.hud,game,self.index)
end

return LinkRules
