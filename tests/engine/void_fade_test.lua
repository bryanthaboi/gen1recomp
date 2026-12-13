local Tiles = require("src.render.TileRenderer")
local a = {def={tileset="OVERWORLD",borderBlock=67}}
local b = {def={tileset="OVERWORLD",borderBlock=15}}
Tiles.setVoidFill("fade")
assert(Tiles.borderBlockFor(a)==67 and Tiles.borderBlockFor(b)==15)
assert(Tiles.fillKey(a)~=Tiles.fillKey(b))
Tiles.setVoidFill("trees")
assert(Tiles.fillKey(a)==Tiles.fillKey(b))
local Fade = require("src.render.VoidFade")
local owner = {}
local function draw(map, ticks)
  for _=1,ticks do Fade.tick(owner) end
  return Fade.crossfade(owner,map,map,Fade.consume(owner))
end
assert(draw(a,25)==nil)
local from,alpha=draw(b,5)
assert(from==a and alpha==0.05)
assert(select(2,draw(b,9))==0.5)
assert(select(2,draw(b,0))==0.5)
assert(draw(a,1)==b)
assert(draw(a,19)==nil and owner.borderFrom==nil)
local t = require("tests.engine._perf_native")
local Void = require("src.core.game3.void_fill")
local mod = {}
t.def.midLayout.borderWidth, t.def.midLayout.borderHeight = 1, 1
t.def.midLayout.borderMids = {42}
Void.tick()
t.draw(0)
assert(Void.elapsed(mod) == 1)
t.def = {pair="b",midLayout={width=64,height=64}}
t.void = true
Void.tick()
t.draw(0,nil,true)
assert(Void.elapsed(mod) == 1)
t.draw(0,nil,false,true)
local f = assert(t.view._voidFrom)
assert(f.t == 1 and f.under["void|a"][1][1] == 42)
for _=1,9 do Void.tick() end
t.draw(0)
assert(f.t == 10 and Void.elapsed(mod) == 9)
t.draw(0)
assert(f.t == 10 and Void.elapsed(mod) == 0)
for _=1,10 do Void.tick() end
t.draw(0)
assert(not t.view._voidFrom)
print("PASS void fill keys, warp tiles and independent 20 tick fades")
