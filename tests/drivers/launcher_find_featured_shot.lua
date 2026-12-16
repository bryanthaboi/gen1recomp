return function()
  local U = dofile("tests/drivers/util.lua")
  local RomImporter = require("src.import.RomImporter")
  local dir = os.getenv("SHOT_DIR") or "/tmp/findfeatured"
  love.window.setMode(1024, 768, { resizable = true, highdpi = true })
  U.wait(2)

  local imp = RomImporter.new(function() end, { launcher = true })
  imp:_switchTab("find")
  for _ = 1, 1200 do
    imp:update(1 / 60)
    coroutine.yield()
    if imp.findLoaded and not imp._findFetch then break end
  end
  local mods = (imp.findIndex and imp.findIndex.mods) or {}
  local featured = {}
  for _, e in ipairs(mods) do if e.featured then featured[#featured + 1] = e.id end end
  U.log("index mods:", #mods, "featured in index:", table.concat(featured, ","))

  local canvas = love.graphics.newCanvas(1024, 768)
  local function frame()
    love.graphics.push("all")
    love.graphics.setCanvas(canvas)
    love.graphics.clear(0, 0, 0, 1)
    imp:draw()
    love.graphics.pop()
  end
  for _ = 1, 60 do imp:update(1 / 60) frame() coroutine.yield() end
  U.log("modSort:", tostring(imp.modSort), "_modSortDefault:", tostring(imp._modSortDefault))
  local list = imp._findSortCache and imp._findSortCache.list or {}
  U.log("sort cache key:", tostring(imp._findSortCache and imp._findSortCache.key))
  for i = 1, math.min(5, #list) do U.log(("  #%d %s featured=%s"):format(i, tostring(list[i].id), tostring(list[i].featured))) end
  frame()
  canvas:newImageData():encode("png", "bsfeat_find.png")
  U.log("shot", love.filesystem.getSaveDirectory() .. "/bsfeat_find.png")
  local first = list[1]
  if first and first.featured then U.log("PASS featured mod is first") love.event.quit(0)
  else U.log("FAIL featured mod is not first") love.event.quit(1) end
end
