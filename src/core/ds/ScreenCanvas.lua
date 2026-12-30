-- Scratch buffers for live DS effects. A resized buffer is empty, so
-- callers accumulating previous frames must seed it again on replacement.
local ScreenCanvas = {}

function ScreenCanvas.ensure(current, dpi, width, height)
  dpi, width, height = dpi or 1, width or 512, height or 384
  if current then
    if (current.getDPIScale and current:getDPIScale() or 1) == dpi
      and (not current.getDimensions or current:getWidth() == width and current:getHeight() == height) then return current end
    current:release()
  end
  local canvas = love.graphics.newCanvas(width,height,{dpiscale=dpi})
  canvas:setFilter("nearest","nearest")
  return canvas
end

return ScreenCanvas
