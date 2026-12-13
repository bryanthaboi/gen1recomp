local function noop() end
local t = {polls=0, draws={}, atlases={}, map={world={}, neighborList={}}}
local function batch(texture)
  local b = {}
  function b:getTexture() return texture end
  function b:getCount() return #self end
  function b:clear() for i=#self,1,-1 do self[i]=nil end end
  function b:set(i,q,x,y) self[i]={q,x,y} end
  function b:add(q,x,y) self:set(#self+1,q,x,y) return #self end
  return b
end
_G.love = {graphics={newSpriteBatch=batch,setColor=noop,rectangle=noop,
  draw=function(b,x,y) table.insert(t.draws,{b,x,y}) end}}
require("src.import.gba.versions").NATIVE_RENDER = true
function t.atlas(pair)
  t.atlases[pair]={image={},overImage={},layered=true,pair=pair}
end
t.atlas("a")
t.atlas("b")
local function slot(_,mid) return mid end
package.loaded["src.core.game3.tileset_native"] = {
  _pairs=t.atlases, ready=function() return true end, get=function(pair) return t.atlases[pair] end,
  slotFor=slot, quad=slot, overQuad=slot,
}
package.loaded["src.core.game3.tileset_anim"] = {setVisiblePairs=noop}
package.loaded["src.core.game3.asset_stream"] = {poll=function() t.polls=t.polls+1 end}
package.loaded["src.core.game3.map"] = t.map
t.def = {pair="a",midLayout={width=64,height=64}}
function t.map.worldMidAt(x,y)
  return (x==1 and y==1 and t.mid) or (x+y)%7, x<0 and "b" or "a", t.void and y<0
end
local V = require("src.core.game3.field_view")
t.view = V
for i=1,200 do
  local k,v = debug.getupvalue(V.draw,i)
  if k=="drawNativeTiles" then t.under=v end
  if k=="drawNativeOverTiles" then t.over=v end
end
function t.draw(x,w,prepare,after)
  t.draws={}
  assert(t.under(t.def,x,0,w or 240,160,prepare,after))
  if not prepare then t.over() end
end
function t.geometry()
  local cells={}
  for y,row in pairs(V._nativeVisibleCells) do
    for x,c in pairs(row) do
      for _,layer in ipairs({"under","over"}) do
        local batches = layer=="under" and V._nativeBatches or V._nativeOverBatches
        local s = batches[c.key][c[layer].index]
        assert(s[1]==t.map.worldMidAt(x,y))
        assert(s[2]==(x-V._nativeBaseBx)*16 and s[3]==(y-V._nativeBaseBy)*16)
        cells[#cells+1]=table.concat({x,y,layer,c.key,s[1]},",")
      end
    end
  end
  table.sort(cells)
  return table.concat(cells,"|")
end
return t
