local t=require("tests.engine._perf_native")
local V=t.view
local function drawn(batch)
  for _,d in ipairs(t.draws) do if d[1]==batch then return true end end
  return false
end
t.void=true
t.draw(-16)
local u,o=V._nativeBatches.b,V._nativeOverBatches.b
local vu,vo=V._nativeBatches["void|b"],V._nativeOverBatches["void|b"]
t.draw(0)
assert(drawn(u) and drawn(o) and drawn(vu) and drawn(vo))
local n=u:getCount()
assert(#V._nativeFreeUnder.b<n)
t.draw(16)
assert(n>0 and #V._nativeFreeUnder.b==n and #V._nativeFreeOver.b==o:getCount())
local empty=#t.draws
assert(not drawn(u) and not drawn(o) and not drawn(vu) and not drawn(vo),"vacant submissions "..(empty-4))
t.draw(0)
assert(drawn(u) and drawn(o) and u:getCount()==n and drawn(vu) and drawn(vo))
t.map.neighborList={{def=t.def}}
t.def={pair="a",midLayout={width=64,height=64}}
t.draw(0)
assert(V._voidFrom and drawn(vu) and drawn(vo))
t.atlas("a")
t.draw(0)
assert(drawn(V._nativeBatches.a) and drawn(V._nativeOverBatches.a))
assert(V._nativeBatches.a:getTexture()==t.atlases.a.image)
t.geometry()
