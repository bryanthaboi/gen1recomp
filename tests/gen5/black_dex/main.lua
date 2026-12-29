-- Muted, isolated menu fixture. No campaign or file-backed profile.
local function checkFrames(cart)
  -- Compare the actual first animation pose to independently addressed
  -- cartridge blocks. Include the two eggs so an offset error is visible.
  local art=require("src.core.game5.battle.Art").new(cart)
  local lg=love.graphics
  local target=lg.newCanvas(128,128)
  local strip=lg.newCanvas(512,256)
  local function frame(mon)
    lg.setCanvas(target)
    lg.clear(0,0,0,0)
    art:sprite(mon,64,64,1,0)
    lg.setCanvas()
    local data=target:newImageData()
    local digest=love.data.hash("sha256",data:getString())
    data:release()
    return digest
  end
  local previous={}
  for i,sample in ipairs({{650,0,650},{651,0,651},{201,1,652},{649,4,711},
      {585,0,585},{585,1,701},{585,2,702},{585,3,703}}) do
    local digest=frame(sample[3])
    assert(digest==frame({id=sample[1],form=sample[2]}),"incorrect form block")
    assert(not previous[digest],"repeated egg or form image")
    previous[digest]=true
    lg.setCanvas(strip)
    lg.draw(target,((i-1)%4)*128,math.floor((i-1)/4)*128)
    lg.setCanvas()
  end
  if os.getenv("BLACK_FRAMES") then
    local out=assert(io.open(os.getenv("BLACK_FRAMES").."/forms.png","wb"))
    out:write(strip:newImageData():encode("png"):getString())
    out:close()
  end
  target:release()
  strip:release()
end

local function verify()
  local file=assert(io.open(assert(os.getenv("BLACK_ROM")),"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  require("src.core.GameVersion").set("black")
  checkFrames(cart)
  local View=require("src.core.game5.View")
  local Storage=require("src.core.game5.Storage")
  local g=require("src.core.Game5").new()
  g:init(cart,{blackMusicVol=0,blackSfxVol=0})
  g.canvas=love.graphics.newCanvas(512,384,{dpiscale=1})
  g.depth=love.graphics.newCanvas(512,384,{format="depth24stencil8",readable=false,dpiscale=1})
  local p=g.player
  p.stage,p.starter,p.name=5,495,"Test"
  assert(Storage.receive(p,g.battle:mon(495,12)))
  assert(Storage.receive(p,g.battle:mon(585,22,10,1)))
  require("src.core.game5.Party").sight(p,{id=585,form=3})
  require("src.core.game5.Party").sight(p,{id=550,form=1})
  require("src.core.game5.script.Commands")[0x1d2]({g=g})
  g:scene("field")
  local function render(label,top)
    assert(g.mode=="dex")
    g:draw()
    local panel=top and g.canvas or g.dualScreen and g.bottom or g.canvas
    local pixels=panel:newImageData()
    local digest=love.data.hash("sha256",pixels:getString())
    if os.getenv("BLACK_FRAMES") and label then
      local out=assert(io.open(os.getenv("BLACK_FRAMES").."/"..label..".png","wb"))
      out:write(pixels:encode("png"):getString())
      out:close()
    end
    pixels:release()
    return digest
  end
  for _,dual in ipairs({false,true}) do
    g.dualScreen=dual
    g:press("start")
    assert(g.menu:focus(3))
    g:press("a")
    if g.mode=="fade" then g:press("a") end
    for _=1,8 do g:step(1/60) end
    g:press("up")
    assert(g.regional[g.cursor]==585)
    local list=render(dual and "lower" or "single")
    local detailSummer
    if not dual then
      View.tap(g,180,178)
      assert(g.dexDetail)
      detailSummer=render("detail_summer")
      assert(detailSummer~=list)
      View.tap(g,128,96)
      assert(not g.dexDetail and render()==list)
    else
      detailSummer=render("upper_summer",true)
      local prev=g.cursor
      g.cursor=550-494
      local uncaught=render("upper_uncaught",true)
      assert(uncaught~=detailSummer)
      g.cursor=prev
    end
    View.tap(g,120,178)
    assert(g.dex.page=="forms")
    local summer=render(not dual and "summer")
    View.tap(g,100,178)
    local winter=render(dual and "winter")
    assert(g.dex.form==2 and summer~=winter)
    View.tap(g,128,96)
    if not dual then
      assert(g.dexDetail)
      local detailWinter=render("detail_winter")
      assert(detailWinter~=detailSummer and detailWinter~=winter)
      g:press("b")
      assert(not g.dexDetail and g.dex.page=="forms" and g.dex.form==2)
    else
      assert(not g.dexDetail and g.dex.page=="forms" and g.dex.form==2)
      assert(render("upper_winter",true)~=detailSummer)
    end
    View.tap(g,203,178)
    assert(render()==list)
    View.tap(g,44,178)
    assert(g.dex.page=="search")
    View.tap(g,236,58)
    local search=render(not dual and "search")
    View.tap(g,50,180)
    assert(g.dex.page=="empty" and render(dual and "empty")~=search)
    View.tap(g,190,180)
    for _=1,3 do View.tap(g,232,58) end
    View.tap(g,55,180)
    assert(#g.dex.results==1 and g.dex.results[1]==585)
    assert(render(dual and "results")~=list)
    View.tap(g,220,180)
    assert(render()==list)
    g:press("b")
    if g.mode=="fade" then g:press("a") end
    assert(g.mode=="field" and not g.dex)
  end
  g:reset()
end

function love.load()
  local ok,err=xpcall(verify,debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black Pokédex search, forms and touch passed in both layouts" or err)
  love.event.quit(ok and 0 or 1)
end
