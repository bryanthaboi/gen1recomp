-- Black's ov088 menu uses one Continue card followed by short commands.
-- Leave room at both edges of a single LCD, even with every row unlocked.
local Art=require("src.core.game4.UiArt")
local Title={}

function Title.layout(commands)
  local card=commands<=3 and 112 or commands<=5 and 92 or 76
  local row=math.min(24,math.floor((188-card)/commands))
  return math.floor((192-card-commands*row)/2),card,row
end

local saved={"continue","new","gift","competition","exit"}
local fresh,refused={"new","exit"},{"exit"}

function Title.rows(g)
  return g.continue and saved or g.refused and refused or fresh
end

function Title.place(g)
  if g.continue then return Title.layout(#saved-1) end
  return g.refused and 120 or 16,0,24
end

function Title.hit(g,x,y)
  if x<32 or x>=224 then return end
  local top,card,row=Title.place(g)
  if y<top then return end
  if y<top+card then return 1 end
  local i=math.floor((y-top-card)/row)+(g.continue and 2 or 1)
  if Title.rows(g)[i] then return i end
end

function Title.art(cart)
  local path="a/0/3/5"
  return {bg=Art.screen(cart,path,3,2,4,{opaque=true}),
    short=Art.screen(cart,path,3,7,4),
    selected=Art.screen(cart,path,3,7,4,{bank=-1})}
end

return Title
