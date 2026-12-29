-- Prepared winter-only floor. The clock and slots belong to this process.
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black winter Continue")
local source=os.getenv("BLACK_ROM")
if not source then print("Black winter Continue skipped (set BLACK_ROM)") return end
require("src.core.GameVersion").set("black")
local Game=require("src.core.Game5")
local Save=require("src.core.SaveData")
local Profile=require("src.core.game5.Profile")
local Persistence=require("src.core.game5.Persistence")
local Services=require("src.core.game5.Services")
local file=assert(io.open(source,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local fs=love.filesystem
assert(Save.persistenceFs()==fs)
Save.setActiveSlot("black","slot1")
local path="saves/black/slot1.lua"
local december=os.time{year=2026,month=12,day=31,hour=23,min=59,sec=59}
local function step(g,dir)
  g:walk(dir)
  for _=1,320 do
    assert(not g.scriptError,g.scriptError)
    if g:quickSaveAllowed() then return end
    g:step(1/60)
  end
  error(g.player.map.." "..dir.." still in "..g.mode)
end
local function check()
  local g=Game.new()
  g:init(cart,{blackMusicVol=0,blackSfxVol=0})
  local p=g.player
  p.name,p.stage,p.starter="Test",5,495
  p.party[1]=g.battle:mon(497,45)
  p.map,p.x,p.y,p.dir="zone:199",42,13,"right"
  Services.visit(g,december)
  local month,day=p.services.month,p.services.day
  -- The saved clock reaches January at load, independently of wall time.
  p.clock.offset=december+1-os.time()
  T.check(p.season==4 and Persistence.write(g),"winter-only position saves")
  local original=assert(fs.read(path))
  local spring=setmetatable({season=1},{__index=p})
  T.check(not Profile.valid(spring,g.field,g.battle),"same coordinates remain blocked in spring")

  g=Game.new()
  g:init(cart,{blackMusicVol=0,blackSfxVol=0})
  g:press("a")
  g:press("a")
  for _=1,150 do g:step(1/60) end
  T.check(g.mode=="titlesave" and g.continue and g.continue.season==4 and not g.recovered,
    "title reads the original winter save")
  g:press("a")
  for _=1,320 do
    if g:quickSaveAllowed() then break end
    g:step(1/60)
  end
  p=g.player
  T.check(g:quickSaveAllowed() and p.x==42 and p.y==13 and p.map=="zone:199","Continue in place")
  T.check(p.clock.last>december and p.services.day>day and p.services.month==month,
    "calendar advances independently of the pending map season")
  T.check(p.season==4 and g.season==4 and g.field:tile(p,42,13)=="floor",
    "Continue retains the winter floor")
  T.eq(fs.read(path),original,"Continue does not rewrite the slot")
  step(g,"right")
  T.check(p.x==43 and p.y==13 and p.season==4 and g.field:tile(p,43,13)=="floor",
    "walk to adjacent snow without losing footing")
  g:quickSave()
  T.check(g.hint=="Game saved" and fs.read(path..".bak")==original,"retain original winter backup")
  g:quickLoad()
  local q=g.player
  T.check(g.hint=="Game loaded" and q~=p and q.x==43 and q.y==13 and q.season==4,
    "reload after moving")
  step(g,"down")
  T.check(q.map=="zone:201" and q.x==56 and q.y==28 and not q.flags[840] and g.season==4,
    "connecting cave uses winter setup")
  step(g,"down")
  T.check(q.map=="zone:199" and q.x==43 and q.y==15 and q.season==4 and q.services.month==month,
    "return through the opposite side of the snowbank")
  T.eq(fs.read(path..".bak"),original,"detour leaves the original backup intact")
end
check()

-- Independent approach to the city Center. No story flags are changed to
-- open a path, and both directions go through the ordinary door scripts.
local function checkExit()
  Save.setActiveSlot("black","slot2")
  local g=Game.new()
  g:init(cart,{blackMusicVol=0,blackSfxVol=0})
  local p=g.player
  p.name,p.stage,p.starter="Test",5,495
  p.party[1]=g.battle:mon(497,45)
  p.map,p.x,p.y,p.dir="zone:113",184,196,"up"
  Services.visit(g,december)
  local month=p.services.month
  p.clock.offset=december+1-os.time()
  assert(Persistence.write(g))
  g:scene("field")
  g:quickLoad()
  local q=g.player
  T.check(q~=p and q.season==4 and q.services.month==month,"city holds the pending change")
  step(g,"up")
  T.check(q.map=="zone:115" and q.season==1 and g.season==1 and q.services.month==month+1,
    "entering the Center applies the pending season")
  step(g,"down")
  T.check(q.map=="zone:113" and q.x==184 and q.y==196 and q.season==1 and g.season==1,
    "return to the city in spring")
  T.check(g.field:tile(q,q.x,q.y)=="floor" and Profile.valid(q,g.field,g.battle),
    "spring landing is walkable and saveable")
end
checkExit()
T.finish()
