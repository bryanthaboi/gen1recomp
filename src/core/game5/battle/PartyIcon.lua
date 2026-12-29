-- Party icons with their held item and pace, a/0/0/7 member 3 and the small
-- pictures of a/0/8/3.
local UiArt=require("src.core.game4.UiArt")
local Animation=require("src.import.gen5.Animation")
local PartyIcon={}
local icons="a/0/8/3"
local ailment={1,3,2,5,4,4}

function PartyIcon.load(cart,a)
  a.cells={}
  a.motion=Animation.nanr(UiArt.member(cart,"a/0/0/7",3))
  function a.cell(tiles,palette,cells,index,x,y,bank)
    local key=table.concat({tiles,palette,cells,index,bank or ""},"/")
    if not a.cells[key] then a.cells[key]=UiArt.cell(cart,icons,tiles,cells,index,palette,bank) end
    love.graphics.setColor(1,1,1)
    a.cells[key](x,y)
  end
  return a
end

function PartyIcon.condition(mon)
  if mon.egg then return end
  if mon.hp==0 then return 6 end
  return ailment[mon.status]
end

-- Overlay 91 0x021bab04 picks the pace. The icon under the cursor hops.
function PartyIcon.draw(controls,a,mon,x,y,time,chosen,itemX,itemY)
  local tempo=0
  if mon.egg then tempo=1
  elseif mon.hp>0 then
    local part=mon.hp/mon.maxHp
    tempo=PartyIcon.condition(mon) and 5 or part==1 and 1 or part>0.5 and 2 or part>0.2 and 3 or 4
  end
  local frame=Animation.frame(a.motion,tempo,math.floor(time*60+1e-6))
  local cell=frame and frame.cell_id or 0
  controls:icon(mon,x-16+(cell==2 and 1 or 0),y-16-(chosen and cell==1 and 6 or 0),cell==1 and 1 or 0)
  if not mon.egg and (mon.item or 0)>0 then
    a.cell(65,66,67,mon.item>=137 and mon.item<=148 and 1 or 0,itemX or x+8,itemY or y+8)
  end
end

return PartyIcon
