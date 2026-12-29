-- Only copy visible battlers and the player's moves into a snapshot.
local Records=require("src.world.game5.Records")
local BattleAPI={}
local formats={[0]="single","double","triple","rotation"}
local revisions=setmetatable({},{__mode="k"})
local prompts={commands="menu",moves="moves",party="party",target="target"}

local function integer(n,lo,hi)
  return type(n)=="number" and n%1==0 and n>=lo and n<=hi
end

local function read(game,b)
  local rule=b.format or 0
  if not formats[rule] or not b.hero or not b.foe then return nil end
  local lanes=rule==0 and 1 or rule==1 and 2 or 3
  local occupied={}
  local out={kind=b.trainer and "trainer" or "wild",format=formats[rule],double=rule==1,
    prompt=prompts[b.mode] or "locked",battlers={}}
  local key={out.kind,out.format,out.prompt,b.cursor or 0,b.turn}
  local function add(mon,id)
    assert(integer(id,0,lanes*2-1) and not occupied[id] and not occupied[mon])
    occupied[id],occupied[mon]=true,true
    assert(integer(mon.id,1,649) and integer(mon.level,1,100)
      and integer(mon.maxHp,1,65535) and integer(mon.hp,0,mon.maxHp))
    local species,name=Records.lookup(game,"species",mon.id)
    local own=id%2==0
    local row={id=id,side=own and "player" or "enemy",species=species,speciesId=mon.id,
      name=name,level=mon.level,hp=mon.hp,maxHp=mon.maxHp,active=mon.hp>0}
    out.battlers[#out.battlers+1]=row
    key[#key+1]=table.concat({id,mon.id,mon.level,mon.hp,mon.maxHp},",")
    if own then
      row.moves={}
      assert(#mon.moves<=4)
      for i,m in ipairs(mon.moves) do
        assert(integer(m.id,1,559))
        local move,label=Records.lookup(game,"move",m.id)
        local pp=b:move(m.id).pp
        assert(integer(m.pp,0,pp))
        row.moves[i]={slot=i,id=move,name=label,pp=m.pp,maxPp=pp}
        key[#key+1]=table.concat({m.id,m.pp,pp},",")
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

function BattleAPI.new(source)
  local facade={}
  function facade:snapshot()
    local game=source
    if type(source)=="function" then game=source() end
    return BattleAPI.snapshot(game)
  end
  function facade:submit()
    return nil,"Black battle snapshots are read-only"
  end
  return facade
end

return BattleAPI
