-- Render the two camera tracks in an isolated LÖVE guest with BLACK_ROM.
local function verify()
  local Gift = require("src.core.game5.Gift")
  local Cart = require("src.import.gen5.Cart")
  local file = assert(io.open(assert(os.getenv("BLACK_ROM")), "rb"))
  local gift = Gift.new(Cart.open(file:read("*a")))
  file:close()
  local out = os.getenv("GIFT_FRAMES")
  local canvas = love.graphics.newCanvas(256,192)
  for _,frame in ipairs({0,60,90,120,138,150,180,199,210,226,250,280,304}) do
    love.graphics.setCanvas({canvas,depth=true})
    love.graphics.clear(0,0,0,1)
    gift:draw(frame/60)
    love.graphics.setCanvas()
    local data = canvas:newImageData()
    if frame==304 then
      -- A highlight plane in front of the box can mask all three balls
      -- if it incorrectly writes depth. Sample each red upper hemisphere.
      for _,point in ipairs({{64,91},{128,60},{191,91}}) do
        local r,g,b=data:getPixel(unpack(point))
        assert(r>0.75 and g<0.5 and b<0.5,"Occluded Poké Ball")
      end
    end
    if out then
      local png = assert(io.open(out.."/gift-"..frame..".png","wb"))
      png:write(data:encode("png"):getString())
      png:close()
    end
    data:release()
  end
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  if not ok then print(err) else print("Black gift rendering passed") end
  love.event.quit(ok and 0 or 1)
end
