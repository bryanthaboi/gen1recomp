-- Run with a private identity and a read-only BLACK_ROM. No live save.
local function verify()
  require("src.core.GameVersion").set("black")
  local file=assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local data=assert(require("src.core.game5.Credits").load(cart))
  local View=require("src.core.game5.View")
  local Playback=require("src.core.game5.CreditsView")
  local audio={calls={}}
  for _,name in ipairs({"play","effect","fadeMusic","stopMusic"}) do
    audio[name]=function(self,...) self.calls[#self.calls+1]={name,...} end
  end
  local lg=love.graphics
  local g={cart=cart,dualScreen=true,mode="credits",audio=audio,
    canvas=lg.newCanvas(512,384,{dpiscale=1}),
    depth=lg.newCanvas(512,384,{dpiscale=1,format="depth24stencil8",readable=false})}
  local function render(label)
    local depth=lg.getStackDepth()
    View.draw(g)
    assert(not g.credits.error,g.credits.error)
    assert(lg.getStackDepth()==depth and lg.getCanvas()==nil)
    local function capture(canvas,index)
      local pixels=canvas:newImageData()
      local digest=love.data.hash("sha256",pixels:getString())
      local dir=os.getenv("BLACK_FRAMES")
      if dir and label then
        local out=assert(io.open(dir.."/"..label.."-"..index..".png","wb"))
        out:write(pixels:encode("png"):getString())
        out:close()
      end
      pixels:release()
      return digest
    end
    local upper=capture(g.canvas,1)
    if g.dualScreen then return upper,capture(g.bottom,2) end
    return upper
  end
  local function advance(n)
    for i=1,n do
      local done,err=Playback.update(g,1/60)
      assert(done~=nil,err)
      if done then assert(i==n,"unexpected completion") return true end
    end
    return false
  end
  local function release()
    local s=g.credits
    Playback.release(s)
    Playback.release(s)
    assert(not (s.shader or s.batches or s.data or s.image or s.cache or s.logo))
    g.credits=nil
  end

  g.credits=assert(Playback.start(g,"credits",data))
  local dark,blank=render()
  assert(dark==blank)
  advance(100)
  local logo,lower=render("logo")
  assert(logo~=dark and lower==blank)
  advance(140)
  local page,empty=render("page")
  assert(page~=logo and page~=dark and empty==blank)
  advance(840)
  local top,bottom=render("scroll")
  assert(top~=dark and bottom~=blank and top~=bottom)
  g.dualScreen=false
  assert(render("single")~=dark)
  g.dualScreen=true
  advance(2500)
  local first=render("camera")
  assert(first~=dark and g.credits.shader and next(g.credits.cache.images))
  advance(4000)
  assert(render("wide")~=first)
  for _=1,1500 do
    if g.credits.phase=="wipe" then break end
    assert(not advance(1))
  end
  assert(g.credits.phase=="wipe")
  advance(6)
  assert(render()==dark)
  assert(advance(122))
  release()

  g.credits=assert(Playback.start(g,"demo",data))
  require("tests.gen5.black_credits.demo")(g,render,advance)
  release()
  assert(audio.calls[#audio.calls][1]=="stopMusic")
  print("Black interlude camera, cues and cleanup passed")

  g.credits=assert(Playback.start(g,"end",data))
  assert(render()==dark)
  advance(8)
  local fading=render()
  advance(8)
  local full,black=render("end")
  assert(full~=dark and fading~=full and fading~=dark and black==blank)
  g.dualScreen=false
  assert(render()==full)
  g.credits.dismiss=true
  assert(advance(17) and render()==dark)
  release()
  -- A rendering failure unwinds the graphics stack and waits for update.
  g.credits=assert(Playback.start(g,"end",data))
  g.cart=nil
  local depth=lg.getStackDepth()
  View.draw(g)
  local done,err=Playback.update(g,1/60)
  assert(done==nil and err and err==g.credits.error and lg.getStackDepth()==depth)
  release()
  g.canvas:release()
  g.bottom:release()
  g.depth:release()
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black first credits and ending screens passed" or err)
  love.event.quit(ok and 0 or 1)
end
