-- The Union Room with nobody in it. The original lets a player in who is all
-- alone: the attendant talks, sentences can be written, and the panel at the
-- entrance leads out again. From field_warp_tasks.c, warp_spin.c,
-- union_room_talk.c and start_menu.c.
local Art=require("src.core.game4.UiArt")
local Chat=require("src.core.game4.field.Chat")
local ChatLog=require("src.core.game4.field.ChatLog")
local Maps=require("src.core.game4.Maps")
local UnionRoom={map=2,x=8,z=14}
local spin,sound=20,1614
local desk=tostring(0x966)
local turn={up="left",left="down",down="right",right="up"}
local dirs={[0]="up","down","left","right"}
local directions={up=true,down=true,left=true,right=true}
local bedroom={map=64,warp=65535,x=6,z=6,dir="down"}

-- The menu and the tiles need this module early, and scenes need the walk.
local function show(...) return require("src.core.game4.field.Show").start(...) end

-- One update of the turn on a warp panel, n updates away from the floor.
local function lift(p,tick,n)
  if tick%2==1 then p.dir=turn[p.dir] end
  p.jump=n*(n/2+2.2)
end

-- The sentence that others would hear from the player, and what was said. They
-- last as long as the visit.
local function visit(game)
  game.union=game.union or {line={bank=4,number=5,words={}},fresh=true,log={}}
  return game.union
end

function UnionRoom.enter(game)
  return show(game,function(show)
    local p=game.player
    p.dynamicWarp={map=p.map,warp=0,x=p.x,z=p.z,dir="down"}
    game.union=nil
    show:fadeOut()
    repeat show:wait(1) until show:faded()
    if not show:warp({map=UnionRoom.map,x=UnionRoom.x,z=UnionRoom.z,dir="up"}) then return end
    visit(game)
    game.follower=nil
    game:effect(sound)
    for tick=0,spin do
      lift(p,tick,spin-tick)
      if tick==1 then show:fadeIn() end
      show:wait(1)
    end
    p.jump,p.dir=nil,"down"
  end)
end

function UnionRoom.leave(game)
  return show(game,function(show)
    local p=game.player
    game:effect(sound)
    local tick=0
    repeat
      lift(p,tick,tick)
      tick=tick+1
      if tick==spin then show:fadeOut() end
      show:wait(1)
    until tick>spin and show:faded()
    game.union=nil
    local back=p.dynamicWarp or {map=69,x=7,z=2}
    if show:warp({map=back.map,x=back.x or 7,z=back.z or 2,dir="down"}) then
      show:fadeIn()
      repeat show:wait(1) until show:faded()
    end
  end)
end

-- Where the way out begins: in the middle door behind the counter.
local function exit(map)
  if map==300 then return {map=map,warp=0,x=4,z=11,dir="down"} end
  return {map=map,warp=0,x=7,z=2,dir="down"}
end

local function tileNumber(n)
  return type(n)=="number" and n%1==0 and n>=0 and n<=65535
end

local function isDesk(p)
  if p.map==300 then return p.x==3 and p.z==15 end
  local row=Maps.all[p.map]
  return row~=nil and row.matrix==73 and p.x==6 and p.z==6
end

-- Continue and Union Room trade saves both need a concrete, open map.
function UnionRoom.validWarp(to)
  return type(to)=="table" and type(to.map)=="number" and Maps[to.map]~=nil
    and tileNumber(to.x) and tileNumber(to.z)
end

local function direction(dir)
  if directions[dir] then return dir end
  return dirs[dir] or "down"
end

-- FieldTask_ContinueGame_Normal: Continue after a Union Room desk save, the
-- credits or a Battle Frontier desk save warps to dynamicWarp (resolving a
-- real Union Room desk first, and guarding missing or malformed warps).
function UnionRoom.resume(p)
  if not p or not p.flags or not p.flags[desk] then return end
  p.flags[desk]=nil
  if isDesk(p) then p.dynamicWarp=exit(p.map) end
  local to=p.dynamicWarp
  if not UnionRoom.validWarp(to) then
    if p.map==306 then to=bedroom else return end
  end
  p.map,p.x,p.z,p.y,p.dir=to.map,to.x,to.z,nil,direction(to.dir)
  p.actors,p.liftUp,p.travel=nil,nil,nil
end

-- UnionRoomRestoreObjects: the fifty places for others stay empty.
function UnionRoom.empty(s)
  for id=1,50 do
    local o=s.game.world:object(UnionRoom.map,id)
    if o then o.hidden=true end
  end
end

-- What the attendant says to the player's own sentence.
function UnionRoom.answer(s)
  local line=visit(s.game).line
  if line.bank~=4 then
    -- The kind of Trainer the player chose to look like (op 467); the first
    -- one for those who haven't.
    s.buffers[1]=s.game.dialogue:message(730,s.p.avatarClass or 60,nil,true)
    return 168
  end
  if line.words[1] then s.buffers[1]=Chat.word(s.cart,line.words[1]) end
  return 169+(line.number<20 and line.number or 0)
end

-- ------- the menu on the lower screen (layout 4 of touchscreen_menu_data.s)

-- What each place opens, by the numbers of FieldMenu: the Pokédex, the party
-- and the Bag move down for CHAT, and LOG stands where the Pokégear isn't.
local places={"chat",1,2,3,"log",5,7,8}
local pictures={chat=45,log=48}
local words={chat=34,log=35}
function UnionRoom.menu(menu,game)
  local icons={}
  for slot,what in ipairs(places) do
    if pictures[what] then
      icons[slot]={caption=game.dialogue:message(196,words[what]),
        Art.cell(game.cart,"a/0/1/4",pictures[what],16,0,14,0),Art.cell(game.cart,"a/0/1/4",pictures[what],16,0,14,1)}
    else icons[slot]=menu.icons[what] end
  end
  menu.icons,menu.places=icons,places
  if not icons[menu.cursor] then menu.cursor=1 end
end

local open={}
function open.chat(game)
  game.menu=nil
  Chat.write(game,Chat.new(),function(line)
    if line then
      local here=visit(game)
      here.line,here.fresh=line,true
    end
  end)
end

function open.log(game)
  local here=visit(game)
  -- The log takes in the last sentence only when it is looked at.
  if here.fresh then
    here.fresh=nil
    local log=here.log
    log[#log+1]={name=game.player.name,sprite=game.player.sprite,text=Chat.text(game,here.line)}
    if #log>30 then table.remove(log,1) end
  end
  game.fieldPanel=true
  game.menu=ChatLog.new(game,here.log,function() game.menu=nil end)
end

function UnionRoom.open(game,what) return open[what](game) end

return UnionRoom
