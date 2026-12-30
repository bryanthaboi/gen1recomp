-- Who a battle message speaks for, and which Pokémon a queued action belongs
-- to. Double battles run on made-up data everywhere and again on the real
-- cartridge when HEARTGOLD_ROM is set. Message texts need the cartridge.
local T = require("tests.harness")
local Battle = require("src.core.game4.battle.Battle")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")

local TWINS = 10
-- Moves by what they do here: one target, every opponent, everyone else.
local POUND, TACKLE, VINE_WHIP, GUST, PROTECT = 1, 33, 22, 16, 182
local EARTHQUAKE, SELFDESTRUCT, EXPLOSION, MAGNITUDE = 89, 120, 153, 222

-- ------- made-up cartridge

local fixture = {}
local function word(n) return string.char(n % 256, math.floor(n / 256)) end
-- power, type, priority, range. Range 8 is everyone but the user.
local moveData = {
  [POUND]={40,0}, [TACKLE]={40,0}, [VINE_WHIP]={40,0}, [GUST]={40,0}, [75]={40,0},
  [PROTECT]={0,0,3,16}, [EARTHQUAKE]={60,0,0,8}, [MAGNITUDE]={1,0,0,8},
  [SELFDESTRUCT]={60,0,0,8}, [EXPLOSION]={60,0,0,8},
}
local effects = {[PROTECT]=111, [MAGNITUDE]=126, [SELFDESTRUCT]=7, [EXPLOSION]=7}
function fixture.member(_, path, index)
  if path == "a/0/0/2" then
    return string.char(80,50,50,50,50,50,0,0,0,200)..string.rep("\0",20)
  elseif path == "a/0/0/3" then
    local values = {}
    for level = 0, 100 do values[#values+1] = word(20*level)..word(0) end
    return table.concat(values)
  elseif path == "a/0/3/4" then return string.rep("\0",44) -- nobody evolves
  elseif path == "a/0/3/3" then return word(512+POUND)..word(11*512+VINE_WHIP)..word(65535)
  elseif path == "a/0/1/1" then
    local power,kind,priority,range = unpack(moveData[index] or {40,0})
    return word(effects[index] or 0)..string.char(power == 0 and 2 or 0,power,kind,100,20,0)
      ..word(range or 0)..string.char(priority or 0,2)
  elseif path == "a/0/5/5" then
    return string.char(0,23,0,2)..string.rep("\0",12)..word(2)..word(0)
  elseif path == "a/0/5/6" then
    return (string.char(0,0)..word(10)..word(167)..word(0)):rep(2)
  elseif path == "a/1/3/1" then return string.rep("\0",64) -- no trainer has lines
  elseif path == "a/0/5/7" then return ""
  end
  error("unexpected archive "..path)
end

-- A trainers' script in which every move is as good, but not against the
-- user's own side.
local script = {entries={},words={[0]=81,1,77,4,-30,77}}
for bit = 0, 31 do script.entries[bit] = 0 end
function fixture.trainerAI() return script end

local envs = {{name="made-up data",cart=fixture,lead=156,partner=17,level=10,learned=VINE_WHIP}}
local path = os.getenv("HEARTGOLD_ROM")
if path then
  local file = assert(io.open(path,"rb"))
  local cart = require("src.import.gen4.Cart").open(file:read("*a"))
  file:close()
  -- Pidgeotto learns Twister at level 22.
  envs[2] = {name="cartridge",cart=cart,lead=156,partner=17,level=21,learned=239}
end

-- ------- playing a double battle

local function place(b, mon)
  for slot = 1, 2 do
    if mon == b.allies[slot] then return "A"..slot elseif mon == b.foes[slot] then return "F"..slot end
  end
  return "gone"
end
local function at(b, where) return (where:sub(1,1) == "A" and b.allies or b.foes)[tonumber(where:sub(2))] end

-- Every accuracy roll hits and nothing is critical. pick decides each choice
-- between two targets, so a target that was lost shows up.
local function steady(b, pick)
  b.pick = pick
  b.random = function(n)
    if n == 100 then return 1 elseif n == 2 then return b.pick end
    return n
  end
end

local function record(species, level, moves, experience)
  return {species=species,level=level,moves=moves,experience=experience,pid=2*species,gender=0}
end
-- One point short of the next level.
local function nearly(env, species, level)
  return Rules.mon(env.cart,species,level).growth.u32((level+1)*4)-1
end

-- Notes every attack and message, and checks the queue at every step.
local function watch(b)
  b.log, b.lines, b.faults = {}, {}, {}
  local function fault(...) if #b.faults < 3 then b.faults[#b.faults+1] = string.format(...) end end
  local spent
  local function stored()
    for slot = 1, 2 do
      local mon, saved = b.allies[slot], b.player.party[b.activeSlots[slot]]
      if mon and saved and mon.hp ~= saved.hp then
        fault("slot %d has %d HP but %d in the party",slot,mon.hp,saved.hp)
      end
    end
    if spent and spent.record.pp[spent.key] ~= spent.left then
      fault("move %s kept %s PP instead of %d",spent.key,tostring(spent.record.pp[spent.key]),spent.left)
    end
    spent = nil
  end
  function b._attack(self, user, target, move, ...)
    local entry = {user=place(self,user),target=place(self,target),move=move.id,
      category=move.category,range=move.target,before=target.hp,object=user}
    if entry.user == "gone" or entry.target == "gone" then
      fault("%s used move %d on %s",entry.user,move.id,entry.target)
    elseif entry.range == 0 and move.category ~= 2 and entry.user:sub(1,1) == entry.target:sub(1,1) then
      fault("%s attacked its own side (%s) with move %d",entry.user,entry.target,move.id)
    end
    local slot = tonumber(entry.user:match("A(%d)"))
    local saved = slot and self.player.party[self.activeSlots[slot]]
    local had = saved and saved.pp[move.key]
    entry.text, entry.detail = Battle._attack(self,user,target,move,...)
    entry.after = target.hp
    if saved and self.outcome ~= false and entry.range == 0 then
      spent = {record=saved,key=move.key,left=(had or 0)-1}
    end
    self.log[#self.log+1] = entry
    return entry.text, entry.detail
  end
  function b._display(self, message, ...)
    stored()
    self.lines[#self.lines+1] = message or ""
    return Battle._display(self,message,...)
  end
  function b._advance(self)
    for _, action in ipairs(self.actions) do
      if action.user and action.user.hp > 0 and place(self,action.user) == "gone" then
        fault("a queued Pokémon has left the battle")
      end
    end
    return Battle._advance(self)
  end
end

local function start(env, party, trainer, second)
  local p = {name="T",sprite=0,starter=party[1].species,money=0,rivalName="T",
    settings={1,0,1,0,0,0},inventory={},party=party,box={},seen={},caught={},vars={},flags={},
    x=10,z=6,dir="up",activeBox=1,map=180}
  Roster.prepare(env.cart,p)
  local b = Battle.trainer(env.cart,p,trainer or TWINS,function() end,second)
  for _ = 1, 200 do if b.phase == "choose" then break end; b:keypressed("z") end
  assert(b.phase == "choose" and b.double,"The double battle did not start")
  for i, foe in ipairs(b.trainer.party) do
    foe.maxHp, foe.hp, foe.speed, foe.ability, foe.yield = 400, 400, 20-i, 0, 200
    foe.moves = {Rules.move(env.cart,POUND,foe.pp)}
  end
  for slot, mon in ipairs(b.allies) do mon.speed = 60-10*slot end
  steady(b,1)
  watch(b)
  return b, p
end

local function command(b, move, where)
  assert(b.phase == "choose" and not b.panel,"Not waiting for a command")
  b:_act(b.moves[move],where and at(b,where) or b:_resolveTarget(b.ally,b.moves[move]))
end

-- Presses on until a command is needed, answering prompts on the way.
local function play(b, answer)
  for _ = 1, 600 do
    if b.phase == "done" then return end
    if b.phase ~= "choose" then b:keypressed("z")
    elseif b.menu == "options" then b.cursor = 1; b:keypressed("z")
    elseif b.panel then
      if not (answer and answer(b,b.panel)) then return b.panel.page end
    else return end
  end
  error("The battle stalled")
end

local function by(b, who)
  local list = {}
  for _, entry in ipairs(b.log) do if entry.user == who then list[#list+1] = entry end end
  return list
end
local function clean(b, message) T.eq(table.concat(b.faults,"; "),"",message) end

local function line(env, bank, id, names)
  return (Rules.message(env.cart,bank,id,names,true) or ""):gsub("[\r\f]+$",""):gsub("[\r\f]"," ")
end

local function doubles(env)
  local function label(text) return env.name..": "..text end
  local function pair(extra)
    local party = {record(env.lead,40,{POUND}),record(env.partner,env.level,{GUST})}
    party[3] = extra and record(155,30,{POUND}) or nil
    return party
  end

  -- The first ally knocks out one Twin while its partner's move is queued.
  -- The EXP must not hand that move to the other side.
  for _, aim in ipairs({"F1","F2"}) do
    local b, p = start(env,pair())
    b.foes[1].hp = 1
    local before, pp = b.foes[2].hp, p.party[2].pp[tostring(GUST)]
    command(b,1,"F1"); command(b,1,aim); play(b)
    local moves = by(b,"A2")
    T.eq(#moves,1,label("the partner still uses its move after the knockout, aimed at "..aim))
    T.eq(moves[1] and moves[1].target,"F2",label("and hits the Twin still standing"))
    T.check(b.foes[2].hp < before,label("which loses HP"))
    T.eq(p.party[2].pp[tostring(GUST)],pp-1,label("and the party record pays the PP once"))
    if env.cart.archive and moves[1] then
      T.eq(moves[1].text,line(env,3,3*GUST,b.allies[2].name),label("and the message names it as the player's own"))
    end
    clean(b,label("nobody acts for the wrong side, aimed at "..aim))
  end

  -- The same with the partner as the faster one.
  do
    local b, p = start(env,pair())
    b.foes[1].hp, b.allies[2].speed = 1, 90
    local pp = p.party[1].pp[tostring(POUND)]
    command(b,1,"F2"); command(b,1,"F1"); play(b)
    T.eq(by(b,"A1")[1] and by(b,"A1")[1].target,"F2",label("the first ally keeps its target when its partner is faster"))
    T.eq(p.party[1].pp[tostring(POUND)],pp-1,label("and pays the PP"))
    clean(b,label("nobody acts for the wrong side when the partner is faster"))
  end

  -- Two trainers with reserves. The next Pokémon comes in, and the partner
  -- still attacks the opponent it chose.
  do
    local b, p = start(env,pair(),417,120)
    T.eq(#b.trainer.party,4,label("the pair of trainers has two reserves"))
    b.foes[1].hp = 1
    b.pick = 1
    local out, second = b.foes[1], b.foes[2]
    command(b,1,"F1"); command(b,1,"F2"); play(b)
    T.check(b.foes[1] ~= out and b.foes[1].hp > 0,label("a reserve takes the place of the knocked out Pokémon"))
    T.eq(#by(b,"A2"),1,label("the partner acts once after the reserve comes in"))
    T.eq(by(b,"A2")[1] and by(b,"A2")[1].target,"F2",label("on the opponent it chose"))
    T.check(second.hp < 400 and b.foes[1].hp == 400,label("and not on the reserve"))
    T.eq(p.party[2].pp[tostring(GUST)] < Rules.move(env.cart,GUST,{}).maxPP,true,label("with its own PP"))
    clean(b,label("a reserve leaves the queue valid"))
  end

  -- The other Twin's attack keeps the target it chose.
  for _, slot in ipairs({1,2}) do
    local b, p = start(env,pair())
    b.foes[1].hp = 1
    b.pick = slot
    command(b,1,"F1"); command(b,1,"F2")
    b.pick = 3-slot -- a new choice would now fall on the other ally
    play(b)
    local hit = by(b,"F2")[1]
    T.eq(hit and hit.target,"A"..slot,label("the last Twin keeps ally "..slot.." as its target after the knockout"))
    T.eq(p.party[slot].hp,b.allies[slot].hp,label("and the damage reaches the party record"))
    T.check(hit and hit.after < hit.before,label("ally "..slot.." is hurt"))
    clean(b,label("the queue stays valid with ally "..slot.." as the target"))
  end

  -- Gaining EXP is not the end of the turn: Protect holds, and so does a flinch.
  do
    local party = pair()
    party[2].moves = {PROTECT}
    local b = start(env,party)
    b.foes[1].hp, b.pick = 1, 2
    command(b,1,"F1"); command(b,1); play(b)
    local hit = by(b,"F2")[1]
    T.eq(hit and hit.target,"A2",label("the last Twin attacks the Pokémon behind Protect"))
    T.check(hit and hit.before == hit.after,label("and Protect still holds after the EXP"))
    b = start(env,pair())
    b.foes[1].hp = 1
    local before = b.foes[2].hp
    command(b,1,"F1")
    b.allies[2].volatile.flinch = true
    command(b,1,"F2"); play(b)
    T.eq(b.foes[2].hp,before,label("a Pokémon that flinched still loses its turn after the EXP"))
  end

  -- The partner gains a level from the knockout, with room for the new move.
  do
    local party = pair()
    party[2].experience = nearly(env,env.partner,env.level)
    local b, p = start(env,party)
    b.foes[1].hp = 1
    local saved = p.party[2]
    local pp, lost, full = saved.pp[tostring(GUST)], saved.maxHp-saved.hp, saved.maxHp
    command(b,1,"F1"); command(b,1,"F2"); play(b)
    local move = by(b,"A2")[1]
    T.check(saved.maxHp > full and saved.maxHp-saved.hp == lost,label("the level adds to both its maximum and its current HP"))
    T.check(p.party[2].level > env.level,label("the partner gains a level before its move"))
    T.same(p.party[2].moves,{GUST,env.learned},label("and learns a move"))
    T.eq(move and move.object.level,p.party[2].level,label("and attacks at its new level"))
    T.eq(move and move.move,GUST,label("with the move that was chosen"))
    T.eq(p.party[2].pp[tostring(GUST)],pp-1,label("paying for it once"))
    clean(b,label("a level-up leaves the queue valid"))
  end

  -- The new move takes the place of the one that is queued. The cartridge
  -- keeps the slot, not the move, so the new one is used.
  for _, forget in ipairs({1,2}) do
    local party = pair()
    party[2].moves = {GUST,POUND,TACKLE,75}
    party[2].experience = nearly(env,env.partner,env.level)
    local b, p = start(env,party)
    b.foes[1].hp = 1
    command(b,1,"F1"); command(b,1,"F2")
    local before, asked = b.foes[2].hp, 0
    local ok, reason = pcall(play,b,function(_,panel)
      if panel.page == "learn" and asked == 0 then
        asked = 1
        for _ = 2, forget do b:keypressed("right") end
        b:keypressed("z"); b:keypressed("z")
        return true
      end
    end)
    local name = "forgetting "..(forget == 1 and "the queued move" or "another move")
    T.check(ok,label(name.." does not stop the game: "..tostring(reason)))
    T.eq(p.party[2].moves[forget],env.learned,label(name.." stores the new move"))
    if ok then
      local used = forget == 1 and env.learned or GUST
      local full = Rules.move(env.cart,used,{}).maxPP
      local move = by(b,"A2")[1]
      T.eq(#by(b,"A2"),1,label(name..": the partner still acts once"))
      T.eq(move and move.move,used,label(name..": it uses the move now in that slot"))
      T.eq(move and move.target,"F2",label(name..": on the Twin still standing"))
      T.check(b.foes[2].hp < before,label(name..": which loses HP"))
      T.eq(p.party[2].pp[tostring(used)],full-1,label(name..": one PP leaves the party record"))
      T.eq(p.party[2].pp[tostring(forget == 1 and GUST or POUND)],nil,label(name..": the old move's PP is gone"))
      -- The next turn starts from the same record.
      b.log = {}
      command(b,1); command(b,forget,"F2"); play(b)
      T.eq(by(b,"A2")[1] and by(b,"A2")[1].move,env.learned,label(name..": the new move can be chosen next turn"))
      T.eq(p.party[2].pp[tostring(env.learned)],Rules.move(env.cart,env.learned,{}).maxPP-(forget == 1 and 2 or 1),
        label(name..": and its PP keeps counting down"))
      local saved = require("src.core.SaveSerializer")
      local again = saved.decode(saved.encode(p.party[2]))
      local mon = Roster.mon(env.cart,again)
      T.eq(mon.moves[forget].id,env.learned,label(name..": the move is still there after saving"))
      T.eq(mon.pp[tostring(env.learned)],p.party[2].pp[tostring(env.learned)],label(name..": with the same PP"))
      clean(b,label(name.." leaves the queue valid"))
    end
  end

  -- An ally faints before its turn. Its move is lost, the partner's is not,
  -- and the reserve waits until the next turn.
  do
    local b, p = start(env,pair(true))
    b.allies[1].hp, b.allies[1].speed, b.allies[2].speed = 1, 5, 4
    p.party[1].hp = 1
    command(b,1,"F1"); command(b,1,"F2")
    b.pick = 1
    T.eq(play(b),"party",label("a fainted ally asks for a replacement"))
    T.eq(p.party[1].hp,0,label("the faint is in the party record"))
    b:switch(3,true); play(b)
    T.eq(#by(b,"A1"),0,label("neither the fainted ally nor its replacement acts"))
    T.eq(by(b,"A2")[1] and by(b,"A2")[1].target,"F2",label("the partner keeps the target it chose"))
    T.eq(b.activeSlots[1],3,label("the reserve is in"))
    clean(b,label("a replacement leaves the queue valid"))
  end

  -- A normal switch. The cartridge aims at a position, so attacks meant for
  -- the recalled Pokémon hit the one that comes in (battle_util.c).
  for _, slot in ipairs({1,2}) do
    local b, p = start(env,pair(true))
    b.pick = slot
    local kept, incoming = p.party[slot].hp, p.party[3].hp
    if slot == 1 then b:switch(3); command(b,1,"F2")
    else command(b,1,"F2"); b:switch(3) end
    b.pick = 3-slot
    play(b)
    T.eq(b.activeSlots[slot],3,label("the reserve takes position "..slot))
    T.eq(#by(b,"A"..slot),0,label("and does not act this turn"))
    T.eq(#by(b,"A"..(3-slot)),1,label("while its partner does"))
    T.same({by(b,"F1")[1] and by(b,"F1")[1].target,by(b,"F2")[1] and by(b,"F2")[1].target},
      {"A"..slot,"A"..slot},label("both attacks on position "..slot.." hit the Pokémon that came in"))
    T.eq(p.party[slot].hp,kept,label("the recalled Pokémon keeps its HP"))
    T.check(p.party[3].hp < incoming,label("the new one loses HP in the party record"))
    clean(b,label("switching position "..slot.." leaves the queue valid"))
  end

  -- Moves that hit everyone else: the partner and both opponents, once each.
  local attack = Rules.attack
  local function everyone(id, setup, user)
    user = user or "A1"
    local party = pair()
    party[1].moves = {id}
    party[2].moves = {PROTECT}
    local b, p = start(env,party)
    -- Equal targets, so equal strength means equal damage.
    for _, mon in ipairs({b.allies[1],b.allies[2],b.foes[1],b.foes[2]}) do
      mon.maxHp, mon.hp, mon.level, mon.ability, mon.primary, mon.secondary = 400,400,20,0,0,0
      mon.attack, mon.defense = 30, 200
    end
    for slot = 1, 2 do p.party[slot].hp, p.party[slot].maxHp = 400, 400 end
    b.allies[2].moves = {Rules.move(env.cart,PROTECT,b.allies[2].pp)}
    if user == "F1" then b.foes[1].moves = {Rules.move(env.cart,id,b.foes[1].pp)}; b.foes[1].speed = 200 end
    -- Magnitude and the accuracy roll share this die. It never repeats.
    local rolls = 0
    b.random = function(n)
      if n == 100 then rolls = rolls+1; return ({4,34,64,94,14,84})[(rolls-1)%6+1] end
      return n == 2 and b.pick or n
    end
    if setup then setup(b,p) end
    local pp = user == "A1" and p.party[1].pp[tostring(id)] or b.foes[1].pp[tostring(id)]
    local hits, order = {}, {}
    Rules.attack = function(u,t,m,...)
      local who, target, before = place(b,u), place(b,t), t.hp
      local result = {attack(u,t,m,...)}
      if m.id == id and who == user and result[2] ~= false then
        order[#order+1] = target
        hits[target] = {count=(hits[target] and hits[target].count or 0)+1,damage=before-t.hp}
      end
      return unpack(result,1,5)
    end
    local ok, reason = pcall(function()
      -- The partner and the other side do nothing but wait.
      local wait = Rules.move(env.cart,PROTECT,{})
      wait.priority, wait.protectable = -6, false
      b.allies[2].moves = {wait}
      b.moves = b.allies[1].moves
      if user == "F1" then b:_act(Rules.move(env.cart,POUND,b.allies[1].pp),b.foes[2]) else command(b,1) end
      b:_act(wait,b.allies[2])
      play(b)
    end)
    Rules.attack = attack
    return b, p, hits, order, ok and "" or tostring(reason), pp
  end
  local function count(b, text)
    local n = 0
    for _, shown in ipairs(b.lines) do
      local from = 1
      while text ~= "" do
        local first, last = shown:find(text,from,true)
        if not first then break end
        n, from = n+1, last+1
      end
    end
    return n
  end
  for _, id in ipairs({EARTHQUAKE,MAGNITUDE,SELFDESTRUCT,EXPLOSION}) do
    for _, user in ipairs({"A1","F1"}) do
      local name = "move "..id.." from "..user..": "
      local b, p, hits, order, reason, pp = everyone(id,nil,user)
      local own = user == "A1" and "A2" or "F2"
      local others = user == "A1" and {"F1","F2"} or {"A1","A2"}
      T.eq(reason,"",label(name.."plays through"))
      T.eq(hits[own] and hits[own].count,1,label(name.."hits the user's partner once"))
      for _, where in ipairs(others) do
        T.eq(hits[where] and hits[where].count,1,label(name.."hits "..where.." once"))
      end
      T.eq(#order,3,label(name.."makes three hits"))
      T.eq(hits[user],nil,label(name.."never hits the user"))
      local first = hits[own] and hits[own].damage
      T.check(first and first > 0,label(name.."hurts the partner"))
      for _, where in ipairs(others) do
        T.eq(hits[where] and hits[where].damage,first,label(name.."has one strength for everyone, "..where))
      end
      local left = user == "A1" and p.party[1].pp[tostring(id)] or b.trainer.party[1].pp[tostring(id)]
      T.eq(left,pp-1,label(name.."costs one PP"))
      if id == SELFDESTRUCT or id == EXPLOSION then
        T.eq(user == "A1" and p.party[1].hp or b.trainer.party[1].hp,0,label(name.."and the user faints"))
      end
      if env.cart.archive then
        local mon = user == "A1" and b.allies[1] or b.trainer.party[1]
        T.eq(count(b,line(env,3,3*id+(user == "A1" and 0 or 2),mon.name)),1,label(name.."is announced once"))
        if id == MAGNITUDE then
          local shown = 0
          for size = 4, 10 do shown = shown+count(b,line(env,197,448,tostring(size))) end
          T.eq(shown,1,label(name.."shows its strength once"))
        elseif id ~= EARTHQUAKE then
          local faint, after = line(env,197,user == "A1" and 30 or 32,mon.name)
          for i, shown in ipairs(b.lines) do if shown:find(faint,1,true) then after = i end end
          T.check(after,label(name.."says that the user fainted"))
        end
      end
    end
  end
  -- An opponent that faints on the way doesn't shield the others, and the
  -- EXP it gives doesn't redirect the rest of the move.
  do
    local b, _, hits, order, reason = everyone(EARTHQUAKE,function(b) b.foes[1].hp = 1 end)
    T.eq(reason,"",label("Earthquake with a knockout plays through"))
    T.same({hits.F1 and hits.F1.count,hits.F2 and hits.F2.count,hits.A2 and hits.A2.count,#order},{1,1,1,3},
      label("Earthquake still hits everyone once when the first target faints"))
    clean(b,label("Earthquake with a knockout leaves the queue valid"))
  end
  -- A fainted opponent is left out, and the rest are still hit once.
  do
    local _, _, hits, order = everyone(SELFDESTRUCT,function(b) b.foes[1].hp, b.foes[1].fainted = 0, true end)
    T.same({hits.F1,hits.F2 and hits.F2.count,hits.A2 and hits.A2.count,#order},{nil,1,1,2},
      label("Selfdestruct skips the opponent that already fainted"))
  end

  -- The user of Selfdestruct is down before the first hit lands, so it earns
  -- nothing, whichever opponent it takes along.
  for _, id in ipairs({SELFDESTRUCT,EXPLOSION}) do
    for _, down in ipairs({{"F1"},{"F2"},{"F1","F2"}}) do
      local name = "move "..id.." taking "..table.concat(down," and ").." along: "
      local experience
      local _, p, _, _, reason = everyone(id,function(b, player)
        for _, where in ipairs(down) do at(b,where).hp = 1 end
        experience = {player.party[1].experience,player.party[2].experience}
      end)
      T.eq(reason,"",label(name.."plays through"))
      T.eq(p.party[1].experience,experience[1],label(name.."the user earns no EXP"))
      T.check(p.party[2].experience > experience[2],label(name.."its partner does"))
    end
  end

  -- Whole battles with changing choices, prompts and switches.
  local broken, results = {}, {}
  for seed = 1, 60 do
    local state = seed*7919
    local function dice(n) state = state*16807%2147483647; return state%n+1 end
    local party = {record(env.lead,18,{POUND,GUST}),record(env.partner,env.level,{GUST,POUND,TACKLE,75}),
      record(155,14,{TACKLE,GUST})}
    party[2].experience = nearly(env,env.partner,env.level)
    local b = start(env,party,TWINS)
    -- In every other battle the opponents are strong enough to win.
    for _, foe in ipairs(b.trainer.party) do
      foe.maxHp, foe.hp, foe.speed = 45, 45, 10+dice(40)
      if seed%2 == 0 then foe.maxHp, foe.hp, foe.attack = 90, 90, 90 end
    end
    b.random = dice
    local ok, reason = pcall(function()
      for _ = 1, 4000 do
        if b.phase == "done" then return end
        if b.phase ~= "choose" then b:keypressed("z")
        elseif b.menu == "options" then b.cursor = 1; b:keypressed("z")
        elseif b.panel then
          if b.panel.page == "learn" or b.panel.page == "forget" then b:keypressed("z")
          else b:switch(assert(Roster.first(b.player,b:activeSlotSet()),"No reserve"),true) end
        else
          local reserve = Roster.first(b.player,b:activeSlotSet())
          if not (reserve and dice(6) == 1 and b:switch(reserve)) then
            local foes = b:livingFoes()
            local move = b.moves[dice(#b.moves)]
            b:_act(move,foes[dice(#foes)].mon)
          end
        end
      end
      error("the battle never ended")
    end)
    results[b.result or "none"] = (results[b.result or "none"] or 0)+1
    if not ok then b.faults[#b.faults+1] = tostring(reason) end
    if b.faults[1] and #broken < 3 then broken[#broken+1] = "seed "..seed..": "..b.faults[1] end
  end
  T.eq(table.concat(broken,"; "),"",label("60 whole double battles keep users, targets, HP and PP straight"))
  T.check((results.won or 0) > 0 and (results.lost or 0) > 0 and not results.none,
    label("and all of them end, some won and some lost"))
end

-- ------- messages without a name

-- Lines such as the one for a critical hit are the same for everybody. Only
-- a message that names a Pokémon has versions for each side.
local function sides(env, build)
  local wild, single, double = build("wild"), build("single"), build("double")
  for name, b in pairs({wild=wild,["trainer"]=single,["double"]=double}) do
    local label = env.name..", "..name..": "
    T.eq(b:side(nil),0,label.."a message without a name has no side")
    T.eq(b:side(b.ally),0,label.."the player's Pokémon")
    T.eq(b:side(b.foe),name == "wild" and 1 or 2,label.."the opponent")
  end
  T.same({double:side(double.allies[2]),double:side(double.foes[2])},{0,2},env.name..", double: the second pair")
end

for _, env in ipairs(envs) do
  local function build(kind)
    local party = {record(env.lead,30,{POUND}),record(env.partner,env.level,{GUST})}
    local p = {name="T",sprite=0,starter=env.lead,money=0,rivalName="T",settings={1,0,1,0,0,0},inventory={},
      party=party,box={},seen={},caught={},vars={},flags={},x=10,z=6,dir="up",activeBox=1,map=180}
    Roster.prepare(env.cart,p)
    if kind == "wild" then return Battle.new(env.cart,p,167,10,function() end) end
    -- Trainer 61 has a single battle. The made-up trainers are all pairs.
    local b = Battle.trainer(env.cart,p,kind == "single" and 61 or TWINS,function() end)
    if kind == "single" and b.double then
      b = Battle.new(env.cart,p,167,10,function() end)
      b.trainer = {party={b.foe}}
    end
    return b
  end
  sides(env,build)

  if env.cart.archive then
    local CRITICAL, WEAK, STRONG, HITS, NOTHING, FAILED = 774, 779, 780, 46, 795, 796
    local function plain(n) return n == 100 and 1 or n end
    local function lucky() return 1 end
    local NORMAL, FLYING, ROCK, WATER, GRASS = 0, 2, 5, 11, 12
    local cases = {
      {"a critical hit",POUND,NORMAL,lucky,{CRITICAL}},
      {"a super effective hit",GUST,GRASS,plain,{STRONG}},
      {"a weak hit",POUND,ROCK,plain,{WEAK}},
      {"a critical and super effective hit",GUST,GRASS,lucky,{CRITICAL,STRONG}},
      {"a critical and weak hit",POUND,ROCK,lucky,{CRITICAL,WEAK}},
      {"an ordinary hit",POUND,NORMAL,plain,{}},
      {"several hits",24,WATER,plain,{HITS},2}, -- Double Kick
      {"several super effective hits",24,NORMAL,plain,{STRONG,HITS},2},
      {"several weak hits",24,FLYING,plain,{WEAK,HITS},2},
      {"Splash",150,NORMAL,plain,{NOTHING}},
      {"Sucker Punch with nothing to interrupt",389,NORMAL,plain,{FAILED}},
    }
    for _, kind in ipairs({"wild","single","double"}) do
      for _, from in ipairs({"ally","foe"}) do
        local b = build(kind)
        local user, target = b[from], b[from == "ally" and "foe" or "ally"]
        user.ability, target.ability = 0, 0
        for _, case in ipairs(cases) do
          local name, id, element, roll, ids, times = unpack(case)
          target.primary, target.secondary = element, element
          target.maxHp, target.hp, target.volatile.pending, b.random = 900, 900, nil, roll
          local move = Rules.move(env.cart,id,user.pp)
          local text, detail = b:_attack(user,target,move)
          local expected = {}
          for i, message in ipairs(ids) do
            expected[i] = line(env,197,message,message == HITS and tostring(times) or nil)
            T.check(#expected[i] > 0,"message "..message.." is in the cartridge")
          end
          local label = kind..", "..from..", "..name
          T.eq(text,line(env,3,3*id+(from == "ally" and 0 or kind == "wild" and 1 or 2),user.name),label..": who used it")
          -- Each message fills a page of two rows.
          T.eq(detail or "",table.concat(expected,"\n\n"),label..": what it did")
        end
      end
    end
  end
  doubles(env)
end

T.finish("game4_battle_sides")
