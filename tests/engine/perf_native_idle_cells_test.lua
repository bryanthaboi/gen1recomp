local t = require("tests.engine._perf_native")
local V = t.view
t.draw(0)
local row, reads = V._nativeVisibleCells[0], 0
V._nativeVisibleCells[0] = setmetatable({}, {__index=function(_,x)
  reads=reads+1
  return row[x]
end})
V._voidFrom = {t=0,bx=0,by=0,dx=0,dy=0,under={},over={}}
t.draw(0)
t.draw(7)
V._nativeVisibleCells[0] = row
assert(t.polls==3 and V._voidFrom.t==2 and t.draws[1][2]==-23)
assert(t.draws[1][1]==V._nativeBatches.a and t.draws[3][1]==V._nativeOverBatches.a)
local function cellCount()
  local n=0
  for _,r in pairs(V._nativeVisibleCells) do for _ in pairs(r) do n=n+1 end end
  return n
end
local function shows(x,y,mid)
  local c=V._nativeVisibleCells[y] and V._nativeVisibleCells[y][x]
  assert(c, ("cell %d,%d missing"):format(x,y))
  for _,layer in ipairs({"under","over"}) do
    local batches = layer=="under" and V._nativeBatches or V._nativeOverBatches
    local s = c[layer] and batches[c.key][c[layer].index]
    assert(s and s[1]==mid, ("cell %d,%d %s shows %s"):format(x,y,layer,tostring(s and s[1])))
  end
end
local cells=cellCount()
t.mid=40
V.invalidateCell(1,1)
t.draw(7,nil,true)
assert(#t.draws==0 and V._voidFrom.t==3)
shows(1,1,40)
assert(cellCount()==cells)
t.draw(7,nil,false,true)
assert(V._voidFrom.t==3)
shows(1,1,40)
assert(cellCount()==cells)
t.geometry()
t.draw(16)
local geometry=t.geometry()
V._nativeDirty=true
t.draw(16)
assert(t.geometry()==geometry)
t.draw(16,480)
assert(V._nativeViewCols==33)
t.atlas("a")
t.draw(16,480)
assert(V._nativeBatches.a:getTexture()==t.atlases.a.image)
t.geometry()
assert(reads==0,"idle row reads " .. reads)
