-- What the legs for the side features share: P.side, which hears every message
-- of the field scripts and answers questions and lists by the message before
-- them. HEARTGOLD_TRACE=1 lists the messages.
local Inventory=require("src.core.game4.Inventory")
local trace=os.getenv("HEARTGOLD_TRACE")=="1"

return function(game,P)
  if P.side then return P.side end
  local S={said={},no={},pick={}}
  P.side=S
  function game.onMessage(_,bank,id,text)
    S.last=bank.."/"..id
    S.said[#S.said+1]=S.last
    if trace then print("",S.last,"map "..P.player.map,"event "..tostring(game.events and game.events.id),(tostring(text):gsub("[\r\n\f]","/"))) end
  end
  local p=P.player
  function S.flag(id) return p.flags[tostring(id)]==true end
  function S.var(id) return p.vars[tostring(id)] or 0 end
  function S.count(id) return Inventory.count(p,id) end
  -- These messages came since the last S.hush(), in this order.
  function S.heard(...)
    local at=1
    for _,key in ipairs({...}) do
      while S.said[at] and S.said[at]~=key do at=at+1 end
      if not S.said[at] then return false end
    end
    return true
  end
  function S.hush() S.said={} end
  function S.told(...)
    assert(S.heard(...),"Expected "..table.concat({...}," ").." but heard "..table.concat(S.said," "))
    S.hush()
  end
  -- S.no[message]=true answers No to it. S.pick[message]=row, or a function
  -- that gives the row or nil to leave, chooses from the list after it.
  -- S.fight(battle) gives the key for each choice of a battle that isn't one
  -- between Pokémon. S.screen() answers a screen and says whether it did.
  P.handle=function()
    if S.screen and S.screen() then return true end
    -- S.member is who is meant when a script asks for one of the party.
    if S.member and game.menu and game.menu.onTarget then
      P.card(game.menu,S.member)
      P.tap("z")
      return true
    end
    local b=game.battle
    if S.fight and b and b.phase=="choose" and not b.options and not b.panel then
      S.fight(b)
      return true
    end
    if game.list then
      if trace and S.shown~=game.list then
        S.shown=game.list
        for i,item in ipairs(game.list.items or {}) do print("","row "..i,tostring(type(item)=="table" and item.text or item)) end
      end
      -- S.rows is what to choose from the lists that come, in turn. After the
      -- last one everything is left.
      local row=S.pick[S.last]
      if S.rows then row=table.remove(S.rows,1) or false end
      if type(row)=="function" then row=row(game.list) end
      if row==nil then return false end
      if not row then P.tap("x") return true end
      while game.list and game.list.cursor~=row do P.tap(P.toRow(game.list,row)) end
      P.tap("z")
      return true
    elseif game.dialog and game.prompt and not game.pages[1] and not game:isPrinting() and S.no[S.last] then
      P.tap("x")
      return true
    end
  end
  -- Walks on wild ground beside the player until something appears. slot is
  -- what a roll of `of` gives, which picks the wild Pokémon.
  local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
  local function ground(map,x,z,surf)
    local kind=(game.world:tile(map,x,z) or 0)%256
    if surf then return kind==16 or kind==21 end
    return kind==2 or kind==3 or kind==8
  end
  function S.meet(slot,of)
    local met=#P.log
    game.world.random=function(a,b)
      if b then return math.random(a,b) end
      return a==of and slot or 1
    end
    for _=1,60 do
      if #P.log>met then break end
      local way
      for dir,d in pairs(delta) do
        local n=game.world:step(p.map,p.x,p.z,dir,p.starter,p.liftUp,p)
        if n and not n.warp and n.map==p.map and n.x==p.x+d[1] and n.z==p.z+d[2] and ground(n.map,n.x,n.z,p.travel=="surf") then way=dir end
      end
      P.press(assert(way,("No wild ground beside %d/%d/%d"):format(p.map,p.x,p.z)))
    end
    game.world.random=P.quiet
    assert(#P.log>met,"Nothing wild came")
  end
  -- Every place on this map that can be walked to from here.
  local function around()
    local map,list=p.map,{{p.x,p.z,p.y}}
    local seen={[p.x..","..p.z]=true}
    for i=1,4000 do
      local at=list[i]
      if not at then break end
      for dir in pairs(delta) do
        local n=game.world:step(map,at[1],at[2],dir,p.starter,p.liftUp,setmetatable({x=at[1],z=at[2],y=at[3]},{__index=p}))
        if n and not n.warp and n.map==map and not seen[n.x..","..n.z] then
          seen[n.x..","..n.z]=true
          list[#list+1]={n.x,n.z,n.y}
        end
      end
    end
    return seen
  end
  -- Speaks to somebody on this map, over a counter if need be. P.meet would
  -- look for a way to the other side of it all over the world.
  function S.greet(id)
    local map=p.map
    for _=1,30 do
      local seen=around()
      for far=1,2 do for _,dir in ipairs({"up","left","right","down"}) do
        local o,d=game.world:object(map,id),delta[dir]
        assert(o,"Nobody "..id.." on map "..map)
        local x,z=o.x-d[1]*far,o.z-d[2]*far
        if seen[x..","..z] then
          P.walk(map,x,z)
          o=game.world:object(map,id)
          if P.at(map,x,z) and o.x==x+d[1]*far and o.z==z+d[2]*far then
            if p.dir~=dir then P.tap(dir);P.settle() end
            if P.at(map,x,z) then
              P.tap("z")
              for _=1,4 do if not game.events.thread then P.tick() end end
              if game.events.thread or game.dialog then return P.settle() end
            end
          end
        end
      end end
      for _=1,20 do P.tick() end
    end
    error(("Never spoke to person %d of map %d"):format(id,map))
  end
  -- Waits for something on a screen, with a key every now and then. Returns
  -- what found gives.
  function S.await(what,found,key)
    for n=1,900 do
      local got=found()
      if got then return got end
      if key and n%12==0 then P.tap(key) else P.tick() end
    end
    error("Never came: "..what)
  end
  -- Changes one of the party for somebody in a Box, at the PC of a Center:
  -- MOVE takes the member up and puts it down on the other's place. With no
  -- the PC refuses: that part of its answer.
  function S.swap(member,species,center,no)
    if not P.room then require("tests.drivers.heartgold_route.rooms")(game,P) end
    local screen,done=S.screen
    S.rows={1,3}
    S.screen=function()
      local pc=game.pc
      if not pc then return false end
      local slot
      for at,mon in pairs(pc.store.slots) do if mon.species==species then slot=at-1 end end
      assert(slot,"Species "..species.." is not in the Boxes")
      local said=P.trade(pc,member,slot)
      if no then assert(said:find(no,1,true) and p.party[member].species~=species,"The PC refuses, and says "..said)
      else assert(p.party[member].species==species,"Changed places") end
      done=true
      for _=1,6 do if game.pc~=pc then break end;P.box("x") end
      return true
    end
    P.walk(center,11,13,"up")
    S.screen,S.rows=screen,nil
    assert(done,"The PC did not open")
  end
  -- The nearest wild ground with more of it beside it, within some tiles.
  function S.graze(map,x1,z1,x2,z2)
    local spots={}
    for z=z1,z2 do for x=x1,x2 do
      if ground(map,x,z) and (ground(map,x+1,z) or ground(map,x-1,z) or ground(map,x,z+1)) then
        spots[#spots+1]={x=x,z=z,far=math.abs(x-p.x)+math.abs(z-p.z)}
      end
    end end
    table.sort(spots,function(a,b) if a.far~=b.far then return a.far<b.far end return a.z*999+a.x<b.z*999+b.x end)
    for i=1,#spots,math.max(1,math.floor(#spots/12)) do
      if P.path(map,spots[i].x,spots[i].z) then return P.walk(map,spots[i].x,spots[i].z) end
    end
    error("No way to any grass on map "..map)
  end
  return S
end
