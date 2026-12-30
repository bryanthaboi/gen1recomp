-- Screens built on Flow.lua without a display: a love that draws nothing, and
-- the frames that pass between two inputs.
local Screens={}
local function noop() end

-- draws counts what was drawn, by image.
function Screens.love()
  local draws=0
  local function image(w,h)
    local data=type(w)=="table" and w
    local self={w=data and data.w or w,h=data and data.h or h}
    for _,name in ipairs({"setFilter","setWrap","setPixel","mapPixel","release","setTexture","send","paste"}) do self[name]=noop end
    function self.getWidth() return self.w end
    function self.getHeight() return self.h end
    function self.getDimensions() return self.w,self.h end
    function self.getPixel() return 1,1,1,1 end
    return self
  end
  local g={newImage=image,newCanvas=image,newMesh=image,newShader=image,newImageData=image,
    newQuad=function(...) return {...} end,getColor=function() return 1,1,1,1 end,
    transformPoint=function(x,y) return x,y end,getScissor=noop,
    draw=function(what) assert(what,"nothing to draw");draws=draws+1 end}
  setmetatable(g,{__index=function() return noop end})
  return {graphics=g,image={newImageData=image},draws=function() return draws end}
end

-- Lets frames go by, a sixtieth of a second each.
function Screens.run(screen,frames)
  for _=1,frames or 60 do
    if screen.closed then return end
    screen:update(1/60)
  end
end
function Screens.press(screen,key,frames)
  screen:keypressed(key)
  Screens.run(screen,frames)
end
-- Several keys, with time enough for a message after each.
function Screens.keys(screen,text,frames)
  for key in text:gmatch("%S+") do Screens.press(screen,key,frames or 420) end
end
-- x and y are DS pixels.
function Screens.tap(screen,x,y,frames)
  screen:mousepressed(2*x,2*y,1)
  Screens.run(screen,frames)
end
return Screens
