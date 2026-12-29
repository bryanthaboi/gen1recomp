-- Isolated LÖVE guest with a read-only BLACK_ROM. No writes or saved frames.
local function verify()
  local Apps=require("src.core.game5.Apps")
  local View=require("src.core.game5.View")
  local Inventory=require("src.core.game5.Inventory")
  local f=assert(io.open(os.getenv("BLACK_ROM"),"rb"))
  local cart=require("src.import.gen5.Cart").open(f:read("*a"))
  f:close()
  require("src.core.GameVersion").set("black")
  local g=require("src.core.Game5").new()
  local opts=require("src.core.SaveData").defaultOptions()
  opts.blackMusicVol,opts.blackSfxVol=0,0
  g:init(cart,opts)
  g.canvas=love.graphics.newCanvas(512,384,{dpiscale=1})
  g.depth=love.graphics.newCanvas(512,384,{format="depth24stencil8",readable=false,dpiscale=1})
  local p=g.player
  p.stage,p.starter,p.name=5,495,"Test"
  for _,id in ipairs({495,506,599}) do
    assert(require("src.core.game5.Storage").receive(p,g.battle:mon(id,12)))
  end
  for _,id in ipairs({4,17,18,19,20,21,22,23,24,25,26,38,78,149,328,420,442}) do
    assert(Inventory.add(p,id))
  end
  g:scene("field")
  local function render(mode)
    if g.mode=="fade" then g:press("a") end
    assert(g.mode==mode,g.mode.." instead of "..mode)
    g.time=g.time+0.2
    g:draw()
    local panel=g.dualScreen and g.bottom or g.canvas
    local pixels=panel:newImageData()
    local low,high=3,0
    for y=8,380,8 do
      for x=8,508,8 do
        local r,b,c=pixels:getPixel(x,y)
        low,high=math.min(low,r+b+c),math.max(high,r+b+c)
      end
    end
    local digest=love.data.hash("sha256",pixels:getString())
    pixels:release()
    assert(high-low>1,mode.." panel is blank")
    return digest
  end
  local function open(choice)
    g:press("start")
    assert(g.menu:focus(choice))
    g:press("a")
  end
  local function back()
    g:press("b")
    if g.mode=="fade" then g:press("a") end
    assert(g.mode=="field",g.mode)
  end
  for _,dual in ipairs({false,true}) do
    g.dualScreen=dual
    open(1)
    local party=render("services")
    g:press("right")
    assert(party~=render("services"))
    View.tap(g,60,172)
    render("services")
    View.tap(g,50,58)
    render("services")
    back()
    open(2)
    local bag=render("bag")
    for _=1,8 do g:press("down") end
    assert(bag~=render("bag"))
    if dual then
      View.tap(g,150,72)
      assert(g.bagDetail=="use")
      render("bag")
      g:press("b")
    end
    for i,id in ipairs(g.items) do
      if id==149 or id==420 or id==442 then g.cursor=i render("bag") end
    end
    back()
    open(3)
    local dex=render("services")
    g:press("down")
    assert(g.cursor==2 and dex~=render("services"))
    g:press("up")
    back()
    for _,mode in ipairs({"deposit","withdraw","move","battle","items"}) do
      g:event(function() require("src.core.game5.menu.Boxes").open(g,mode) end)
      local pc=render("services")
      View.tap(g,240,178)
      assert(g.service.asking and pc~=render("services"))
      View.tap(g,220,130)
      back()
    end
    g:event(Apps.shop)
    render("services")
    View.tap(g,60,36)
    render("services")
    g:press("b")
    back()
  end
  g:reset()
  assert(not package.loaded["src.core.game5.native.Client"])
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black party, Bag, Dex, PC and shop rendered in both layouts" or err)
  love.event.quit(ok and 0 or 1)
end
