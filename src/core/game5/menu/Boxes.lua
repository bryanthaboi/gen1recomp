-- The PC Box screen, overlay 170. The save changes when a Pokémon or an item
-- is put down, so whatever is held still belongs to the slot it came from.
local Cursor=require("src.core.game5.menu.BoxCursor")
local Inventory=require("src.core.game5.Inventory")
local Mail=require("src.core.game5.Mail")
local Progression=require("src.core.game5.Progression")
local Scenes=require("src.core.game5.Scenes")
local Storage=require("src.core.game5.Storage")
local View=require("src.core.game5.menu.BoxView")
local Boxes={}
local Screen={quiet=true,draw=View.draw,upper=View.upper}
Boxes.screen=Screen
local MOVE,CHOOSE,BUZZ,BACK,CLOSE=0x548,0x54c,0x54d,0x551,0x556
local directions={up=true,down=true,left=true,right=true}

local function inside(x,y,left,top,right,bottom) return x>=left and x<=right and y>=top and y<=bottom end

local function arrow(x,y)
  if inside(x,y,6,18,26,38) then return -1 end
  if inside(x,y,141,18,161,38) then return 1 end
end

function Screen.press(g,key)
  local s=g.service
  if key=="select" and not g.dualScreen then
    s.reading=not s.reading
    return g.audio:effect(MOVE)
  end
  if s.reading then
    if key=="b" then s.reading=nil g.audio:effect(BACK) end
    return
  end
  if s.dragging then return end
  if s.touch and not s.busy and (directions[key] or key=="a") then
    s.touch=nil
    return
  end
  s.touch=nil
  return g:resume("key",key)
end

function Screen.tap(g,x,y)
  local s=g.service
  if s.reading or s.dragging then return end
  if Cursor.at(s.places(),x,y) or y>=168 or arrow(x,y) then s.touch=true end
  return g:resume("tap",x,y)
end

function Screen.drag(g,x,y)
  local s=g.service
  if s.dragging then s.dragging={x,y} end
end

function Screen.lift(g)
  local s=g.service
  if not s.dragging then return end
  local x,y=s.dragging[1],s.dragging[2]
  s.dragging=nil
  return g:resume("lift",x,y)
end

local function input(g,s)
  g.service,g.mode=s,"services"
  return coroutine.yield()
end

local function holds(mon) return mon and mon.item and mon.item>0 end

local function new(g,mode)
  local p=g.player
  local s={screen=Screen,mode=mode,current=p.activeBox or 1,boxes=p.boxCount or Storage.boxes,cursor=1,scroll=1,
    canQuick=mode=="move" or mode=="items" or mode=="battle"}
  if s.current>s.boxes then s.current=1 end
  if mode=="deposit" then s.trayOpen,s.cursor=true,"t1" end
  function s.trayGroup() return mode=="battle" and "battle" or 0 end
  function s.mons(group) return Storage.group(p,group) or {} end
  function s.where(id)
    if type(id)=="number" then return s.current,id end
    local slot=id and id:match("^t(%d)$")
    if slot then return s.trayGroup(),tonumber(slot) end
  end
  function s.at(id)
    local group,slot=s.where(id)
    return group and s.mons(group)[slot]
  end
  function s.places()
    if s.places_ then return s.places_ end
    local footer=mode=="move" or (mode=="items" or mode=="battle") and not s.held and not s.quick
    if s.trayOpen then return Cursor.tray(footer) end
    return Cursor.box(s.side,footer)
  end
  function s.shown()
    if s.held then return s.held.mon end
    if s.lifted then return s.at(s.lifted) end
    if s.places_ then return end
    return s.at(s.cursor)
  end
  function s.dimmed() return s.trayOpen or s.faint end
  function s.arrows() return not s.dimmed() or s.placing and s.cursor=="title" end
  function s.pressing(dir) return s.turned==dir and g.time-s.turnedAt<8/60 end
  function s.footer()
    if s.placing then return {close=s.cursor~="title",back=true} end
    if s.jumping then return {back=true} end
    local items=mode=="items"
    if s.held or s.quick then
      return {label=mode=="move" and (s.side=="tray" and 70 or 69) or nil,back=s.held and "dim" or true,
        summary=not items and ((s.held or s.at(s.cursor)) and true or "dim") or nil}
    end
    local label
    if s.canQuick then label=s.trayOpen and 70 or mode=="battle" and 71 or 69 end
    return {label=label,close=true,back=true}
  end
  return s
