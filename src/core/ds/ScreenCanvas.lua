-- Scratch buffers for live DS effects. A resized buffer is empty, so
-- callers accumulating previous frames must seed it again on replacement.
local ScreenCanvas = {}

function ScreenCanvas.ensure(current, dpi)
  dpi = dpi or 1
  if current then
    if (current.getDPIScale and current:getDPIScale() or 1) == dpi then return current end
    current:release()
  end
  local canvas = love.graphics.newCanvas(512,384,{dpiscale=dpi})
  canvas:setFilter("nearest","nearest")
  return canvas
end

return ScreenCanvas
