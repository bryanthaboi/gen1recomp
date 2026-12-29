local DSHost=require("src.mods.DSHost")
local DSRecords=require("src.mods.DSRecords")
local Runtime=require("src.mods.Runtime")
local Events={}

local owners=setmetatable({},{__mode="k"})

function Events.begin(b,token) owners[b]={token=token,down={}} end
function Events.close(b) owners[b]=nil end

local function owner(b)
  local state=owners[b]
  local game=state and b.game
  if game and game.battle==b and game.adopted==state.token and state.token.battle==b
      and b.kind~="tutorial" and state.token.loader==DSHost.active(game) then return state,game end
end

local function battler(b,game,mon,at)
  local Records=require("src.world.game5.Records")
  local view=Records.read(game,mon)
  local place,index=Records.place(game,mon)
  view.native=nil
  view.id=at or place
  view.side=view.id and (view.id%2==0 and "player" or "enemy")
  view.speciesId=mon.id
  if view.side=="player" or b.trainer then view.partyIndex=index end
  view.active,view.absent=mon.hp>0,mon.hp<=0
  return view
end

local function change(b,game,mon,at)
  local row=battler(b,game,mon,at)
  if not row.id then return end
  local side={index=row.id%2+1,battlers={}}
  side.battlers[math.floor(row.id/2)+1]=row
  local lists={b.allies,b.enemies}
  for _,other in ipairs(lists[side.index] or {}) do
    if other~=mon then
      local view=battler(b,game,other)
      if view.id then side.battlers[math.floor(view.id/2)+1]=view end
    end
  end
  return {battle=b,turn=b.turn,battler=row,battlerId=row.id,side=side,sideName=row.side,
    species=row.species,speciesId=mon.id,partyIndex=row.partyIndex}
end

function Events.moveUsed(b,user,target,move,slot)
  local _,game=owner(b)
  if not game or not Runtime.wants("battle.move_used") then return end
  local source,other=battler(b,game,user),battler(b,game,target)
  local view=DSRecords.move(move,5,game.data)
  view.target=move.target
  local mimic=b.stages[user].mimic
  Runtime.emit("battle.move_used",{battle=b,turn=b.turn,user=source,userId=source.id,side=source.side,
    target=user==target and source or other,targetId=other.id,move=view,moveId=view.id,moveNum=move.id,
    isCalled=slot~=nil and slot.id~=move.id and not (mimic and mimic.slot==slot)})
end

local function fell(b,state,game,mon)
  if mon.hp>0 then state.down[mon]=nil return end
  if state.down[mon] then return end
  state.down[mon]=true
  if not Runtime.wants("battle.fainted") then return end
  local event=change(b,game,mon)
  if event then Runtime.emit("battle.fainted",event) end
end

function Events.faints(b)
  local state,game=owner(b)
  if not state then return end
  local seen={}
  for _,list in ipairs({{b.foe},{b.hero},b.enemies or {},b.allies or {}}) do
    local copy={}
    for i,mon in ipairs(list) do copy[i]=mon end
    for _,mon in ipairs(copy) do
      if not seen[mon] then seen[mon]=true fell(b,state,game,mon) end
    end
  end
end

function Events.leaving(b,mon)
  local state,game=owner(b)
  if state and mon and Runtime.wants("battle.battler_switched") then return battler(b,game,mon) end
end

function Events.switched(b,mon,previous,reason)
  local state,game=owner(b)
  if not state then return end
  state.down[mon]=nil
  if not previous or not previous.id or not Runtime.wants("battle.battler_switched") then return end
  local event=change(b,game,mon,previous.id)
  event.previous,event.reason=previous,reason or previous.hp==0 and "faint" or "switch"
  Runtime.emit("battle.battler_switched",event)
end

local function describe(b,game,action)
  local source=action.source
  local place,index=require("src.world.game5.Records").place(game,source)
  local out={battler=place,partyIndex=index}
  if action.switch then
    out.kind="switch"
    for i,mon in ipairs(b.p.party) do if mon==action.switch then out.index=i end end
  elseif action.item or action.used or action.potion or action.ball then
    out.kind="item"
    out.itemId=action.item or action.used or action.potion and 17 or action.ballId or b.ballId
    out.item=DSRecords.id(out.itemId,"item",5,game.data)
  elseif action.run then out.kind="run"
  elseif action.shift then out.kind="shift"
  else
    out.kind="move"
    out.moveNum=action.slot and action.slot.id or 165
    out.id=DSRecords.id(out.moveNum,"move",5,game.data)
    out.move=out.id
    for i,slot in ipairs(source.moves) do if slot==action.slot then out.slot=i end end
    if action.target then out.target=(require("src.world.game5.Records").place(game,action.target)) end
  end
  return out
end

function Events.turnStarted(b,queue)
  local state,game=owner(b)
  if not state or state.turn==b.turn then return end
  state.turn=b.turn
  if not Runtime.wants("battle.turn_started") then return end
  local actions,mine,theirs={},nil,nil
  for _,action in ipairs(queue) do
    if action.source then
      local row=describe(b,game,action)
      if row.battler then
        actions[row.battler]=row
        if row.battler%2==0 then
          if not mine or row.battler<mine.battler then mine=row end
        elseif not theirs or row.battler<theirs.battler then theirs=row end
      end
    end
  end
  Runtime.emit("battle.turn_started",{battle=b,turn=b.turn,weather=b.weather,
    actions=b.format~=0 and actions or nil,playerAction=mine,enemyAction=theirs})
end

function Events.turnEnded(b)
  local state=owner(b)
  if not state or not state.turn then return end
  local turn=state.turn
  state.turn=nil
  if Runtime.wants("battle.turn_ended") then Runtime.emit("battle.turn_ended",{battle=b,turn=turn}) end
end

return Events