end

local function sound(g,id) g.audio:effect(id) end

-- Waits for a button, or a tap anywhere.
local function tell(g,s,id,name)
  s.message,s.busy=type(id)=="string" and id or View.text(g,id,name),true
  repeat
    local kind,key=input(g,s)
  until kind=="tap" or key=="a" or key=="b"
  sound(g,CHOOSE)
  s.message,s.busy=nil,nil
end

local function refuse(g,s,id,name)
  sound(g,BUZZ)
  tell(g,s,id,name)
end

local function ask(g,s,id,no)
  s.message,s.busy,s.asking=View.text(g,id),true,{at=no and 2 or 1}
  local result
  while result==nil do
    local kind,a,b=input(g,s)
    if kind=="tap" then
      if inside(a,b,192,96,255,143) then
        s.asking.at=b<120 and 1 or 2
        result=s.asking.at==1
      end
    elseif a=="up" or a=="down" then
      s.asking.at=3-s.asking.at
      sound(g,MOVE)
    elseif a=="a" then result=s.asking.at==1
    elseif a=="b" then result=false end
  end
  sound(g,result and CHOOSE or BACK)
  s.message,s.busy,s.asking=nil,nil,nil
  return result
end

local function travel(g,s,key)
  local to,from=Cursor.move(s.places(),s.cursor,s.from,key)
  if to=="above" or to=="below" then
    s.scroll=(s.scroll+(to=="above" and -2 or 0))%s.boxes+1
    return sound(g,MOVE)
  end
  if to~=s.cursor then sound(g,MOVE) end
  s.cursor,s.from=to,from
end

-- Rows hold text ids from bank 9. others lets a tap reach another Pokémon.
local function choose(g,s,rows,text,at,others)
  s.message=text
  s.menu={rows={}}
  for i,id in ipairs(rows) do s.menu.rows[i]={id} end
  local first=7-#rows
  local cursor,from=s.cursor,s.from
  s.places_,s.cursor=Cursor.rows(first,6),"r"..(first+(at or 1)-1)
  local result,where
  while not result do
    local kind,a,b=input(g,s)
    if kind=="tap" then
      local id=Cursor.at(s.places_,a,b)
      if id then
        s.cursor=id
        result=tonumber(id:sub(2))-first+1
      elseif others then
        s.places_=nil
        id=Cursor.at(s.places(),a,b)
        s.places_=Cursor.rows(first,6)
        if id and s.where(id) then
          where=id
          break
        end
      end
    elseif a=="b" then
      sound(g,BACK)
      break
    elseif a=="a" then result=tonumber(s.cursor:sub(2))-first+1
    elseif a=="up" or a=="down" then travel(g,s,a) end
  end
  s.message,s.menu,s.places_,s.cursor,s.from=nil,nil,nil,cursor,from
  if result then sound(g,rows[result]==80 and BACK or CHOOSE) end
  return result and rows[result],result,where
end

local function show(g,s,box)
  s.current=box
  g.player.activeBox=box
end

local function turn(g,s,by)
  show(g,s,(s.current-1+by)%s.boxes+1)
  s.turned,s.turnedAt=by<0 and "left" or "right",g.time
  sound(g,MOVE)
end

local function land(g,group,slot)
  local stored=group~=0 and Storage.group(g.player,group)[slot]
  if stored then Progression.land(g.battle.data,stored) end
end

local function transfer(g,s,from,i,to,j)
  local ok,reason,kind=Storage.move(g.player,from,i,to,j)
  if not ok then
    refuse(g,s,kind=="healthy" and (s.mode=="deposit" and 6 or 46) or kind=="mail" and 27 or kind=="locked" and 53 or reason)
    return false
  end
  land(g,from,i)
  land(g,to,j)
  return true
end

