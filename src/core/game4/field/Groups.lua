-- The friend group of the man in the Pokémon School (friend_group.c). The
-- original has six: the player's own, the one that is joined now and those
-- last met over a wireless link. Alone there are only the first two.
local Groups={}

local function valid(group) return group~=nil and group.name~="" and (group.leader or "")~="" end
local function copy(group)
  return group and {name=group.name,leader=group.leader,gender=group.gender,id=group.id}
end
local none={name=""}
local function same(a,b)
  a,b=a or none,b or none
  return a.name==b.name and a.leader==b.leader and a.gender==b.gender and a.id==b.id
end

-- Asks for the name of the player's own group. Answers 0 once it has one, 1
-- without an input and 2 if a group has that name already.
local function name(s,groups)
  local game,screen=s.game,nil
  s:flush()
  coroutine.yield("task",{update=function()
    if screen then return true end
    screen=require("src.core.game4.field.Naming").new(game,"rival",nil,function() game.namingScreen=nil end)
    screen.kind,screen.prompt="group",game.dialogue:message(249,5)
    game.namingScreen=screen
  end})
  local text=table.concat(screen.name)
  if text=="" then return 1 end
  for _,group in pairs(groups) do if group.name==text then return 2 end end
  groups["0"]=groups["0"] or {}
  groups["0"].name=text
  return 0
end

function Groups.run(s,action,a,b)
  local p=s.p
  p.groups=p.groups or {}
  local groups=p.groups
  local group=action<=5 and action~=4 and groups[tostring(s:get(a))]
  if action==0 then s:set(b,valid(group))
  elseif action==1 then s:set(b,same(groups["1"],group))
  elseif action==2 or action==3 then s.buffers[s:get(b)+1]=group and group[action==2 and "name" or "leader"] or ""
  elseif action==4 then s:set(a,name(s,groups))
  elseif action==5 then groups["1"]=copy(group)
  elseif action==6 then
    local own=groups["0"] or {name=""}
    own.leader,own.gender,own.id=p.name,p.sprite==97 and 1 or 0,math.random(0,65535)*65536+math.random(0,65535)
    groups["0"],groups["1"]=own,copy(own)
  elseif action==7 then
    local others=0
    for _,other in pairs(groups) do
      if valid(other) and not same(groups["1"],other) then others=others+1 end
    end
    s:set(a,others>=4)
  end
end

return Groups
