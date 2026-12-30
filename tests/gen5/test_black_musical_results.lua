-- Memory-only slots. BLACK_ROM adds the completed stage boundary.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black Musical saves")
local Results=require("src.core.game5.activities.MusicalResults")
local Persistence=require("src.core.game5.Persistence")
local Profile=require("src.core.game5.Profile")
local p=Profile.new()
p.name="Test"
local state={points=63,best={[67]=7},shows={[1]=2,[3]=0}}
p.services={visited={},claimed={},care={},objects={},activities=state}
local g={player=p,field={tile=function() return "floor" end}}
local fs,path=love.filesystem,"saves/black/slot1.lua"
local function reload()
  assert(Persistence.write(g,"slot1"))
  g.player=assert(Persistence.read(g,"slot1"))
  return g.player.services.activities
end
state=reload()
local old=assert(fs.read(path))
T.eq(Results.total(state),0,"old best Appeals do not award points")
T.eq(state.musicalPoints,nil,"reading legacy data leaves the field absent")
T.check(not Results.commit(state,{total=0,finish=function() return {total=99} end}),
  "reject an arbitrary result producer")
for _,bad in ipairs({false,"1",-1,1.5,65536,math.huge,0/0}) do
  state.musicalPoints=bad
  local ok,reason=Persistence.write(g,"slot1")
  T.check(not Results.total(state) and not ok and reason=="invalid","reject bad total "..tostring(bad))
end
T.check(fs.read(path)==old and not fs.getInfo(path..".bak") and not fs.getInfo(path..".tmp"),
  "invalid totals cannot rotate the slot")
state.musicalPoints=-1
local invalid,reason=Profile.restore(g.player,g.field)
T.check(not invalid and reason=="damaged","Continue rejects malformed activity records")
state.musicalPoints=0
state=reload()
T.eq(state.musicalPoints,0,"explicit zero round trip")
T.eq(fs.read(path..".bak"),old,"legacy save is still the backup")

local source=os.getenv("BLACK_ROM")
if not source then return T.finish() end
local file=assert(io.open(source,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Outfit=require("src.core.game5.activities.Outfit")
local Judging=require("src.core.game5.activities.MusicalJudging")
local outfit=assert(Outfit.new(cart,{id=495}))
for _,prop in ipairs(outfit.props) do Outfit.equip(outfit,prop.id) end
local show=cart:archive("a/1/1/1")
local props=cart:member("a/0/4/5",101)
local function start()
  return assert(Judging.new(show.member(0),show.member(2),props,outfit,Results.total(state),
    function() return 0 end))
end
local function complete(stage)
  for _=1,10000 do
    if stage:complete() then return end
    assert(stage:step())
  end
  error("Musical did not finish")
end

state.musicalPoints=nil
local cancelled=start()
cancelled:cancel()
T.check(not Results.commit(state,cancelled) and state.musicalPoints==nil,"cancel keeps legacy state")
local stage=start()
T.check(not Results.commit(state,stage) and state.musicalPoints==nil,"no early commit")
complete(stage)
state.musicalPoints=1
T.check(not Results.commit(state,stage) and state.musicalPoints==1,"reject stale starting total")
state.musicalPoints=nil
local result=assert(Results.commit(state,stage))
local earned=result.scores[result.player]
T.check(earned>0 and state.musicalPoints==earned,"add the completed local score once")
T.check(not Results.commit(state,stage) and state.musicalPoints==earned,"no duplicate points")
state=reload()
T.same(state,{points=63,best={[67]=7},shows={[1]=2,[3]=0},musicalPoints=earned},
  "only the cumulative score changes on Continue")
state.musicalPoints=65534
stage=start()
complete(stage)
T.eq(assert(Results.commit(state,stage)).total,65535,"unsigned saturation")
state=reload()
T.eq(state.musicalPoints,65535,"maximum total round trip")
T.check(not Results.commit(state,stage),"consumed result cannot be reused after reload")
stage=start()
complete(stage)
T.check(Results.commit(state,stage) and not Results.commit(state,stage) and state.musicalPoints==65535,
  "even with an unchanged total, the stage is single-use")
T.finish()
