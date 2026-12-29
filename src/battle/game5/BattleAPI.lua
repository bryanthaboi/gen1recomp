-- The worker owns the battle. Copy each visible position before the next
-- frame reuses the buffer. No native handles escape through this facade.
local bit=require("bit")
local Records=require("src.world.game5.Records")
local BattleAPI={}
local formats={[0]="single","double","triple","rotation"}
local prompts={[1]="menu",[2]="moves",[3]="target",[198]="party"}
local kinds={[0]="trainer","wild"}
local revisions=setmetatable({},{__mode="k"})
local battleFlag

local function battler(game,m,key)
  local id=m.slot-2
  local own=id%2==0
  local species,name=Records.lookup(game,"species",m.species)
  local row={id=id,side=own and "player" or "enemy",species=species,name=name,
    speciesId=m.species,level=m.level,hp=m.hp,maxHp=m.max_hp,active=m.hp>0}
  key[#key+1]=table.concat({id,m.species,m.level,m.hp,m.max_hp},",")
  if own then
    row.moves={}
    for i=0,3 do
      local num=m.moves[i]
      if num~=0 then
        if num>559 or m.max_pp[i]==0 or m.pp[i]>m.max_pp[i] then return nil end
        local move,label=Records.lookup(game,"move",num)
        row.moves[#row.moves+1]={slot=i+1,id=move,name=label,pp=m.pp[i],maxPp=m.max_pp[i]}
        key[#key+1]=table.concat({i,num,m.pp[i],m.max_pp[i]},",")
      end
    end
  end
  return row
end

local function read(game,f)
  local rule,count=f.battle_rule,f.mod_battle_count
  local limit=rule==0 and 2 or rule==1 and 4 or 6
  if not formats[rule] or count<1 or count>limit then return nil end
  local prompt=f.battle_busy==0 and prompts[f.battle_screen] or "locked"
  local out={kind=kinds[f.battle_wild],format=formats[rule],double=rule==1,
    prompt=prompt,battlers={}}
  local key={game.player or 1,f.slot,rule,f.battle_wild,f.battle_screen,
    f.battle_cursor,f.battle_busy,f.mod_battle_chooser}
  local last=1
  for i=0,count-1 do
    local m=f.mod_battle[i]
    if m.slot<=last or m.slot>limit+1 or m.species<1 or m.species>649
        or m.level<1 or m.level>100 or m.max_hp<1 or m.hp>m.max_hp then return nil end
    last=m.slot
    local row=battler(game,m,key)
    if not row then return nil end
    out.battlers[i+1]=row
    if row.side=="enemy" then
      out.enemy=out.enemy or row
    else
      out.player=out.player or row
      if m.slot==f.mod_battle_chooser or rule==0 then
        out.active,out.player,out.moves=row.id,row,row.moves
      end
    end
  end
  -- The frame number changes every tick. Only a change to the visible
  -- battle context warrants rebuilding a mod's view.
  local signature=table.concat(key,"|")
  local seen=revisions[game]
  if not seen or seen.key~=signature then
    seen={key=signature,revision=seen and seen.revision+1 or 1}
    revisions[game]=seen
  end
  out.revision=seen.revision
  return out
end

function BattleAPI.snapshot(game)
  local f=game and game.native and require("src.core.game5.Lifecycle").adventure(game)
  if f and not battleFlag then battleFlag=require("src.core.game5.native.Client").bind().BLACK_BATTLE end
  if not f or bit.band(f.flags,battleFlag)==0 then
    if revisions[game] then revisions[game].key=nil end
    return nil,"no battle"
  end
  local ok,result=pcall(read,game,f)
  if ok and result then return result end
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
