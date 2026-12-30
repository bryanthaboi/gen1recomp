local root = love.filesystem.getSource():gsub("[/\\]+$", "") .. "/../../"
package.path = root .. "?.lua;" .. root .. "?/init.lua;" .. package.path
local Sources = require("tests.gles.sources")

local checked, failed = 0, 0

local function visit(where, first, second)
  for _, es in ipairs({ true, false }) do
    checked = checked + 1
    local compiled, ok, message = pcall(love.graphics.validateShader, es, first, second)
    if not compiled then ok, message = false, ok end
    if not ok then
      failed = failed + 1
      print("FAIL " .. where .. (es and " (OpenGL ES)" or " (OpenGL)") .. "\n" .. message)
    end
  end
  local built, message = pcall(love.graphics.newShader, first, second)
  if not built then
    failed = failed + 1
    print("FAIL " .. where .. " (this device)\n" .. message)
  end
end

function love.load()
  love.window.setMode(64, 64, { borderless = true, x = 0, y = 0 })
  print(love.getVersion())
  print(love.graphics.getRendererInfo())
  Sources.each(root, visit)
  print(("%d shader checks, %d failed"):format(checked, failed))
  love.event.quit(failed == 0 and checked >= 200 and 0 or 1)
end

function love.errorhandler(message)
  print("FAIL " .. debug.traceback(message))
  return function() return 1 end
end
