-- Capture the preview's actual button bounds without a cartridge or GPU.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black preview title")
local View=require("src.core.game5.View")
local art={short={},selectedLong={},avatar=function() end}
local g={mode="titlesave",background="titlesave",menu={},cursor=1,hasFile=true,
  dualScreen=false,canvas={},startArt=art,continue={name="Test",map="route",stage=5,
    gender="boy",playtime=0,party={},seen={}},text={get=function() return "" end},
  font={draw=function() end},press=function(self,key) self.pressed=key end}
local rows={}
love.graphics.draw=function(image,_,y,_,_,scale)
  if image==art.short or image==art.selectedLong then
    local height=(image==art.short and 24 or 112)*(scale or 1)
    rows[#rows+1]={top=y,bottom=y+height}
  end
end
View.draw(g)
T.eq(#rows,5,"Continue and all four commands are drawn")
local bottom=0
for i,row in ipairs(rows) do
  T.check(row.top>=bottom and row.bottom<=192,"complete, separate row "..i)
  bottom=row.bottom
  g.pressed=nil
  View.tap(g,128,(row.top+row.bottom)/2)
  if i<=2 then
    T.check(g.pressed=="a" and g.cursor==i,"tap matches row "..i)
  else
    T.eq(g.pressed,nil,"unavailable command ignores taps")
  end
end
g.dualScreen=true
View.tap(g,128,127)
T.eq(g.cursor,1,"stacked Continue unchanged")
View.tap(g,128,128)
T.eq(g.cursor,2,"stacked New Game unchanged")
T.finish()
