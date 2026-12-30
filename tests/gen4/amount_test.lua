local T=require("tests.harness").suite("HeartGold savings number pad")
local Amount=require("src.core.game4.field.Amount")
local game={player={money=3200,savings=250}}
local result,calls
local function done(n) result,calls=n,(calls or 0)+1 end
local keypad=Amount.new(game,0,3200,done)
T.eq(#keypad.digits,4,"field width from maximum")
T.eq(keypad.first,80,"four digits centered")
keypad:keypressed("left")
T.eq(keypad.pad,4,"top row wraps")
keypad:keypressed("z")
keypad:keypressed("escape")
T.eq(keypad.pad,11,"Start shortcut")
keypad:keypressed("z")
T.eq(calls,nil,"overdraw blocked")
T.check(keypad.balance,"review savings after invalid amount")
keypad:keypressed("x")
keypad:keypressed("x")
T.eq(keypad.place,1,"B moves cursor to previous digit")
keypad:mousepressed(352,160,1)
keypad:mousepressed(256,160,1)
T.same(keypad.digits,{3,2,0,0},"touch enters most significant digits first")
keypad:keypressed("down")
keypad:keypressed("down")
T.eq(keypad.pad,11,"middle column leads to Confirm")
keypad:keypressed("z")
keypad:keypressed("z")
T.eq(result,3200,"maximum allowed")
T.eq(calls,1,"single callback")
T.eq(game.player.money,3200,"only the field script can transfer funds")
keypad=Amount.new(game,1,250,done)
keypad:mousepressed(256,48,1)
T.eq(keypad.place,2,"select a decimal place")
keypad:mousepressed(64,256,1)
keypad:mousepressed(80,352,1)
T.eq(keypad.place,2,"Back button")
keypad:mousepressed(256,352,1)
T.eq(result,50,"withdraw with leading zero")
keypad=Amount.new(game,1,999999,done)
T.eq(#keypad.digits,6,"six-digit cap")
keypad:mousepressed(432,352,1)
T.eq(result,0,"Quit cancels")
keypad=Amount.new(game,0,0,done)
T.eq(#keypad.digits,1,"zero cap still offers a digit")

local rom=os.getenv("HEARTGOLD_ROM")
if rom and rom~="" then
  local f=assert(io.open(rom,"rb"))
  game.cart=require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local original=love
  local function noop() end
  love={image={newImageData=function(w,h,fmt,bytes)
    if bytes then assert(#bytes==w*h*4) end
    return {setFilter=noop,setPixel=noop,release=noop}
  end},graphics={newImage=function(data)return data end,newQuad=function(...)return {...} end,
    getColor=function()return 1,1,1,1 end,setColor=noop,rectangle=noop,
    draw=function(image)assert(image)end}}
  keypad=Amount.new(game,1,250,done)
  keypad:draw()
  keypad:mousepressed(256,48,1)
  keypad:draw()
  keypad:keypressed("z")
  keypad:draw()
  keypad:update(0.25)
  keypad:keypressed("select")
  keypad:draw()
  T.eq(keypad.blink,0,"blink fades")
  T.eq(keypad.text:message(196,25),"CONFIRM","native button labels")
  love=original
end
T.finish()
