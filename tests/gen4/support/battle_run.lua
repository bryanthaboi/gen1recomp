-- Plays a whole battle from one seed: who fights, what they know and every
-- choice the player makes. Returns what was shown, a line for each message
-- with the HP, status, stat stages and PP of everyone on the field.
-- It only uses the menus and the functions the menus call, so the same seed
-- can be played before and after a change to the battle code.
local Battle=require("src.core.game4.battle.Battle")
local Rules=require("src.core.game4.battle.Rules")
local Roster=require("src.core.game4.battle.Roster")
local Trainer=require("src.core.game4.battle.Trainer")
local Targets=require("src.core.game4.battle.Targets")
local Run={}

-- Moves that do more than plain damage. Half of all picks come from here.
Run.moves={2,3,4,6,14,18,20,23,24,28,29,31,34,35,36,39,40,41,43,44,45,46,47,48,49,50,51,52,53,
  61,62,67,69,71,73,74,75,76,77,78,79,81,82,83,84,85,86,87,93,95,97,99,100,101,102,103,105,106,
  108,109,111,113,115,116,118,120,122,123,125,128,132,133,134,137,138,139,141,144,145,146,148,
  153,154,155,158,163,171,172,173,174,175,178,180,182,184,186,191,193,204,205,208,209,212,213,
  214,219,222,227,228,229,230,235,239,240,242,247,261,268,269,270,279,281,297,300,310,316,317,
  331,333,341,346,352,355,369,372,373,389,397,423,426,436}
-- Both sides hit with each other's weather, so these are asked for often.
local often={240,182,205,270,89,228,18,46,369,120,57}
local abilities={4,6,7,9,11,12,13,14,15,18,19,20,21,22,26,27,28,30,33,38,39,41,43,47,48,49,50,51,56,
  61,62,65,66,67,68,69,71,72,75,76,77,83,87,92,99,101,113}
local held={74,80,214,229,155,157,149,158,217,238,239,243,249}
local bag={4,3,2,15,17,18,19,20,21,22,23,24,25,26,27,28,55,56,57,58,59,60,61,62,63}

local function generator(seed)
  local s=seed*2654435+97
  return function(low,high)
    if not low then s=(s*16807)%2147483647 return s/2147483647 end
    if not high then low,high=1,low end
    s=(s*16807)%2147483647
    return low+math.floor(s/2147483647*(high-low+1))
  end
end

