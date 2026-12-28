-- Initial Black Trainer Card, based on ov111/viewer_main and viewer_text.
-- The bottom window shows ID and play time from the reverse of the card.
local Art = require("src.core.game4.UiArt")
local path = "a/0/4/0"
local Card = {}
Card.__index = Card

function Card.new(menu)
  local cart,text = menu.cart,menu.text
  local labels = {}
  for i=0,6 do labels[i] = text:get(187,i) end
  return setmetatable({cart=cart, font=menu.font, labels=labels, portraits={},
    trainer=text:get(191,0), nature=text:get(187,31), money=text:get(187,57),
    backdrop=Art.screen(cart,path,30,40,15), front=Art.screen(cart,path,32,42,15)},Card)
end

local left = {color={9/31,9/31,9/31},shadow={20/31,20/31,20/31}}
local right = {align="right",color=left.color,shadow=left.shadow}
function Card:draw(p)
  local g,font = love.graphics,self.font
  if not self.portraits[p.gender] then
    self.portraits[p.gender] = Art.screen(self.cart,path,31,p.gender=="girl" and 44 or 43,15)
  end
  g.draw(self.backdrop)
  g.draw(self.front)
  g.draw(self.portraits[p.gender])
  local function line(id,value,y,x)
    font:draw(self.labels[id],24,y,left)
    font:draw(value,x or 152,y,right)
  end
  line(0,p.name,32)
  line(1,self.trainer,48)
  line(2,self.nature,64)
  if p.stage>=4 then
    local caught,count={},0
    for _,mon in ipairs(p.party) do
      if not caught[mon.id] then caught[mon.id],count=true,count+1 end
    end
    line(3,tostring(count),80)
  end
  line(4,self.money:gsub("{0206:0}",tostring(p.money or 3000)),104,232)
  local minutes = math.floor(p.playtime/60)
  line(5,p.trainerId and ("%05d"):format(p.trainerId) or "-----",120,232)
  line(6,("%d:%02d"):format(math.floor(minutes/60),minutes%60),136,232)
end

return Card
