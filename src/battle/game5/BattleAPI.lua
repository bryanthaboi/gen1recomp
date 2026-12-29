local UnifiedBattle=require("src.mods.UnifiedBattle")
local Balls=require("src.core.game5.battle.Balls")
local Records=require("src.world.game5.Records")
local Runtime=require("src.mods.Runtime")
local BattleAPI={}
local formats={[0]="single","double","triple","rotation"}
local revisions=setmetatable({},{__mode="k"})
local prompts={commands="menu",moves="moves",party="party",target="target",rotate="target"}

local stats={[2]="attack",[3]="defense",[4]="speed",[5]="specialAttack",[6]="specialDefense",
  [7]="accuracy",[8]="evasion"}

local function moveType(kind)
  return kind and UnifiedBattle.TYPES[kind<9 and kind or kind+1] or nil
end

local function replaying(b) return b.tape~=nil and b.tape.playing==true end

local function waiting(b)
  return not (b.kind=="tutorial" or replaying(b))
    and (not b.script or coroutine.status(b.script)=="suspended")
end

local function integer(n,lo,hi)
  return type(n)=="number" and n%1==0 and n>=lo and n<=hi
end

local function read(game,b)
  local rule=b.format or 0
  if not formats[rule] or not b.hero or not b.foe then return nil end
  local lanes=rule==0 and 1 or rule==1 and 2 or 3
  local occupied={}
  local out={kind=b.kind=="tutorial" and "oldman" or b.trainer and "trainer" or "wild",format=formats[rule],
    double=rule==1,prompt=waiting(b) and prompts[b.mode] or "locked",battlers={},turn=b.turn,
    catchable=not b.trainer and not b.facility and b.kind~="tutorial",targets={},party={},items={}}
  local key={out.kind,out.format,out.prompt,b.cursor or 0,b.turn}
  local function add(mon,id)
    assert(integer(id,0,lanes*2-1) and not occupied[id] and not occupied[mon])
    occupied[id],occupied[mon]=true,id
    assert(integer(mon.id,1,649) and integer(mon.level,1,100)
      and integer(mon.maxHp,1,65535) and integer(mon.hp,0,mon.maxHp))
    local species,name=Records.lookup(game,"species",mon.id)
    local own=id%2==0
    local row={id=id,side=own and "player" or "enemy",species=species,speciesId=mon.id,
      name=name,level=mon.level,hp=mon.hp,maxHp=mon.maxHp,active=mon.hp>0,
      absent=mon.hp==0,status=Records.status(mon),stages={}}
    for index,stat in pairs(stats) do
      row.stages[stat]=b.stages and b.stages[mon] and b.stages[mon][index] or 0
      key[#key+1]=row.stages[stat]
    end
    key[#key+1]=row.status or "-"
    out.battlers[#out.battlers+1]=row
    key[#key+1]=table.concat({id,mon.id,mon.level,mon.hp,mon.maxHp},",")
    if own then
      local record=Records.member(game,mon)
      row.item,row.nickname,row.stats=record.item,record.nickname,record.stats
      row.isEgg,row.shiny,row.moves=record.isEgg,record.shiny,{}
      assert(#mon.moves<=4)
      for i,m in ipairs(mon.moves) do
        assert(integer(m.id,1,559))
        local move,label=Records.lookup(game,"move",m.id)
        local info=b:move(m.id)
        local pp=info.pp
        assert(integer(m.pp,0,pp))
        row.moves[i]={slot=i,id=move,name=label,pp=m.pp,maxPp=pp,type=moveType(info.kind),
          power=info.power,accuracy=info.accuracy<=100 and info.accuracy or 0,disabled=m.pp>0 and not b:canUse(mon,m)}
        key[#key+1]=table.concat({m.id,m.pp,pp,tostring(row.moves[i].disabled)},",")
      end
      if mon==b.hero then out.active,out.player,out.moves=id,row,row.moves end
    elseif mon==b.foe then out.enemy=row end
  end
  local allies=b.allies and #b.allies>0 and b.allies or {b.hero}
  local enemies=b.enemies and #b.enemies>0 and b.enemies or {b.foe}
  if #allies>lanes or #enemies>lanes then return nil end
  -- Active lists are dense, but an empty lane must not renumber its neighbors.
  local function position(mon,i)
    local lane=b.lanes and b.lanes[mon] or i
    assert(integer(lane,1,lanes))
    return 2*(lane-1)
  end
  for i=1,math.max(#allies,#enemies) do
    if allies[i] then add(allies[i],position(allies[i],i)) end
    if enemies[i] then add(enemies[i],position(enemies[i],i)+1) end
  end
  for i,mon in ipairs(game.player.party) do
    local row=Records.read(game,mon)
    row.slot,row.active=i,false
    for _,ally in ipairs(allies) do row.active=row.active or ally==mon end
    out.party[i]=row
    key[#key+1]=table.concat({mon.id,mon.hp,mon.status or 0},",")
  end
  if out.prompt=="target" then
    for _,mon in ipairs(b.picks or {}) do out.targets[#out.targets+1]=occupied[mon] end
  end
  for i,ball in ipairs(Balls.list(game.player)) do
    local item,name=Records.lookup(game,"item",ball.id)
    out.items[i]={id=item,name=name,count=ball.count,ball=true,needsTarget=false,catchable=out.catchable,
      catchChance=out.catchable and not Runtime.wantsHook("catch.rate") and Balls.chance(b,ball.id) or nil}
    key[#key+1]=ball.id..","..ball.count
  end
  if b.message and b.message~="" then
    out.message={}
    for line in b.message:gmatch("[^\r\n\f]+") do out.message[#out.message+1]=line end
    key[#key+1]=b.message
  end
  key[#key+1]=out.active or -1
  key[#key+1]=out.enemy and out.enemy.id or -1
  return out,table.concat(key,"|")
end

local function revision(game,out,signature)
  local seen=revisions[game]
  if not seen or seen.key~=signature then
    seen={key=signature,revision=seen and seen.revision+1 or 1}
    revisions[game]=seen
  end
  out.revision=seen.revision
  return out
end

function BattleAPI.snapshot(game)
  local player=game and require("src.core.game5.Lifecycle").adventure(game)
  local f=player and game.adopted.battle
  if not f then
    if revisions[game] then revisions[game].key=nil end
    return nil,"no battle"
  end
  local ok,result,key=pcall(read,game,f)
  if ok and result then return revision(game,result,key) end
  return nil,"battle snapshot unavailable"
end

local commands={fight=1,item=2,party=3,run=4}
local intents={}

function intents.menu(b,intent)
  if b.mode~="commands" then return nil,"battle menu is not active" end
  if intent.choice=="item" and b.facility then return nil,"menu choice item is not available now" end
  return "a",commands[intent.choice]
end

function intents.move(b,intent)
  if b.mode~="moves" then return nil,"move menu is not active" end
  local move=b.hero.moves[intent.slot]
  if not move then return nil,"invalid move slot" end
  if move.pp<=0 then return nil,"move has no PP" end
  if not b:canUse(b.hero,move) then return nil,"move is disabled" end
  return "a",intent.slot
end

function intents.target(b,intent,out)
  if b.mode~="target" and b.mode~="rotate" then return nil,"target cursor is not active" end
  for i,id in ipairs(out.targets) do if id==intent.target then return "a",i end end
  for _,row in ipairs(out.battlers) do
    if row.id==intent.target then return nil,"that move cannot target that battler" end
  end
  return nil,"no battler in that slot"
end

function intents.back(b)
  if b.mode~="moves" and b.mode~="target" and b.mode~="rotate" then return nil,"move menu is not active" end
  return "b",b.cursor
end

function BattleAPI.new(source)
  local facade={}
  local seen=setmetatable({},{__mode="k"})
  local function current()
    if type(source)=="function" then return source() end
    return source
  end
  function facade:snapshot() return BattleAPI.snapshot(current()) end
  function facade:submit(wanted)
    local intent,problem=UnifiedBattle.intent(wanted,5)
    if not intent then return nil,problem end
    local game=current()
    if game and seen[game] and intent.id<=seen[game] then return nil,"replayed intent" end
    local out,reason=BattleAPI.snapshot(game)
    if not out then return nil,reason end
    if intent.revision~=out.revision then return nil,"stale battle context" end
    local b=game.adopted.battle
    if b.kind=="tutorial" or replaying(b) then return nil,"battle kind is not controllable" end
    if not waiting(b) then return nil,"battle menu is not active" end
    local run=intents[intent.kind]
    if not run then return nil,intent.kind.." is not available on Black" end
    if game.mode~="battle" or game.motion or game.encounter or game.cover or game.menu.recomp or game.stack and game.stack:top() then
      return nil,"battle menu is covered"
    end
    local key,cursor=run(b,intent,out)
    if not key then return nil,cursor end
    seen[game]=intent.id
    b.cursor=cursor
    game:press(key)
    return true
  end
  return facade
end

return BattleAPI