local function pick(roll,list) return list[roll(#list)] end

local function someMoves(roll)
  local ids,seen={},{}
  for i=1,roll(10)==1 and roll(3) or 4 do
    local kind=roll(10)
    local id=kind<=2 and pick(roll,often) or kind<=7 and pick(roll,Run.moves) or roll(467)
    if id~=165 and not seen[id] then ids[#ids+1],seen[id]=id,true end
  end
  return #ids>0 and ids or {33}
end

local function record(cart,roll,level)
  local id=roll(493)
  local own=roll(6)>1
  level=math.max(1,level+roll(7)-4)
  -- Half of them are one point short of the next level.
  local near=roll(2)==1 and Rules.mon(cart,id,level).growth.u32((level+1)*4)-1 or nil
  return {species=id,level=level,experience=near,moves=someMoves(roll),pid=roll(0,2^31),
    gender=roll(0,1),ability=roll(2)==1 and pick(roll,abilities) or nil,
    item=roll(3)==1 and pick(roll,held) or nil,
    ivs={roll(0,31),roll(0,31),roll(0,31),roll(0,31),roll(0,31),roll(0,31)},
    status=roll(12)==1 and pick(roll,{"poison","burn","paralyze"}) or nil,
    ot=own and "Ethan" or "Rudy",otId=own and 12345 or 48926}
end

local function player(cart,roll,level)
  local p={name="Ethan",trainerId=12345,sprite=roll(2)==1 and 0 or 97,map=33,money=1000,
    party={},box={},seen={},caught={},flags={},settings={1,1,roll(0,1)},inventory={},
    badges=2,badgeSet={["0"]=true,["1"]=true}}
  for i=1,roll(6) do p.party[i]=record(cart,roll,level) end
  for _,id in ipairs(bag) do if roll(2)==1 then p.inventory[tostring(id)]=roll(3) end end
  return p
end

local function rearm(cart,roll,mon)
  if roll(3)==1 then return end
  mon.moves,mon.pp={},{}
  for i,id in ipairs(someMoves(roll)) do mon.moves[i]=Rules.move(cart,id,mon.pp) end
  if roll(2)==1 then mon.ability=pick(roll,abilities) end
  if roll(4)==1 then mon.item=pick(roll,held) Rules.hold(cart,mon,mon.item) end
end

local stats={"attack","defense","speed","specialAttack","specialDefense","accuracy","evasion"}
local function describe(b,mon)
  if not mon then return "-" end
  local out={mon.species,mon.level,mon.hp,mon.status or "",mon.sleep or "",mon.ability,mon.item or 0}
  for _,stat in ipairs(stats) do out[#out+1]=mon.stages[stat] or 0 end
  for _,move in ipairs(mon.moves) do out[#out+1]=move.id..":"..(mon.pp[move.key] or "") end
  return table.concat(out," ")
end

local function choose(b,roll)
  local panel=b.panel
  if panel then
    if panel.notice then panel.notice=nil end
    if panel.page=="learn" or panel.page=="forget" then
      return panel:keypressed(pick(roll,{"z","z","z","x","right","down"}))
    end
    local free={}
    for i,r in ipairs(b.player.party) do
      if Roster.eligible(r) and not b:isActiveSlot(i) then free[#free+1]=i end
    end
    if #free==0 or not b:switch(pick(roll,free),panel.forced) then
      if panel.forced then error("nobody can come in") end
      panel:_close()
    end
    return
  end
  if b.menu=="options" then b.cursor=roll(2) return b:_select() end
  -- Struggle has no list and an Encore no targets. The rolls stay the same.
  local function fight()
    if not b.moves[1].key then
      roll(1)
      if b.double and #b:livingFoes()>1 then roll(#b:livingFoes()) end
    end
    b.cursor=1
    b:_select()
  end
  local what=roll(100)
  if what<=9 then
    local i=roll(#b.player.party)
    if b:switch(i,false) then return end
  elseif what<=19 then
    local owned={}
    for _,id in ipairs(bag) do if (b.player.inventory[tostring(id)] or 0)>0 then owned[#owned+1]=id end end
    if #owned>0 and b:useItem(pick(roll,owned),roll(#b.player.party)) then return end
  elseif what<=21 then return b:_act()
  end
  if b.phase~="choose" or b.panel then return end
  if b.menu=="field" then b:_select() end
  if b.phase~="choose" or b.panel then return end
  if b.menu=="command" then fight() end
  for _=1,12 do
    if b.phase~="choose" then return end
    if b.menu=="moves" then b.cursor=roll(#b.moves) b:_select()
    elseif b.menu=="target" then
      -- Only a move for one of the opponents leaves a choice.
      local foes=b:livingFoes()
      if b.aiming==8 or b.aiming==9 then
        if #foes>1 then Targets.point(b,2*foes[roll(#foes)].slot)
        else Targets.point(b,2*foes[1].slot) b.random(1) end
      end
      b:_select()
    elseif b.menu=="command" then fight() end
    b.emptyPP,b.blockedNotice=nil,nil
  end
end

-- kind is "wild", "trainer", "double", "partner" or "roamer". prepare(battle) can change
-- the battle before its first turn.
function Run.play(cart,kind,seed,prepare)
  local roll=generator(seed)
  local real=math.random
  math.random=generator(seed+7919)
  require("src.core.game4.Rng").seed(seed+7919)
  local lines={}
  local ok,why=pcall(function()
    local level=5+roll(50)
    local p=player(cart,roll,level)
    local ended
    local function done(result) ended=result end
    local b
    if kind=="wild" then b=Battle.new(cart,p,roll(493),math.max(1,level+roll(9)-5),done)
    elseif kind=="roamer" then
      -- They flee at once unless the lead's Arena Trap holds them.
      if roll(3)>1 then p.party[1].ability=71 end
      local species=roll(2)==1 and 243 or 244
      b=Battle.roamer(cart,p,{species=species,level=40,pid=roll(0,2^31),gender=2,
        ivs={roll(0,31),roll(0,31),roll(0,31),roll(0,31),roll(0,31),roll(0,31)},hp=roll(120)},species-242,done)
    else
      -- Anything over two has a second trainer beside it.
      local id=roll(700)
      local second=kind=="double" and roll(700) or nil
      if kind=="double" then
        for step=0,699 do
          if roll(2)==1 and Trainer.isDouble(cart,(id+step)%700+1) then id,second=(id+step)%700+1,nil break end
          if step==6 then break end
        end
      end
      if kind=="partner" then second={trainer=roll(700),partner=roll(700),beside=roll(2)==1} end
      b=Battle.trainer(cart,p,id,done,second)
      for i,mon in ipairs(b.trainer.party) do
        if i>4 then b.trainer.party[i]=nil else rearm(cart,roll,mon) end
      end
    end
    if not b.trainer then rearm(cart,roll,b.foe) end
    if roll(5)==1 then b.weather="rain" end
    b.random=generator(seed+104729)
    if prepare then prepare(b,roll) end
    local function note(text)
      local out={text or "",b.turns}
      if b.double then
        for s=1,2 do out[#out+1]=describe(b,b.allies[s]) out[#out+1]=describe(b,b.foes[s]) end
      else out[#out+1]=describe(b,b.ally) out[#out+1]=describe(b,b.foe) end
      lines[#lines+1]=table.concat(out,"|")
    end
    b._display=function(self,text,...) note(text) return Battle._display(self,text,...) end
    b._finish=function(self,result,text,said) note(text) return Battle._finish(self,result,text,said) end
    for _=1,Run.steps or 900 do
      if b.phase=="done" or b.turns>45 then break end
      -- The window with the new stats waits for a button.
      if b.levelWindow then b:keypressed("z") end
      if b.phase=="choose" then choose(b,roll) else b:update(2) end
    end
    note("end "..tostring(ended).." "..b.phase.." "..(p.money or 0))
    for _,r in ipairs(p.party) do
      local pp={}
      for _,id in ipairs(r.moves) do pp[#pp+1]=id..":"..tostring(r.pp[tostring(id)]) end
      lines[#lines+1]=table.concat({r.species,r.level,r.hp,r.maxHp,r.experience,r.status or "",
        r.item or 0,table.concat(pp," ")},"|")
    end
    for id,count in pairs(p.inventory) do lines.items=(lines.items or 0)+tonumber(id)*1000+count end
    lines[#lines+1]="bag "..(lines.items or 0).." caught "..#p.box
    lines.battle=b
  end)
  math.random=real
  if not ok then lines[#lines+1]="error "..tostring(why):gsub("^[^:]*:%d+: ","") lines.failed=why end
  return lines
end

-- One number for a list of lines.
function Run.digest(lines)
  local h=17
  for _,line in ipairs(lines) do
    for i=1,#line do h=(h*65599+line:byte(i))%4294967291 end
    h=(h*65599+10)%4294967291
  end
  return h
end

return Run
