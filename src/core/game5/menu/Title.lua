-- Black's ov088 menu uses one Continue card followed by short commands.
-- Leave room at both edges of a single LCD, even with every row unlocked.
local Art=require("src.core.game4.UiArt")
local Title={}

function Title.layout(commands)
  local card=commands<=3 and 112 or commands<=5 and 92 or 76
  local row=math.min(24,math.floor((188-card)/commands))
  return math.floor((192-card-commands*row)/2),card,row
end

function Title.art(cart)
  local path="a/0/3/5"
  return {bg=Art.screen(cart,path,3,2,4,{opaque=true}),
    short=Art.screen(cart,path,3,7,4),
    selected=Art.screen(cart,path,3,7,4,{bank=-1})}
end

return Title
