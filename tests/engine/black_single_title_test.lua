-- Route every title row through the host's scaled viewport and event dispatch.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black title controls")
local Game=require("src.core.Game5")
local Title=require("src.core.game5.menu.Title")
local view=require("src.core.game4.Preferences")
local game=Game.new()
game.mode,game.menu,game.opening="titlesave",{},{}
game.audio={effect=function() end,play=function() end}
game.input:init(true)
love.graphics.getDimensions=function() return 873,711 end

-- Stop at the transition into the selected adventure.
function game:event() self.chosen=self.cursor end
local function tap(x,y)
  game.chosen=nil
  if game.continue then game.cursor=1 end
  local l,t,s=view.viewport(game.dualScreen)
  game:mousepressed(l+2*s*(x+.5),t+2*s*(y+.5),1,false)
  return game.chosen
end
for _,dual in ipairs({false,true}) do
  game.dualScreen=dual
  game.hasFile,game.continue,game.cursor=true,{},1
  local order,heights,last={},{},nil
  for y=0,191 do
    local i=tap(128,y)
    if i then
      if i~=last then order[#order+1]=i end
      heights[i]=(heights[i] or 0)+1
    end
    last=i
  end
  T.same(order,{1,2,3,4,5},"Continue, New Game, Mystery Gift, Battle Competition and EXIT GAME")
  T.same(heights,{92,24,24,24,24},"full hit areas")
  local seam,row=94,24
  T.eq(tap(32,seam-1),1,"last Continue pixel")
  T.eq(tap(223,seam),2,"first New Game pixel")
  T.eq(tap(31,seam),nil,"left margin")
  T.eq(tap(224,seam-1),nil,"right margin")
  T.eq(tap(128,seam+row),3,"first Mystery Gift pixel")
  T.eq(tap(128,seam+2*row-1),3,"last Mystery Gift pixel")
  T.eq(tap(128,seam+2*row),4,"first Battle Competition pixel")
  T.eq(tap(128,seam+3*row),5,"first EXIT GAME pixel")
  T.eq(tap(128,seam+4*row-1),5,"last EXIT GAME pixel")
  T.eq(tap(128,seam+4*row),nil,"bottom margin")
  if dual then T.eq(tap(128,192+56),nil,"lower LCD cannot confirm Continue") end
  game.hasFile,game.continue=false,nil
  T.eq(tap(128,15),nil,"no save top margin")
  T.eq(tap(128,16),1,"no save starts at New Game")
  T.eq(tap(128,39),1,"last New Game pixel")
  T.eq(tap(128,40),2,"EXIT GAME without a save")
  T.eq(tap(128,64),nil,"nothing below EXIT GAME")
end
for count=1,7 do
  local top,card,row=Title.layout(count)
  T.check(top>=0 and row>=14 and top+card+count*row<=192,"full rows fit with "..count.." commands")
end
for _,case in ipairs({{name="with a save",continue={},rows=5},{name="without a save",rows=2},
    {name="with a refused save",refused="damaged",rows=1}}) do
  game.mode,game.continue,game.refused,game.cursor="titlesave",case.continue,case.refused,1
  game.hasFile=case.rows~=2
  for _=2,case.rows do game:press("down") end
  T.eq(Title.rows(game)[game.cursor],"exit","down reaches EXIT GAME "..case.name)
  game:press("down")
  T.eq(game.cursor,1,"down wraps to the top "..case.name)
  game:press("up")
  T.eq(Title.rows(game)[game.cursor],"exit","up wraps to EXIT GAME "..case.name)
  local left=0
  game.leaving,game.returnToLauncher=nil,function() left=left+1 end
  game.event=nil
  game:press("a")
  T.eq(game.mode,"startrow","EXIT GAME flashes "..case.name)
  game:resume()
  T.eq(left,1,"EXIT GAME returns to the launcher "..case.name)
  game.leaving=nil
  function game:event() self.chosen=self.cursor end
end
game.mode="titlesave"
game.dualScreen,game.refused,game.hasFile=false,"damaged",true
T.eq(tap(128,42),nil,"damaged slot cannot be continued")
tap(128,88)
T.eq(game.mode,"title","return prompt remains available")
T.finish()
