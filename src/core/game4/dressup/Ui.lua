-- What the Dress-Up Shop, the Trainer Card, the signature and the Pokégear's
-- backgrounds share beyond mail/Screen.lua.
local Font=require("src.core.game4.Font")
local Ui={}
local g=love and love.graphics
local floor=math.floor

-- The edges of a line of text: the third colour of the letters, which Font
-- leaves out. Drawn in the current colour, below the text itself.
function Ui.outline(font,text)
  local data,at=love.image.newImageData(font:width(text),font.rows*8),0
  for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    for id=1,0x1de do
      if Font.character(id)==ch then
        for y=0,font.rows*8-1 do
          for x=0,font:width(ch)-1 do
            if floor(font:row(id,y,floor(x/8))/4^(7-x%8))%4==3 then data:setPixel(at+x,y,1,1,1,1) end
          end
        end
        at=at+font:width(ch)
        break
      end
    end
  end
  local image=g.newImage(data)
  image:setFilter("nearest","nearest")
  data:release()
  return image
end

-- The hand of the PC boxes in place of the stylus, for a pad: {x,y,down}. Its
-- fingertip is 8 pixels left of its middle and 6 below.
local pointer={path="a/0/1/9",tiles=66,cells=67,anims=68,colors=69,stride=2}
function Ui.hand(screen,hand) screen:sprite(pointer,hand.down and 9 or 8,hand.x+8,hand.y-6) end

-- The fades that uncover a screen from the top down, and cover it again from
-- the bottom up, in 6 steps and one screen after the other. first is 1 for the
-- upper one. curtain draws them.
function Ui.wipe(screen,out,first)
  screen.dark,screen.uncovered=0,screen.uncovered or {out and 192 or 0,out and 192 or 0}
  for _,side in ipairs({first,3-first}) do
    for i=1,6 do
      screen.uncovered[side]=out and 192-32*i or 32*i
      coroutine.yield()
    end
  end
end
function Ui.curtain(screen,side)
  local rows=screen.uncovered and screen.uncovered[side] or 192
  if rows>=192 then return end
  g.setColor(0,0,0)
  g.rectangle("fill",0,rows,256,192-rows)
  g.setColor(1,1,1)
end

return Ui
