-- The lobby script selects the performer and branches on the result.
-- Only the activity knows which outfits are available in the cartridge.
local Records=require("src.core.game5.activities.MusicalRecords")
local Musical={}
local function activity()
  return require("src.core.game5.activities.Musical")
end
local function checked(value,err)
  assert(value~=nil,err or "missing Musical data")
  return value
end
function Musical.prepare(s)
  local api=activity()
  assert(api.available and api.select and api.dress,"missing Musical activity")
  s.canDress=checked(api.available(s.g.cart,s.g.player))
end

-- Overlay 10 +0x83a4. Only the questions the lobby asks after a show.
local function query(s,kind,arg)
  local state=Records.state(s.g.player)
  if kind==0 then return state.stagings or 0
  elseif kind==1 then return state.wins or 0
  elseif kind==2 then return state.score or 0
  elseif kind==6 then return Records.styled(state) and 1 or 0
  elseif kind==7 then return state.photo and 1 or 0
  elseif kind==15 then return Records.owns(state,arg) and 1 or 0 end
  error("unsupported Musical query "..kind)
end

-- Overlay 10 +0x8504. Places run from 0 to 3, left to right.
local function scores(stage,pick)
  local best=stage.result.scores[0]
  for i=1,3 do best=pick(best,stage.result.scores[i]) end
  return best
end
local staged={
  [0x1e]=function(stage) return stage.player end,
  [0x1f]=function(stage) return scores(stage,math.max) end,
  [0x20]=function(stage) return scores(stage,math.min) end,
  [0x21]=function(stage,place) return stage.result.scores[place] end,
  [0x24]=function(stage) return stage:theme() end,
  [0x25]=function(stage,rank) return stage.result.order[rank+1] end,
  [0x26]=function(stage,place) return stage.result.styles[place] end,
  [0x27]=function(stage,place) return place==stage.player and 0 or stage.actors[place].model end,
}

-- Overlay 10 +0x89d8. Modes 14 and 15 wait for other players, 17 opens the
-- show, 19 asks whether the link was lost and 20 whether others take part.
local function backstage(s,mode,dest)
  if mode==20 then
    local company=s.g.company
    return s:write(dest,company and not company.lost and company.group.stage~="closed" and 1 or 0)
  end
  if mode==19 then return s:write(dest,0) end
  assert(mode==14 or mode==15 or mode==17,"unsupported Musical mode "..mode)
end

function Musical.install(C)
  C[0x5d]=function(s)
    local kind,slot,value=s:byte(),s:byte(),s:value()
    local text,stage=s.g.text,s.g.staging
    if kind==2 then s.slots[slot]=assert(stage,"missing Musical").title return end
    if kind==5 then
      s.slots[slot]=value==assert(stage,"missing Musical").player and s.g.player.name or stage.trainers[value]
      return
    end
    if kind==6 then s.slots[slot]=assert(stage,"missing Musical").names[value] return end
    if kind==1 then s.slots[slot]=text:get(79,value+3)
    elseif kind==3 then s.slots[slot]=text:get(75,value)
    elseif kind==4 then s.slots[slot]=text:get(75,value+4)
    elseif kind==7 then
      local a,b,c=Records.summary(Records.state(s.g.player))
      s.slots[0],s.slots[1],s.slots[2]=text:get(75,a),text:get(75,b),text:get(75,c)
    else error("unsupported Musical word "..kind) end
  end
  C[0x16a]=function(s)
    local fan,kind,dest=s:value(),s:byte(),s:word()
    s:write(dest,Records.visitor(Records.state(s.g.player),fan,kind))
  end
  C[0x16c]=function(s) Records.add(Records.state(s.g.player),s:value()) end
  C[0x16d]=function(s)
    Records.fan(Records.state(s.g.player),s:value()).gift=false
  end
  C[0x167]=function(s)
    local value,kind=s:value(),s:byte()
    assert(value==0 and kind==2,"unsupported Musical screen "..kind)
    require("src.core.game5.activities.MusicalPhoto").open(s.g,assert(Records.state(s.g.player).photo))
  end
  C[0x16b]=function(s)
    local mode,a,b,c=s:word(),s:value(),s:value(),s:word()
    if s.g.staging then return backstage(s,mode,c) end
    assert(s.canDress~=nil and a==0 and b==0 and c==0,"unsupported Musical setup")
    if mode==0 then s.practice=true
    elseif mode==1 and s.practice then s.practice=nil
    else error("unsupported Musical mode "..mode) end
  end
  C[0x169]=function(s)
    local kind,arg,dest=s:byte(),s:word(),s:word()
    if s.g.staging and staged[kind] then
      return s:write(dest,staged[kind](s.g.staging,arg>=0x4000 and s:read(arg) or arg))
    end
    if not s.practice then return s:write(dest,query(s,kind,arg)) end
    assert(arg==0,"unsupported Musical query "..kind)
    if kind==11 then s:write(dest,s.canDress and 1 or 0)
    elseif kind==13 then s:write(dest,assert(s.dressed,"missing dress result"))
    else error("unsupported Musical query "..kind) end
  end
  C[0x16e]=function(s)
    local accepted,slot=s:word(),s:word()
    assert(s.practice and s.canDress,"unexpected performer selection")
    local index=checked(activity().select(s.g))
    if index then
      assert(s.g.player.party[index],"invalid performer")
      s:write(slot,index-1)
    end
    s:write(accepted,index and 1 or 0)
  end
  C[0x168]=function(s)
    local index=s:value()+1
    assert(s.practice and s.app and s.g.player.party[index],"invalid performer")
    s.dressed=checked(activity().dress(s.g,index))
    assert(s.dressed==0 or s.dressed==1,"invalid dress result")
  end
end
return Musical