local function summary(g,s,mon,group)
  local mons,list,at,slots=s.mons(group),{},nil,{}
  for i=1,Storage.slots do
    if mons[i] then
      list[#list+1],slots[#slots+1]=mons[i],i
      if mons[i]==mon then at=#list end
    end
  end
  sound(g,CHOOSE)
  local index=select(2,require("src.core.game5.menu.Summary").open(g,mon,{list=list,index=at}))
  return slots[index or at]
end

local function marks(g,s,mon)
  local cursor,from=s.cursor,s.from
  s.marks,s.places_,s.cursor,s.from,s.faint=mon.markings or 0,Cursor.marks(),"m1",nil,true
  s.message=View.text(g,32)
  local done
  while not done do
    local kind,a,b=input(g,s)
    local id=kind=="tap" and Cursor.at(s.places_,a,b) or a=="a" and s.cursor
    if a=="b" then id="no" end
    if id then
      s.cursor=id
      if id=="ok" or id=="no" then done=id
      else
        local bit=2^(tonumber(id:sub(2))-1)
        s.marks=s.marks+(math.floor(s.marks/bit)%2==0 and bit or -bit)
        sound(g,CHOOSE)
      end
    elseif directions[a] then travel(g,s,a) end
  end
  if done=="ok" then mon.markings=s.marks>0 and s.marks or nil end
  sound(g,done=="ok" and CHOOSE or BACK)
  s.marks,s.places_,s.message,s.faint,s.cursor,s.from=nil,nil,nil,nil,cursor,from
end

local function release(g,s,mon,group,slot)
  local p=g.player
  if group==0 then
    local why,kind=Storage.kept(p,slot)
    if why then return refuse(g,s,kind=="healthy" and 6 or why) end
    if Mail.is(mon.item) then return refuse(g,s,27) end
  end
  if mon.egg then return refuse(g,s,28) end
  s.faint=true
  if ask(g,s,2,true) then
    local name=g.battle:label(mon)
    Storage.release(p,group,slot)
    s.lifted=nil
    tell(g,s,3,name)
    tell(g,s,4,name)
    s.faint=nil
    return true
  end
  s.faint=nil
end

local function locked(g,s,group,id)
  if group~="battle" or not Storage.locked(g.player) then return end
  refuse(g,s,id)
  return true
end

local function putAway(g,s,mon,question,done)
  local item=mon.item
  local name=g.text:get(54,item)
  if Mail.is(item) then return refuse(g,s,22) end
  s.faint=true
  local yes=ask(g,s,question)
  s.faint=nil
  if not yes then return end
  if not Inventory.add(g.player,item) then return refuse(g,s,13) end
  mon.item,mon.mail=nil,nil
  tell(g,s,done,name)
  return true
end

local function give(g,s,mon)
  if mon.egg then return refuse(g,s,31) end
  Scenes.cover(g,"services",6)
  g.service=nil
  Scenes.reveal(g,6)
  local item=require("src.core.game5.script.Collectors").pick(g)
  Scenes.reveal(g,6)
  if not item then return end
  if Mail.is(item) then return refuse(g,s,48) end
  local name=g.text:get(54,item)
  if not Inventory.hold(g.cart,g.player,mon,item) then return refuse(g,s,44,name) end
  tell(g,s,15,name)
  return true
end

local function grab(g,s,id)
  s.lifted=nil
  local mon,group,slot=s.at(id),s.where(id)
  local item=s.mode=="items"
  if locked(g,s,group,item and 54 or 53) then return end
  if item and Mail.is(mon.item) then return refuse(g,s,43) end
  local open=s.trayOpen
  s.held={kind=item and "item" or "mon",mon=mon,item=mon.item,group=group,slot=slot,open=open}
  if not s.quick then
    s.side=(s.mode~="move" or open) and "tray" or "list"
    s.scroll,s.trayOpen=s.current,nil
  end
  s.cursor,s.from=id,nil
  sound(g,CHOOSE)
  return true
end

local function letGo(s)
  local held=s.held
  s.held=nil
  if not s.quick then s.side=nil end
  return held
end

local function putBack(g,s)
  local held=letGo(s)
  if type(held.group)=="number" and held.group>0 then
    show(g,s,held.group)
    s.cursor=held.slot
  else
    s.cursor="t"..held.slot
    if not s.quick then s.trayOpen=true end
  end
  s.from=nil
  sound(g,BACK)
end

local function listed(s,id) return (s.scroll+tonumber(id:sub(2))-2)%s.boxes+1 end

-- 0x021dd530
local function drop(g,s,id)
  local held=s.held
  local to,j=s.where(id)
  if type(id)=="string" and id:match("^l%d$") then
    to=listed(s,id)
    j=to~=held.group and Storage.firstFree(g.player,to)
    if not j then return sound(g,BUZZ) end
  end
  if not to then return end
  if to==held.group and j==held.slot then
    letGo(s)
    if not s.quick and to==s.trayGroup() then s.trayOpen=true end
    return sound(g,CHOOSE)
  end
  if held.kind=="item" then
    local other=s.mons(to)[j]
    if not other or other.egg or Mail.is(other.item) then
      return refuse(g,s,other and (other.egg and 31 or 47) or 44,g.text:get(54,held.item))
    end
    if locked(g,s,to,54) then return end
    held.mon.item,other.item=other.item,held.mon.item
    letGo(s)
    s.cursor=id
    return sound(g,CHOOSE)
  end
  if not transfer(g,s,held.group,held.slot,to,j) then return end
  letGo(s)
  sound(g,CHOOSE)
  if s.quick then return end
  if to==s.trayGroup() and to==held.group then
    s.trayOpen,s.cursor=true,"t"..math.min(j,#s.mons(to))
  elseif type(id)=="number" then s.cursor=id
  else s.cursor=type(held.group)=="number" and held.group>0 and held.slot or 1 end
  s.from=nil
end

-- The party Pokémon waits over the box's first free slot.
local function place(g,s,slot)
  local p=g.player
  local cursor=s.cursor
  s.lifted=nil
  s.held={kind="mon",mon=p.party[slot],group=0,slot=slot}
  s.trayOpen,s.faint,s.placing=nil,true,true
  local function aim(title)
    local free=Storage.firstFree(p,s.current)
    s.places_=free and Cursor.place(free) or {order={"title"},title={x=84,y=16,box={27,18,140,38}}}
    s.cursor=free and not title and free or "title"
    s.message,s.narrow=nil,nil
  end
  aim()
  local done
  while done==nil do
    s.message=s.cursor=="title" and View.text(g,17) or nil
    s.narrow=s.cursor=="title"
    local kind,a,b=input(g,s)
    local go=a=="a"
    if kind=="tap" then
      local by=arrow(a,b)
      if by then
        turn(g,s,by)
        aim(true)
      elseif inside(a,b,232,168,255,191) then done=false
      elseif s.cursor~="title" and inside(a,b,200,168,223,191) then done="close"
      else go=inside(a,b,12,40,155,159) or Cursor.at(s.places_,a,b)=="title" end
    elseif a=="b" then done=false
    elseif s.cursor=="title" and (a=="left" or a=="right") then
      turn(g,s,a=="left" and -1 or 1)
      aim(true)
    elseif directions[a] then travel(g,s,a) end
    if go then
      local free=Storage.firstFree(p,s.current)
      s.narrow=nil
      if not free then refuse(g,s,12)
      elseif transfer(g,s,0,slot,s.current,free) then
        sound(g,CHOOSE)
        done=true
      else done=false end
    end
  end
  if not done then sound(g,BACK) end
  s.held,s.placing,s.faint,s.places_,s.message,s.narrow=nil,nil,nil,nil,nil,nil
  s.trayOpen,s.cursor,s.from=true,cursor,nil
  return done
end

local rows={
  deposit={79,74,76,77,80},withdraw={78,74,76,77,80},
  move={81,74,75,76,77,80},battle={82,74,75,80},
}

local function manage(g,s,id)
  local p=g.player
  local at=1
  while true do
    local mon=s.at(id)
    local group,slot=s.where(id)
    s.cursor=id
    if not mon then return end
    sound(g,CHOOSE)
    s.lifted=(s.mode~="items" or holds(mon)) and id or nil
    local options,text=rows[s.mode],View.text(g,0,g.battle:label(mon))
    if s.mode=="items" then
      if mon.egg then
        s.lifted=nil
        return refuse(g,s,31)
      end
      options=holds(mon) and {94,92,80} or {93,80}
      text=holds(mon) and View.text(g,23,g.text:get(54,mon.item)) or View.text(g,26)
    end
    local choice,index,other=choose(g,s,options,text,at,true)
    at=index or 1
    if other then
      id,at=other,1
    elseif not choice or choice==80 then return
    elseif choice==79 then
      local why,kind=Storage.kept(p,slot)
      if Mail.is(mon.item) then refuse(g,s,27)
      elseif why then refuse(g,s,kind=="healthy" and 6 or why)
      else
        local done=place(g,s,slot)
        if done=="close" then return "close" end
        if done then
          if not p.party[slot] then s.cursor="t"..#p.party end
          return
        end
      end
    elseif choice==78 then
      if #p.party==6 then refuse(g,s,5)
      elseif transfer(g,s,group,slot,0,#p.party+1) then return end
    elseif choice==81 or choice==82 or choice==94 then
      if grab(g,s,id) then return end
      return
    elseif choice==74 then
      local now=summary(g,s,mon,group)
      id=type(id)=="number" and now or "t"..now
    elseif choice==76 then marks(g,s,mon)
    elseif choice==77 then
      if release(g,s,mon,group,slot) then
        if group==0 and not p.party[slot] then s.cursor="t"..#p.party end
        return
      end
    elseif choice==75 or choice==92 or choice==93 then
      if not locked(g,s,group,54) then
        if not holds(mon) then give(g,s,mon)
        elseif choice==92 then putAway(g,s,mon,24,25)
        elseif mon.egg then refuse(g,s,31)
        else putAway(g,s,mon,21,14) end
      end
      if s.mode=="items" then return end
    end
  end
end

local function pokemon(g,s,id)
  local result=manage(g,s,id)
  s.lifted=nil
  return result
end

local function jump(g,s)
  local side=s.side
  s.jumping,s.side,s.scroll,s.places_,s.cursor,s.from=true,"list",s.current,Cursor.list(),"l1",nil
  s.message,s.narrow=View.text(g,8),true
  local box
  repeat
    local kind,a,b=input(g,s)
    if kind=="tap" then
      local id=Cursor.at(s.places_,a,b)
      if id then box=listed(s,id)
      elseif inside(a,b,200,0,223,11) or inside(a,b,200,158,223,167) then
        s.scroll=(s.scroll+(b<12 and -2 or 0))%s.boxes+1
        sound(g,MOVE)
      elseif inside(a,b,232,168,255,191) then box=false end
    elseif a=="a" then box=listed(s,s.cursor)
    elseif a=="b" then box=false
    elseif directions[a] then travel(g,s,a) end
  until box~=nil
  s.jumping,s.side,s.places_,s.message,s.narrow=nil,side,nil,nil,nil
  s.cursor="title"
  if box then show(g,s,box) end
  sound(g,box and MOVE or BACK)
  return box
end

local function wallpaper(g,s)
  local p=g.player
  local themes=p.boxThemes or 0
  while true do
    local options={35,36,37,38,66}
    if themes>0 then options={35,36,37,38,57,66} end
    local choice,at=choose(g,s,options,View.text(g,9))
    if not choice or choice==66 then return end
    local theme,row=at,1
    while true do
      local list={}
      local base=theme<5 and 41+4*(theme-1) or 58+4*(theme-5)
      for i=0,3 do list[i+1]=base+i end
      if theme>4 and themes==3 then list[5]=theme==5 and 68 or 67 end
      list[#list+1]=66
      local paper,index=choose(g,s,list,View.text(g,10),row)
      if not paper or paper==66 then break end
      if paper==67 or paper==68 then theme,row=paper==68 and 6 or 5,1
      else
        row=index
        local id=(theme-1)*4+index-1
        p.boxWallpapers=p.boxWallpapers or {}
        p.boxWallpapers[tostring(s.current)]=id~=(s.current-1)%16 and id or nil
        if not next(p.boxWallpapers) then p.boxWallpapers=nil end
      end
    end
  end
end

local function named(g,s)
  local p=g.player
  local name=require("src.core.game5.Story").boxName(g,View.name(g,s.current))
  if not name then return end
  p.boxNames=p.boxNames or {}
  p.boxNames[tostring(s.current)]=name~=g.text:get(9,5+s.current) and name or nil
  if not next(p.boxNames) then p.boxNames=nil end
end

local function box(g,s)
  local at=1
  sound(g,CHOOSE)
  s.faint=true
  while true do
    local choice,index=choose(g,s,{31,32,33,34},View.text(g,7),at)
    at=index or 1
    if not choice or choice==34 then break end
    if choice==31 then if jump(g,s) then break end
    elseif choice==32 then wallpaper(g,s)
    else named(g,s) end
  end
  s.faint=nil
end

local function footer(g,s)
  if not s.places().footer then return end
  if s.held or s.quick then
    s.side=s.side=="tray" and "list" or "tray"
    s.scroll=s.current
  else
    s.trayOpen=not s.trayOpen or nil
  end
  s.cursor=s.touch and (s.trayOpen or s.side=="tray") and "t1" or "footer"
  s.from=nil
  sound(g,CHOOSE)
end

local function quick(g,s)
  if not s.canQuick or s.held then return end
  s.quick=not s.quick or nil
  s.trayOpen=nil
  s.side=s.quick and (s.mode=="move" and "list" or "tray") or nil
  s.scroll=s.current
  if not s.places()[s.cursor] then s.cursor,s.from=1,nil end
  sound(g,CHOOSE)
end

local function act(g,s,id)
  if id=="title" then
    if not s.held then return box(g,s) end
  elseif id=="footer" then return footer(g,s)
  elseif s.held then return drop(g,s,id)
  elseif type(id)=="string" and id:match("^l%d$") then
    show(g,s,listed(s,id))
    return sound(g,MOVE)
  elseif s.at(id) then
    if not s.quick then return pokemon(g,s,id) end
    if s.mode~="items" or holds(s.at(id)) then return grab(g,s,id) end
  end
end

local function leave(g,s)
  if s.held then return putBack(g,s) end
  if s.quick then return quick(g,s) end
  if s.trayOpen and s.mode~="deposit" then
    s.trayOpen,s.cursor,s.from=nil,"footer",nil
    return sound(g,BACK)
  end
  sound(g,BACK)
  s.faint=true
  local stay=ask(g,s,11)
  s.faint=nil
  if not stay then return "leave" end
end

local function tap(g,s,x,y)
  local look=s.footer()
  local by=s.arrows() and arrow(x,y)
  if by then return turn(g,s,by) end
  if s.canQuick and inside(x,y,120,0,136,8) then return quick(g,s) end
  if inside(x,y,232,168,255,191) then return leave(g,s) end
  if look.close and inside(x,y,200,168,223,191) then return "close" end
  if look.summary==true and inside(x,y,112,168,135,191) then
    local held=s.held
    local mon=held and held.mon or s.at(s.cursor)
    local group,slot=held and held.group,held and held.slot
    if not held then group,slot=s.where(s.cursor) end
    local now=summary(g,s,mon,group)
    if not held and now~=slot then s.cursor=type(s.cursor)=="number" and now or "t"..now end
    return
  end
  if s.side=="list" and (inside(x,y,200,0,223,11) or inside(x,y,200,158,223,167)) then
    s.scroll=(s.scroll+(y<12 and -2 or 0))%s.boxes+1
    return sound(g,MOVE)
  end
  local id=Cursor.at(s.places(),x,y)
  if not id then return end
  if not s.held or s.where(id) then s.cursor,s.from=id,nil end
  local held=s.held
  local result=act(g,s,id)
  if s.quick and s.held and not held then s.dragging={x,y} end
  return result
end

-- Runs one of the five modes. Returns "close" when the whole PC should close.
function Boxes.open(g,mode)
  local s=new(g,mode)
  local result
  while result~="close" and result~="leave" do
    local kind,a,b=input(g,s)
    if kind=="tap" then result=tap(g,s,a,b)
    elseif kind=="lift" then
      local id=Cursor.at(s.places(),a,b)
      if s.held then
        if id and (s.where(id) or type(id)=="string" and id:match("^l%d$")) then
          drop(g,s,id)
          if s.held then putBack(g,s)
          elseif s.where(id) then s.cursor=id end
        else putBack(g,s) end
      end
    elseif a=="a" then result=act(g,s,s.cursor)
    elseif a=="b" then result=leave(g,s)
    elseif a=="start" then
      if not s.held and not s.quick then result="close" end
    elseif a=="select" then quick(g,s)
    elseif s.cursor=="title" and (a=="left" or a=="right") then turn(g,s,a=="left" and -1 or 1)
    elseif directions[a] then travel(g,s,a) end
    if s.trayOpen and not s.quick and s.mode~="deposit" and not s.places()[s.cursor] then s.cursor="t1" end
  end
  if result=="close" then sound(g,CLOSE) end
  g.service=nil
  return result,s
end

return Boxes
