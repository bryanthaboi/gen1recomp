-- One fresh, isolated LÖVE launch. The normal launcher restart reloads
-- this driver first with the launcher, then with a fresh Game5 instance.
-- Archives exclude tests. Load only these two helpers from the driver
-- directory, leaving all game module lookups inside the package.
local here=assert(os.getenv("POKEPORT_DRIVER")):match("^(.*[/])") or ""
local version=os.getenv("POKEPORT_VERSION") or "black"
assert(version=="black" or version=="white")
local name=version=="white" and "White" or "Black"
local root="saves/"..version.."/"
local function checkProfile()
  assert(not love.filesystem.getInfo(root.."full"),"unexpected cartridge profile")
  assert(not love.filesystem.getInfo(root.."partner"),"unexpected partner profile")
end

local function image(label,data)
  if label~="title" and label~="bedroom" and label~="bianca-commands"
      and label~="wild" and label~="options-lower" and label~="resumed" then return end
  local lo,hi=3,0
  for x=4,data:getWidth()-1,8 do
    for y=4,data:getHeight()-1,8 do
      local r,g,b=data:getPixel(x,y)
      lo,hi=math.min(lo,r+g+b),math.max(hi,r+g+b)
    end
  end
  assert(hi-lo>0.15,"blank "..label.." canvas")
  print(name.." draw",label,lo,hi)
end

return function(g)
  io.stdout:setvbuf("no")
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^"..version.."%-test%-"))
  checkProfile()
  local fs=love.filesystem
  local pending=version.."-smoke-return.txt"
  local resumed=version.."-smoke-continue.txt"
  if g.launcher then
    assert(g.tab==version and g.ready[version],"wrong launcher destination")
    local expected=assert(fs.read(pending),"unexpected launcher before save")
    assert(fs.write(resumed,expected) and fs.remove(pending))
    print("PASS "..name.." launcher return, cache ready")
    g:gamepadpressed(nil,"start")
    assert(g._handedOff,"launcher Start did not launch "..name)
    return
  end
  assert(not fs.getInfo(pending),"bypassed launcher after exit")
  assert(getmetatable(g)==require("src.core.Game5") and g.mode=="opening" and g.cart and g.field and g.battle)
  assert(require("src.import.RomImporter").isReady(version)
    and g.version==version and g.cart.version==version and g.player.version==version)
  local route=assert(loadfile(here.."black_route.lua"))()
  local function identity()
    local p=g.player
    assert(p.version==version)
    return table.concat({p.trainerId,p.name,p.map,p.x,p.y,p.starter,p.party[2].id,p.balls,p.speed},",")
  end
  if fs.getInfo(resumed) then
    route(g,{resume=true,image=image})
    assert(identity()==fs.read(resumed),"Continue did not restore the earned checkpoint")
    assert(fs.remove(resumed))
    checkProfile()
    assert(fs.write(version.."-test-complete.txt","smoke"))
    print("PASS "..name.." smoke",identity())
    return
  end
  assert(not fs.getInfo(root.."slot1.lua") and not fs.getInfo("save_"..version..".lua"),"fresh profile required")
  local function observe(label)
    if label=="title" then assert(loadfile(here.."black_music.lua"))()(g,label) end
    if label=="newgame" then
      assert(g.audio.lastCry and g.audio.lastCry:getDuration()>0,"missing title cry")
    end
    if label=="gift" or label=="starter" or label=="route" or label=="save-prompt" then
      print(name.." input",label,g.player.map,g.player.x,g.player.y,g.player.stage)
    end
  end
  route(g,{image=image,observe=observe})
  checkProfile()
  assert(g.player.speed==3 and fs.getInfo(root.."slot1.lua"),"missing save or options")
  assert(fs.write(pending,identity()))
  print("PASS "..name.." route and settings saved",identity())
  local x,y,s=require("src.core.game4.Preferences").viewport(true)
  local function tap(u,v)
    g:mousepressed(x+2*s*u,y+2*s*(192+v),1,false)
    for _=1,16 do g:update(1/60) end
  end
  g:press("start")
  tap(180,140)
  assert(g.mode=="options")
  local root=g.menu.recomp:top()
  root.index=#root.view
  g:press("a")
  for _=1,60 do if g.mode~="confirm" then g:update(1/60) end end
  assert(g.mode=="confirm" and g.cursor==2)
  g:printAll()
  g:press("up")
  g:press("a")
  assert(g.leaving,"options exit did not request launcher")
  coroutine.yield()
  error("launcher handoff did not run")
end
