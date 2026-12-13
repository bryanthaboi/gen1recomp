local F = require("src.core.game3.field_effects_rse")
local draws = 0
local image = {getDimensions=function() return 1,1 end}
local quad = {setViewport=function() end}
local sheet = {image=image, fw=1, fh=1, quads={[0]=quad}}
_G.love = {image={newImageData=function() return {} end}, graphics={
  newImage=function() return image end, newQuad=function() return quad end,
  setColor=function() end, draw=function(img,q)
    assert(img == image and q == quad)
    draws = draws + 1
  end,
}}
package.loaded["src.core.game3.field_effects"] = {
  loadSheet=function() return sheet end, _cache={read=function() return "abcd" end},
}
F.shadowFor = function() return "test", 0 end
local objects = {}
package.loaded["src.core.game3.objects"] = objects
local weak = setmetatable({}, {__mode="v"})
local function run()
  for i=1,1000 do
    local e = {layer="actor", x=i, y=i, sortBias=2, sheet=sheet, a={}}
    F._list[i], weak[i] = e,e
  end
  local tree = {file="test", width=1, height=1, frames={{w=1,h=1,y=0}}}
  objects._order = {1,2,3}
  objects._byId = {
    {visible=true, disguise={a={}, sheet="test"}},
    {visible=true, berryTree={tree=tree, visible=true, anim={}}},
    {visible=true, jumpArc={shadow=true}},
  }
  for i,v in ipairs(objects._byId) do weak[1000+i] = v end
  local out = {}
  F.collectActors(out)
  collectgarbage()
  assert(#out == 1003)
  for i,a in ipairs(out) do
    assert(a.i == 94999+i and (a.fxEntry or a.fxObject) == weak[i])
    if i <= 1000 then assert(a.sortY == i-6) end
    a:draw(0,0)
  end
  assert(draws == 1003)
  objects._order, objects._byId = nil,nil
  F.invalidate()
end
run()
collectgarbage()
collectgarbage()
local n = 0
for _ in pairs(weak) do n = n+1 end
assert(n == 0, "retained effects and objects " .. n)
