-- Phases: summit red
-- Through the last cave to the Summit, and Red. A loss ends in the Center below,
-- and the player comes back stronger. After the win the game saves itself, the
-- credits run and Continue starts in the bedroom, as after the League.
local SaveData=require("src.core.SaveData")
local Maps=require("src.core.game4.Maps")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local MART,CENTER,CAVE,SUMMIT,BEDROOM=500,514,122,465,64
local RED,LEGEND=260,"72"

return function(game,P)
  local p,walk,tap,tick=P.player,P.walk,P.tap,P.tick
  local function flag(id) return p.flags[tostring(id)]==true end
  local function rest() walk(CENTER,8,13,"up") end
  -- The strongest take turns. Those below level 45 are only along for what
  -- they do in the field: it would take them days.
  local function train(level,many,behind)
    local first=p.party[1]
    for _,mon in ipairs(p.party) do if mon.level>first.level then first=mon end end
    local team={}
    for _,mon in ipairs(p.party) do if not mon.egg then team[#team+1]=mon end end
    table.sort(team,function(a,b)
      if a.level~=b.level then return a.level>b.level end
      return a.maxHp>b.maxHp
    end)
    for i=math.min(many,#team),1,-1 do
      local mon,level=team[i],i==1 and level or level-(behind or 10)
      if mon.level<level and (i==1 or mon.level>=45) then
        for member,other in ipairs(p.party) do if other==mon and member>1 then P.lead(member) end end
        -- The weaker ones go as far as they get.
        if i>3 then pcall(P.train,level,CAVE,40,59,60,rest)
        else P.train(level,CAVE,40,59,60,rest) end
      end
    end
    for member,mon in ipairs(p.party) do if mon==first and member>1 then P.lead(member) end end
  end
  local function climb()
    -- Nobody sells anything on the mountain. Viridian's Mart does.
    if Fighter.supply(p)<20 and Maps[MART] then P.stock(MART,4,6,"left",{drinks=20,cures={},revive=true}) end
    rest()
    walk(SUMMIT,30,13)
    P.tend()
  end
  local phases={}
  phases.summit={needs=function()
    assert(P.knower(431) and flag(0x9C6),"Somebody who climbs, at Mt. Silver")
    assert(not flag(607),"Red waits after a win over the League")
  end,run=function()
    train(88,3)
    climb()
    P.shot("red")
  end,after=function()
    assert(P.at(SUMMIT,30,13) and not flag(607),"In front of Red")
  end}
  -- The credits end this visit, and what they save is a slot of its own.
  phases.red={unsaved=true,needs=phases.summit.after,run=function()
    local Credits=require("src.core.game4.Credits")
    for try=1,8 do
      P.losing,P.lost=true,nil
      local fight=coroutine.create(function() walk(SUMMIT,30,12,"up") end)
      while not (game.pc and flag(607)) and coroutine.status(fight)~="dead" do
        local ok,why=coroutine.resume(fight)
        assert(ok,why)
        tick()
      end
      P.losing=nil
      assert(P.log[#P.log]==RED,"Red")
      if flag(607) then break end
      print("lost to Red, try",try,"level",p.level)
      assert(try<8 and p.map==CENTER,"Red is too strong")
      local top=0
      for _,mon in ipairs(p.party) do top=math.max(top,mon.level) end
      train(math.min(100,top+3),3+try,math.max(0,10-3*try))
      -- Every other time the second strongest goes first.
      if try%2==0 then
        local second
        for i=2,#p.party do if not second or p.party[i].level>p.party[second].level then second=i end end
        P.lead(second)
      end
      climb()
    end
    assert(flag(607) and p.vars[tostring(0x4131)]>=1,"Red is gone")
    for _,mon in ipairs(p.party) do
      assert((mon.ribbons~=nil and mon.ribbons[LEGEND]==true)==not mon.egg,"A ribbon for everyone but Eggs")
    end
    local slot=assert(SaveData.createSlot(game.version))
    assert(SaveData.setActiveSlot(game.version,slot)==slot)
    P.loaded=slot
    local seen
    for _=1,60000 do
      if game.title then break end
      local scene=game.pc and game.pc.scene
      if scene and getmetatable(scene)==Credits then
        if not seen and scene.timer>900 then seen=true;P.shot("credits") end
        if scene.state=="theEnd" and scene.wait>400 then tap("z") else tick() end
      elseif game.dialog then tap("z") else tick() end
    end
    assert(game.title and seen,"Back at the title after the credits")
    for _=1,600 do
      if not game.title then break end
      tap("z")
    end
    local q=assert(game.player,"Continue")
    assert(q.map==BEDROOM and q.x==6 and q.z==6,"In the bedroom")
    P.start(q)
    P.settle()
    P.shot("home")
    P.openMenu(6)
    assert(game.menu.saving)
    tap("z")
    if game.menu and game.menu.saving.overwrite then tap("z") end
    assert(not game.menu and assert(SaveData.load(game.version)).map==BEDROOM,"The game did not finish saving")
    -- The slot was written twice, by the credits and now. Checkpoints are kept
    -- without the backup of the first time.
    love.filesystem.remove("saves/"..game.version.."/"..slot..".lua.bak")
  end,after=function()
    local q=P.player
    assert(q.flags["607"] and q.flags["2404"] and not q.flags["2406"],"A win over Red")
  end}
  return phases
end
