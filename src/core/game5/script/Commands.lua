-- English Black and White field commands. Each handler consumes its own operands.
-- Unknown variants fail at the instruction instead of guessing its length.
local Species = require("src.core.game5.Species")
local Scenes = require("src.core.game5.Scenes")
local Lifecycle = require("src.core.game5.Lifecycle")
local Common = require("src.core.game5.script.Common")
local Road = require("src.core.game5.script.Road")
local C = {}
local dirs = {[0]="up","down","left","right"}
local opposite = {up="down",down="up",left="right",right="left"}

local function white(g)
  return (g.version or g.cart and g.cart.version)=="white"
end

local conditions = {
  [0]=function(a,b) return a<b end,
  function(a,b) return a==b end,
  function(a,b) return a>b end,
  function(a,b) return a<=b end,
  function(a,b) return a>=b end,
  function(a,b) return a~=b end,
  function(a,b) return a~=0 or b~=0 end,
  function(a,b) return a~=0 and b~=0 end,
}
local function test(op,a,b)
  return assert(conditions[op],"unsupported comparison "..op)(a,b)
end

C[0x02] = function(s)
  assert(#s.moves==0, "unfinished movement")
  assert(not s.pendingRemoval or s.g.player.flags[s.pendingRemoval],"unfinished actor removal")
  s.done=true
end
C[0x03] = function(s) Road.wait(s,s:word()) end
C[0x7a] = Road.drop
C[0x252] = Road.banner
C[0x04] = function(s) s:call(s:relative()) end
C[0x05] = function(s) s:jump(assert(table.remove(s.calls),"return without call")) end
C[0x08] = function(s) s:push(s:word()) end
C[0x09] = function(s) s:push(s:read(s:word())) end
C[0x0a] = function(s) s:write(s:word(),s:pop()) end
C[0x10] = function(s) s:push(s.g.player.flags[s:value()] and 1 or 0) end
C[0x11] = function(s)
  local b,a=s:pop(),s:pop()
  s:push(test(s:word(),a,b) and 1 or 0)
end
C[0x13] = function(s)
  local id=s:word()
  s:write(id,require("bit").bor(s:read(id),s:value()))
end
C[0x19] = function(s) s.a,s.b=s:read(s:word()),s:word() end
C[0x1c] = function(s) Common.run(s,s:word()) end
C[0x1d] = function(s)
  -- Common event 2809 returns while the player still lifts the item.
  if s.member==862 and s.entry==10 then C[0x65](s) end
  C[0x02](s)
end
C[0x1e] = function(s) s:jump(s:relative()) end
C[0x1f] = function(s)
  local op,target=s:byte(),s:relative()
  if op==255 then
    if s:pop()==0 then s:jump(target) end
  elseif test(op,assert(s.a,"missing comparison"),s.b) then s:jump(target) end
end
C[0x21] = function(s)
  local entry=s:word()
  local nextOp=s.r.u16(s.pc)
  local pit=s.member==328 and entry==1 and nextOp==0xd8
  if s.member==274 and s.entry==3 and s.hook==4 and entry==4 and nextOp==2 then
    s.afterInit=entry
    return
  end
  if s.member==556 and s.at==0x9f5 and entry==15 and nextOp==5
      and s.result=="win" and s.trainer==(white(s.g) and 586 or 587) and s:read(0x40b6)==4 then
    s.afterEvent=entry
    return
  end
  local station=(s.member==296 or s.member==298) and entry==9 and nextOp==0xa6
    or s.member==836 and s.entry==8 and entry==10342 and nextOp==0x1ae
    or (s.member==470 and s.entry==1 or s.member==294 and s.entry==2) and entry==4 and nextOp==0x1ae
  assert(not s.nextEntry and entry>0 and (station or nextOp==0xc4 or nextOp==0xbf or nextOp==0xc2 or pit),
    "unsupported arrival script")
  s.nextEntry=entry
end
C[0x23] = function(s) Lifecycle.setFlag(s.g,s:value(),true) end
-- Overlay 21 +0x446d4 only tells nearby systems what the player is doing.
C[0x1f0] = function(s) s:value() s:value() end
C[0x24] = function(s) Lifecycle.setFlag(s.g,s:value(),nil) end
C[0x25] = function(s)
  local flag=s:value()
  s:write(s:word(),s.g.player.flags[flag] and 1 or 0)
end
C[0x26] = function(s)
  local id=s:word()
  s:write(id,s:read(id)+s:value())
end
C[0x27] = function(s)
  local id=s:word()
  s:write(id,s:read(id)-s:value())
end
C[0x28] = function(s) s:write(s:word(),s:word()) end
C[0x29] = function(s) s:write(s:word(),s:read(s:word())) end
C[0x2a] = function(s) s:write(s:word(),s:value()) end
C[0x2b] = function(s)
  local id=s:word()
  s:write(id,s:read(id)*s:value())
end

-- The host already owns input from event start through the final resume.
C[0x2e] = function(s) s.locked=true end
C[0x2f] = function(s) s.locked=false end
C[0x30] = function(s) s.g.field:clearAnimation() end

local function fill(s,text)
  return (text:gsub("{(%x+):(%d+)}",function(kind,key)
    if kind=="be01" then return "\f" end
    if kind=="be00" then return "\n" end
    if kind=="ff00" or kind:find("^be0[2-9]$") then return "" end
    return assert(s.slots[tonumber(key)],"unsupported message token "..kind..":"..key)
  end))
end

-- Do small balloons join this one before it closes?
local function joined(s)
  local at=s.pc
  while at+2<=s.r.size do
    local op=s.r.u16(at)
    if op==0x3a then return true end
    local width=({[3]=2,[0x64]=6,[0x65]=0})[op]
    if not width then return false end
    at=at+2+width
  end
  return false
end

local function message(s,id,system)
  local text=s.g.text:get(s.bank,id,true)
  local nextOp=s.pc+2<=s.r.size and s.r.u16(s.pc)
  local prompt=nextOp==0x47 or nextOp==0xb2 or nextOp==0xb0
  -- The speaker may turn before opening the choice (member 390).
  -- Keep the question pending and execute the track and wait normally.
  if nextOp==0x64 and s.pc+12<=s.r.size then
    prompt=s.r.u16(s.pc+8)==0x65 and s.r.u16(s.pc+10)==0x47
  end
  -- The League attendant marks the introduction heard before jumping
  -- to the repeat question's choice. Only inspect the instructions here.
  local jump=s.pc
  if nextOp==0x23 and jump+6<=s.r.size then jump=jump+4 end
  -- Anville Town's traders record their introduction in a variable.
  if nextOp==0x28 and jump+8<=s.r.size and s.r.u16(jump+6)==0x1e then jump=jump+6 end
  if jump+6<=s.r.size and s.r.u16(jump)==0x1e then
    local target=jump+6+s.r.s32(jump+2)
    prompt=target>=s.base and target+2<=s.r.size and s.r.u16(target)==0x47
  end
  -- Some questions initialize their result register before opening the
  -- choice. Leave that instruction to the normal bounded dispatch.
  if nextOp==0x28 and s.pc+10<=s.r.size then
    prompt=prompt or s.r.u16(s.pc+6)==0x47 and s.r.u16(s.pc+2)==s.r.u16(s.pc+8)
  end
  text=fill(s,text)
  if system and not s.focus then s.g.speaker="system" end
  s.voice=s.g.speaker
  if prompt then
    local before,last=text:match("^(.*)\f(.-)%s*$")
    if before and last~="" then s.g:say(before,nil,true) else last=text:gsub("%s+$","") end
    s.prompt,s.asker=last,{speaker=s.g.speaker,top=s.g.textTop}
  elseif not text:match("\f%s*$") and joined(s) then
    -- The script goes on without a button once the last line is out.
    local g=s.g
    g:say(text,true)
    g.attended=true
    while g:printing() do coroutine.yield() end
    g.balloon,g.balloonTop=g.speaker,g.textTop
  else s.g:say(text,nil,true) end
  s.g.speaker=nil
end

C[0x34] = function(s)
  local id=s:value()
  s:word() -- window
  message(s,id,true)
end
C[0x38] = function(s)
  local id=s:value()
  s:byte()
  message(s,id,true)
end
C[0x4a]=function(s)
  local id,position=s:value(),s:byte()
  assert(position<=2,"unsupported dialogue position")
  s.g.textTop=position==1
  message(s,id,true)
  s.g.textTop=nil
end
-- Overlay 21 0x021b09ec: 1, 3 and 5 stand at the top, 3 and 4 point
-- from the left, 5 and 6 from the right. 0 (0x021b0a40) looks at the row
-- of the speaker.
local function speak(s,id,position)
  local g,actor=s.g,nil
  if id==255 then actor=g.player
  else
    for _,a in ipairs(g.field and g.field.actors and g.field:actors(g.player) or {}) do
      if a.id==id then actor=a break end
    end
  end
  if position==0 and actor then position=actor.y<g.player.y and 1 or 2 end
  g.textTop=position%2==1
  if actor then g.speaker=("#%d%s"):format(id,position>=5 and "R" or position>=3 and "L" or "") end
end
local function actorMessage(s,variant)
  local bank,id=s:word(),s:value()
  assert(bank==0x400,"unsupported message bank selector")
  if variant then
    local other=s:value()
    -- In the edition handler (+0x28f74) the third value is passed
    -- to the dialogue routine. Black uses the second line of the pair;
    -- White uses the first.
    if (variant=="edition" and not white(s.g))
        or (variant=="gender" and s.g.player.gender=="girl") then
      id=other
    end
  end
  local actor,position=s:value(),s:word()
  s:word() -- window style
  speak(s,actor,position)
  message(s,id,false)
  s.g.textTop=nil
end
C[0x3c] = function(s) actorMessage(s) end
C[0x48] = function(s) actorMessage(s,"gender") end
C[0x49] = function(s) actorMessage(s,"edition") end
C[0x3d] = function(s)
  local bank,id=s:word(),s:value()
  assert(bank==0x400,"unsupported message bank selector")
  local position=s:word()
  s:word()
  if s.object then speak(s,s.object.id,position) end
  message(s,id,false)
  s.g.textTop=nil
end
C[0x43] = C[0x34] -- signs
-- A timed wait may keep the last page visible. An explicit close
-- removes it, including before the release effect in member 556.
local function close(s)
  local g=s.g
  local open=g.balloon
  if open and open~="system" then
    g.speaker,g.textTop,g.scrollFrom=open,g.balloonTop,nil
    Scenes.timed(g,"closeText",8/60)
  end
  g.speaker,g.textTop,g.page,g.balloon,g.attended=nil,nil,nil,nil,nil
end
C[0x32],C[0x36],C[0x39],C[0x3e],C[0x3f],C[0x44]=close,close,close,close,close,close
C[0x4b]=function(s)
  local g=s.g
  if g.attended and g.balloon then
    g.attended=nil
    g.speaker,g.textTop=g.balloon,g.balloonTop
    g.mode,g.waited="dialogue",0
    coroutine.yield()
  end
  close(s)
end
C[0x3a] = function(s)
  local id,x,y,slot=s:value(),s:value(),s:value(),s:word()
  require("src.core.game5.field.Bubbles").open(s.g,slot,fill(s,s.g.text:get(s.bank,id,true)),x,y)
end
C[0x3b] = function(s) require("src.core.game5.field.Bubbles").close(s.g,s:word()) end
-- A choice stands beside its question, in the speaker's balloon.
local function asking(s,fn)
  local g,by=s.g,s.asker or {}
  local top=g.textTop
  g.speaker,g.textTop=by.speaker,by.top or top
  local result=fn()
  g.speaker,g.textTop=nil,top
  s.prompt,s.asker=nil,nil
  return result
end
C[0x47] = function(s)
  local dest=s:word()
  local prompt=assert(s.prompt,"choice without prompt")
  s:write(dest,asking(s,function() return s.g:ask(prompt) end) and 0 or 1)
end
C[0x4c] = function(s) s.slots[s:byte()]=s.g.player.name end
C[0x4d] = function(s) s.slots[s:byte()]=s.g.text:get(54,s:value()) end
C[0x50] = function(s)
  local key,id=s:byte(),s:value()
  local machine=require("src.core.game5.Inventory").info(s.g.cart,id).machine
  s.slots[key]=s.g.battle.data:move(assert(machine,"missing machine")).name
end
-- 0x0201ee84 reads species (field 5) from the selected party member.
C[0x53] = function(s)
  local key,index=s:byte(),s:value()
  local mon=assert(s.g.player.party[index+1],"missing party member")
  s.slots[key]=s.g.battle:name(mon.id,mon.form)
end
C[0x56] = function(s) s.slots[s:byte()]=s.g.text:get(199,s:value()) end
C[0x57] = function(s) s.slots[s:byte()]=s.g.battle:name(s:value()) end
C[0x5c] = function(s)
  local key,n=s:byte(),s:value()
  s:word() -- display width
  s.slots[key]=tostring(n)
end

-- Queue simultaneous tracks until WaitAnimeTasks, including signed
-- backwards displacements into previously used tracks.
C[0x64] = function(s)
  assert(#s.moves<32,"too many movement tracks")
  local id,target=s:value(),s:relative()
  assert(target>=s.base and target<=s.r.size-4,"invalid movement destination")
  s.moves[#s.moves+1]={id=id,at=s.at}
end
C[0x68] = function(s)
  s:write(s:word(),s.g.player.x)
  s:write(s:word(),s.g.player.y)
end
C[0x6c] = function(s)
  local id=s:value()
  for _,track in ipairs(s.moves) do
    if track.id==id then C[0x65](s) break end
  end
  local pose=s.g.field:pose(s.g.player)
  for _,actor in ipairs(pose and pose.list or {}) do
    if actor.id==id then
      actor.hidden=true
      -- A Despawn survives the end of the animation. Keldeo's party
      -- returns to its balls without setting permanent hide flags.
      if s.zone.actors[id] then
        local p=s.g.player
        local services=require("src.core.game5.Services").care(p)
        if not services.removed or services.removed.map~=p.map then
          services.removed={map=p.map,ids={}}
        end
        services.removed.ids[id]=true
      end
      return
    end
  end
  -- The leader removes the upstairs attendant from the bottom deck.
  -- There is no actor in this pose. Require the scripted hide flag
  -- before committing the event, just as on the visible floor.
  if s.zone.id==97 and id==16 and s.g.player.liftHeight==-944 then
    local actor=assert(s.zone.actors[id],"missing lift attendant")
    assert(actor.flag==598,"unexpected lift attendant")
    s.pendingRemoval=actor.flag
    return
  end
  error("missing animated actor "..id)
end
C[0x74] = function(s)
  local actor=s.object
  if s.member==883 then
    assert(actor and actor.active and actor.dir==opposite[s.g.player.dir],"street actor moved")
    return
  end
  if actor and actor.dir then
    s.g.field:animate(s.g.player,{script=s.r,commands={
      {id=actor.id,dir=opposite[s.g.player.dir],turn=true}}},1/30)
  end
end
local function battle(s,ally,returned)
  local id,partner,mode=s:value(),s:value(),returned and s:value() or s:word()
  assert(mode<=1,"unsupported trainer battle")
  if returned then
    local trades=s.g.player.services and s.g.player.services.trades
    local slot=s:value()
    returned=trades and trades[slot] or nil
  end
  -- The two actors of a shared doubles team resolve to one roster.
  s.result=s.g:fight("trainer",{trainerId=id,secondTrainerId=partner~=0 and partner~=id and partner or nil,
    allyTrainerId=ally,returned=type(returned)=="table" and returned or nil})
  assert(s.result=="win" or s.result=="lose","missing battle result")
  s.trainer=id
end
C[0x85] = function(s) battle(s) end
C[0x86] = function(s) battle(s,s:value()) end
C[0x94] = function(s) battle(s,nil,true) end
C[0x8c] = function(s)
  assert(s.result=="lose","blackout without defeat")
  assert(require("src.core.game5.Story").blackout(s.g))
  s.done=true
end
C[0x8d] = function(s)
  assert(s.result,"missing battle")
  s:write(s:word(),s.result=="win" and 1 or 0)
end
C[0x8e] = function(s)
  assert(s.result,"missing completed battle")
  -- Restore the field under the battle fade without dropping event actors.
  Scenes.reveal(s.g,4)
end
C[0x98] = function(s) s.g:music(s:value()) end
C[0x9e] = function(s) s.g:music(s.zone.music) end
C[0x9f] = function(s) s.g:music(s:value()) end
C[0xa1] = function(s) s.g.audio:fadeMusic(0,s:word()) end
C[0xa2] = function(s)
  local volume,ticks=s:word(),s:word()
  assert(volume<=127,"invalid music volume")
  s.g.audio:fadeMusic(volume==0 and 127 or volume,ticks,true)
end
C[0xa6] = function(s)
  s.effect=s:value()
  s.g.audio:effect(s.effect)
end
C[0xa7] = function(s)
  if not s.effect then return end
  s.g.audio:stopEffect(s.effect)
  s.effect=nil
end
C[0xa8] = function(s)
  for _=1,600 do
    if not s.effect or not s.g.audio:effectPlaying(s.effect) then return end
    Scenes.timed(s.g,"wipe",1/60)
  end
  error("sound wait timed out")
end
C[0xa9] = function(s) s.g.audio:fanfare(s:value()) end
C[0xaa] = function(s) Scenes.waitFanfare(s.g) end
C[0xab] = function(s) s.g.audio:cry(s:value(),s:word()) end
C[0xac] = function(s)
  for _=1,600 do
    if not s.g.audio:cryPlaying() then return end
    Scenes.timed(s.g,"wipe",1/60)
  end
  error("cry wait timed out")
end
C[0xb2] = function(s)
  s:byte() -- right edge, always 31
  local y=s:byte()
  local cursor,cancel,dest=s:value(),s:byte(),s:word()
  s.menu={y=y,cursor=cursor,cancel=cancel~=0,dest=dest,about={}}
end
C[0xaf] = function(s)
  local id,about,value=s:word(),s:word(),s:value()
  assert(s.menu and #s.menu<32,"unexpected menu option")
  local m=s.menu
  m[#m+1]={label=fill(s,s.g.text:get(s.bank,id,true)),value=value}
  if about~=0xffff then m.about[#m]=fill(s,s.g.text:get(s.bank,about,true)) end
end
C[0xb0] = function(s)
  local m=s.menu
  assert(m and #m>0,"menu without options")
  s.menu=nil
  local g,prompt=s.g,s.prompt
  local rows={}
  for i,row in ipairs(m) do rows[i]=row.label end
  local by=s.voice
  local box={y=m.y,cancel=m.cancel,about=next(m.about) and m.about,speech=by and by~="system",prompt=prompt~=nil}
  local index=asking(s,function()
    if prompt then g:say(prompt,true) end
    local index=require("src.core.game5.menu.Services").choose(g,prompt or "",rows,math.min(m.cursor+1,#rows),box)
    g.balloon,g.balloonTop=g.speaker,g.textTop
    return index
  end)
  s.limit.left=4096
  -- Overlay 10 +0x57f4 returns 0xfffe for B.
  s:write(m.dest,index and m[index].value or 0xfffe)
end
C[0xb1]=C[0xb0]
C[0xb3] = function(s)
  local screens,from,to,speed=s:word(),s:word(),s:word(),s:word()
  assert((screens==3 or screens==12) and from<=16 and to<=16 and speed>0,"unsupported brightness")
  s.white=screens==12
  -- ARM9 0x0204e720: two levels at a time, speed+1 frames apart.
  s.fadeTicks=math.floor(speed/2)+1+math.max(0,math.ceil(math.abs(to-from)/2)-1)*(speed+1)
  s.darken=to>from
  if s.roadArrival then
    -- Both brightness ramps begin during a pan. B4 polls completion.
    if s.darken then
      s.g.reveal=nil
      s.g.cover={view="field",white=s.white,fade=s.fadeTicks/60,start=s.g.time}
    else
      s.g.blackHold=nil
      Scenes.reveal(s.g,s.fadeTicks,s.white)
    end
    s.fadeEnd=s.g.time+s.fadeTicks/60
  end
end
C[0xb4] = function(s)
  if s.member==428 and s.entry==1 and s.fade=="fastCover" then
    C[0x1b1](s)
    s.g.blackHold=true
    return
  end
  if s.member==272 and s.entry==6 and s.fade=="fastReveal" then
    s.fade=nil
    return
  end
  if s.fade and not s.fadeTicks then return C[0x1b1](s) end
  assert(s.fadeTicks,"wait without brightness")
  if s.fadeEnd then
    local left=s.fadeEnd-s.g.time
    if left>0 then Scenes.timed(s.g,"wipe",left) end
    if s.darken then s.g.cover,s.g.blackHold=nil,true end
    s.fadeEnd=nil
  elseif s.darken then
    Scenes.cover(s.g,"field",s.fadeTicks,s.white)
    s.g.blackHold=s.white and "white" or true
  else
    s.g.blackHold=nil
    Scenes.reveal(s.g,s.fadeTicks,s.white)
    Scenes.timed(s.g,"wipe",s.fadeTicks/60)
  end
  s.fadeTicks=nil
end
C[0xb6] = function(s)
  local id,n,dest=s:value(),s:value(),s:word()
  local removed=require("src.core.game5.Inventory").remove(s.g.player,id,n)
  s:write(dest,removed and 1 or 0)
end
C[0xc2] = function(s)
  local zone,x,y,dir=s:value(),s:value(),s:value(),s:word()
  local g=s.g
  local map=g.field:mapName(zone)
  s.target=g.field:zone(map)
  assert(s.target and dirs[dir],"missing warp destination")
  Scenes.cover(g,"field",8)
  g:place({map=map,x=x,y=y,dir=dirs[dir]})
  Scenes.reveal(g,8)
end
C[0xbe] = C[0xc2]
-- The warp onto a path takes the line, the distance and the column.
C[0x25a]=function(s)
  local zone,rail,x,column,dir=s:value(),s:value(),s:value(),s:value(),s:word()
  local g=s.g
  local map=g.field:mapName(zone)
  s.target=g.field:zone(map)
  local data=g.field:railData(map)
  local line=assert(s.target and data and data.lines[rail],"missing rail destination")
  local lane=column-line.startWidth
  assert(require("src.core.game5.field.RailData").tile(data,rail,x,lane),"invalid rail destination")
  g:place({map=map,x=x,y=lane,dir=assert(dirs[dir]),rail=rail})
end
-- The two selectors use the same national species IDs as the player's
-- records. Mode zero queries sightings, mode one queries ownership.
local function dex(s)
  local mode=s:value()
  if mode==0 then return s.g.player.seen or {} end
  assert(mode==1,"unsupported Pokédex query")
  return require("src.core.game5.menu.Records").caught(s.g.player)
end
C[0xdd]=function(s)
  local entries=dex(s)
  s:write(s:word(),require("src.core.game5.menu.Records").count(entries))
end
C[0xd8]=function(s)
  -- pokeblack/asm/overlay_010_02155160.s:10877
  local row=require("src.core.game5.field.Maps").switches[s:value()]
  s:write(s:word(),row and s:read(row[1])==row[2] and 1 or 0)
end
C[0xde]=function(s)
  local kind,id=s:value(),s:value()
  assert(Species.known(id),"invalid Pokédex species")
  if kind==0 then
    local female=s.g.battle.data:personal(id).genderRatio==254
    require("src.core.game5.Party").sight(s.g.player,{id=id,gender=female and 1 or nil})
  end
end
C[0xdf]=function(s)
  local entries,id=dex(s),s:value()
  assert(Species.known(id),"invalid Pokédex species")
  s:write(s:word(),(entries[Species.key(id)] or entries[id]) and 1 or 0)
end
C[0x1d2]=function(s) s.g.player.dexUpgrade=true end
-- Party queries return a zero-based slot. The end of the party is
-- the sentinel when no eligible member remains (ARM9 0x0201ad58).
C[0x10d]=function(s)
  local dest,mode=s:word(),s:value()
  assert(mode==1 or mode==2,"unsupported party selection")
  local party=s.g.player.party
  for i,mon in ipairs(party) do
    if not mon.egg and (mode==1 or mon.hp>0) then
      return s:write(dest,i-1)
    end
  end
  s:write(dest,#party)
end
C[0xfc]=function(s)
  local dest,index=s:word(),s:value()
  local mon=s.g.player.party[index+1]
  if not mon or mon.egg then return s:write(dest,0) end
  s:write(dest,mon.friendship or s.g.battle.data:personal(mon.id,mon.form).friendship)
end
C[0xfe]=function(s)
  local dest,index=s:word(),s:value()
  local mon=assert(s.g.player.party[index+1],"missing party member")
  s:write(dest,mon.egg and 650 or mon.id)
end
-- The transfer records specify x, height in tiles, y, then direction.
-- Limit floor changes to supplied transfers with a verified arrival.
C[0xc4] = function(s)
  local id,x,height,y,dir=s:value(),s:value(),s:value(),s:value(),s:value()
  local gates=require("src.core.game5.script.Gates")
  if gates.index(s) then return gates.transfer(s,id,x,height,y,dir) end
  if s.member==428 then return Road.transfer(s,id,x,height,y,dir) end
  if require("src.core.game5.script.Trains").transfer(s,id,x,height,y,dir) then return end
  if require("src.core.game5.script.SubwayStop").transfer(s,id,x,height,y,dir) then return end
  local summit=s.member==426 and s.entry==1 and s.nextEntry==4 and id==205 and x==179
      and height==3 and y==146 and dir==0 and s:read(0x40a7)==9
  local relic=s.member==330 and s.entry==1 and s.nextEntry==5 and id==158 and x==61
      and height==0 and y==32 and dir==1 and s:read(0x409f)==1
  local island=s.member==72 and s.entry==3 and s.nextEntry==13 and id==235 and x==295
      and height==1 and y==748 and dir==3
  local ferry=height==0 and (s.member==74 and s.entry==3 and s.nextEntry==1
      and id==147 and x==407 and y==762 and dir==2
    or s.member==294 and s.entry==2 and s.nextEntry==4
      and id==37 and x==12 and y==11 and dir==3)
  local tower=s.nextEntry==9 and height==0 and y==5 and dir==1 and
    ((s.member==296 or s.member==298) and id==149 and x==10 or s.member==298 and id==148 and x==14)
  if tower or ferry or summit or relic or island then
    local field=s.g.field
    local map=field:mapName(id)
    s.target=assert(field:zone(map),"missing exterior")
    s.g:place({map=map,x=x,y=y,dir=dirs[dir]})
    return
  end
  local down=s.zone.id==98 and s.entry==1 and id==97 and s.nextEntry==15
    and x==17 and height==50 and y==25
  local up=s.zone.id==97 and s.entry==16 and id==98 and s.nextEntry==2
    and x==5 and height==0 and y==4 and s.g.player.liftHeight==800
  assert((down or up) and dir==0,"unsupported lift destination")
  local field=s.g.field
  assert(require("src.core.game5.field.Lifts").available(field))
  local map=field:mapName(id)
  s.target=assert(field:zone(map),"missing lift destination")
  s.g:place({map=map,x=x,y=y,dir=dirs[dir],liftHeight=down and height*16 or nil})
end
C[0x103] = function(s)
  local dest,mode=s:word(),s:word()
  if mode==5 then return s:write(dest,6-#s.g.player.party) end
  -- Bad Eggs, which a save here cannot hold.
  if mode==4 then return s:write(dest,0) end
  assert(mode<=2,"unsupported party count")
  local count=0
  for _,mon in ipairs(s.g.player.party) do
    if mode==0 or not mon.egg and (mode==1 or mon.hp>0) then count=count+1 end
  end
  s:write(dest,count)
end
C[0x104] = function(s) s.g.battle:heal(s.g.player) end

C[0x14b] = function(s) s.app=true end
C[0x14a] = function(s) s.app=nil end
C[0x155] = function(s)
  local id=s:value()
  assert(s.app and id>=1 and id<=6,"unsupported Xtransceiver call "..id)
  require("src.core.game5.Xtransceiver").run(s.g,id)
end
C[0x1ae] = function(s) s.fade="cover" end
C[0x1ad] = function(s) s.fade="reveal" end
C[0x1af] = C[0x1ad]
C[0x1b5] = function(s)
  s.fade="fastReveal"
  if s.member==272 and s.entry==6 then
    s.g.blackHold=nil
    Scenes.reveal(s.g,4)
  end
end
C[0x1b6] = function(s) s.fade="fastCover" end
C[0x1d3] = function(s)
  local id,x,y=s:word(),s:word(),s:word()
  if s.member==556 and s.entry==15 and s.at==0xe42 and id==1 and x==0 and y==0 then
    s.focus="challenge"
    return
  end
  if s.member==556 and s.at==0x1555 and id==2 and x==0 and y==1 then
    s.focus="farewell"
    return
  end
  assert(s.zone.id==64 and id==0 and x==0 and y==0,"unsupported dialogue presentation")
  s.focus=true
  s.g.textTop=true
end
C[0x1d5] = function(s)
  -- The presentation is opened once. Overlay 82 resets the text
  -- window for each following message, including edition branches.
  assert((s.focus=="farewell" or s.focus=="challenge") and s.r.u16(s.pc)==0x38 and s.r.u8(s.pc+4)==2,
    "unsupported presentation window")
  s.g.textTop=true
end
C[0x259] = function(s)
  local frames=s:word()
  assert(s.focus=="farewell" and s.at==0x15d0 and frames==160,"unsupported audio transition")
  local audio=s.g.audio
  if audio.ambient then audio:ambient(nil) end
  -- Audio ramps are measured in 30 Hz ticks. The script continues
  -- during this 60 Hz fade, including the final two dialogue lines.
  audio:fadeMusic(0,frames/2)
end
C[0x1d4] = function(s)
  assert(s.focus,"unmatched dialogue presentation")
  s.g.textTop,s.focus=nil,nil
end
C[0x1b1] = function(s)
  if s.fade=="reveal" or s.fade=="fastReveal" or s.fade=="whiteReveal" then s.g.blackHold=nil end
  if s.fade=="cover" then Scenes.cover(s.g,"field",4)
  elseif s.fade=="reveal" then Scenes.reveal(s.g,4)
  elseif s.fade=="fastCover" then Scenes.cover(s.g,"field",4)
  elseif s.fade=="fastReveal" then Scenes.reveal(s.g,4)
  elseif s.fade=="whiteReveal" then Scenes.reveal(s.g,4,true)
  elseif s.fade=="whiteCover" then
    Scenes.cover(s.g,"field",4,true)
    s.g.blackHold="white"
  else error("unknown fade") end
  s.fade=nil
end

require("src.core.game5.script.FieldCommands")(C)
require("src.core.game5.script.Trainers").install(C)
require("src.core.game5.script.Gym")(C)
require("src.core.game5.script.Encounters").install(C)
require("src.core.game5.script.Members").install(C)
require("src.core.game5.script.Giveaways").install(C)
require("src.core.game5.script.Delivery").install(C)
require("src.core.game5.script.Records").install(C)
require("src.core.game5.script.Stage").install(C)
require("src.core.game5.field.Release").install(C)
require("src.core.game5.field.Harbor").install(C)
require("src.core.game5.field.Roamers").install(C)
require("src.core.game5.field.Phenomena").install(C)
require("src.core.game5.field.Weather").install(C)
require("src.core.game5.script.Storm").install(C)
require("src.core.game5.script.DayCare").install(C)
require("src.core.game5.field.GateBoard").install(C)
require("src.core.game5.audio.Layers").install(C)
C[0x243]=C[0x34] -- stone tablets
require("src.core.game5.battle.Final").install(C)
require("src.core.game5.script.Clear").install(C)
require("src.core.game5.field.Dive").install(C)
require("src.core.game5.script.Elevator").install(C)
require("src.core.game5.script.Postgame").install(C)
require("src.core.game5.script.Stadium").install(C)
require("src.core.game5.field.Coaster").install(C)
require("src.core.game5.field.Lifts").install(C)
require("src.core.game5.field.Dragons").install(C)
require("src.core.game5.field.RelicCastle").install(C)
require("src.core.game5.field.League").install(C)
local IceGym=require("src.core.game5.field.IceGym")
IceGym.install(C)
-- The trigger stores cardinal directions as 1..4. Action 32..35
-- turns the player on the spot before the ramp checks its switch.
C[0x77]=function(s)
  local g,p=s.g,s.g.player
  local trigger=g.field:triggerAt(p,p.x,p.y)
  assert(s.zone.id==114 and trigger and trigger.script==s.entry and
    trigger.facing and dirs[trigger.facing-1],"unsupported trigger direction")
  local dir=dirs[trigger.facing-1]
  if p.dir~=dir then
    Scenes.field(g,{script=s.r,commands={{id=255,dir=dir,turn=true,frames=8}}})
  end
end
C[0x195]=function(s)
  local index=s:value()
  assert(s.zone.id==114 and s.entry==({7,8,9,10,12,11,14,13})[index+1],"unsupported ice ramp")
  IceGym.activate(s.g,index)
end
require("src.core.game5.script.Musical").install(C)
local function play(s,scene,id,param)
  local ok,played,reason=pcall(scene.play,s.g,id,param)
  if not ok or not played then
    scene.release(s.g)
    error(ok and (reason or "field scene failed") or played)
  end
end
C[0x1a1]=function(s)
  local id=s:value()
  local relic=s.member==316 and s.entry==5 and id==4
  local museum=s.member==32 and s.entry==12 and id==11
  assert(relic or museum,"unsupported departure")
  play(s,require("src.core.game5.field.RelicExit"),id)
  for _,actor in ipairs(s.g.field:pose(s.g.player).list) do
    if actor.id==id then actor.hidden=true return end
  end
  error("missing departing actor")
end
require("src.core.game5.field.Wheel").install(C,function(s,id,param)
  if s.member==426 and s.entry==1 and (id==13 or id==14) and param==0 then
    return play(s,require("src.core.game5.field.Summit"),id,param)
  elseif s.member==288 and s.entry==1 and id==6 and param==0 then
    return play(s,require("src.core.game5.field.CastleRise"),id,param)
  elseif s.member==556 and s.entry==3 and param==0 and
      ((s.at==0x4df and id==11) or (s.at==0x653 and id==9)
        or (s.at==0x4cf and id==12) or (s.at==0x643 and id==10)) then
    return play(s,require("src.core.game5.field.CastleDemo"),id,param)
  elseif s.entry==3 and param==0 and (s.member==72 and id==16 or s.member==74 and id==4) then
    return play(s,require("src.core.game5.field.Cruise"),id,param)
  end
  assert(id==15 and param==0,"unsupported field scene "..id.."/"..param)
  assert(require("src.core.game5.field.Drawbridge").play(s.g,id,param))
end)
require("src.core.game5.script.Rewards").install(C)
require("src.core.game5.DexEvaluation").install(C)
require("src.core.game5.field.CastleEffect").install(C)
C[0x23f]=function(s)
  assert(s.member==556 and s.entry==3 and s.at==0x5df,"unsupported awakening")
  assert(require("src.core.game5.field.CastleEffect").awaken(s.g))
end
require("src.core.game5.script.RoyalUnova").install(C)
require("src.core.game5.script.City").install(C)
require("src.core.game5.script.Shops").install(C)
require("src.core.game5.script.Trains").install(C)
require("src.core.game5.script.Institute").install(C)
require("src.core.game5.script.SubwayStop").install(C)
require("src.core.game5.script.Phrases").install(C)
require("src.core.game5.script.Collectors").install(C)
require("src.core.game5.script.Townsfolk").install(C)
require("src.core.game5.script.CityActivities").install(C)
require("src.core.game5.script.UnityTower").install(C)
require("src.core.game5.script.Connections").install(C)
require("src.core.game5.script.Entralink").install(C)
require("src.core.game5.script.DreamForest").install(C)
return C
