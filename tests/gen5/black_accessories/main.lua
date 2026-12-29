-- Muted, disposable LÖVE guest with a read-only BLACK_ROM.
local function verify()
  local f=assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local cart=require("src.import.gen5.Cart").open(f:read("*a"))
  f:close()
  local Font=require("src.core.game5.Font")
  local g={cart=cart,player={cgear=true},time=0,menu={},audio={effect=function() end},
    host=require("src.core.SaveData").defaultOptions(),font=Font.new(cart),small=Font.new(cart,1),
    text=require("src.core.game5.Text").new(cart)}
  g.options=require("src.core.game5.Options").new(cart,g.font,g.small)
  local menu=require("src.core.game5.Recomp").new(g)
  g.menu.recomp=menu
  local canvas=love.graphics.newCanvas(512,384,{dpiscale=1})
  local function render(...)
    for _,key in ipairs({...}) do menu:action(key) end
    love.graphics.push("all")
    love.graphics.setCanvas(canvas)
    love.graphics.scale(2,2)
    menu:draw()
    love.graphics.pop()
    local image=canvas:newImageData()
    local hash=love.data.hash("sha256",image:getString())
    image:release()
    return hash
  end
  local home=render("select")
  local gear=render("z")
  assert(home~=gear)
  local cards=render("z")
  assert(cards~=gear and render("x")==gear)
  for _,title in ipairs({"HABITATS","BERRY GARDEN"}) do
    local area=render("down","z")
    assert(menu:top().title==title)
    local board=render("z")
    assert(board~=area)
    menu:pointer(32,44)
    assert(menu:top().first==1 and render()~=board)
    assert(render("x")==area)
    render("x")
  end
  local mic=render("x","down","z")
  assert(render("z")~=mic)
  assert(render("x","down","z")~=mic)
  assert(not package.loaded["src.core.game5.native.Client"])

end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  if not ok then print(err) else print("Black offline accessory rendering passed") end
  love.event.quit(ok and 0 or 1)
end
