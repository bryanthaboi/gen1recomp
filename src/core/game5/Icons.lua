-- The small Pokémon icons. ARM9 0x0201babc picks the picture and 0x0201bb5c its palette.
local Icons={path="a/0/0/7"}
local forms={}

function Icons.find(cart,mon)
  local Art,Data=require("src.core.game5.battle.Art"),require("src.core.game5.battle.Data")
  local index=mon.egg and (mon.id==490 and 651 or 650)
    or (Art.spriteIndex(cart,mon.id,Data.formIndex(mon.id,mon.form),forms))
  local member=2*index+7
  local colors=cart:member("menu_tables",0):byte(index+1)
  assert(colors,"Missing or damaged icon data. Please re-import Black.")
  if mon.gender==1 and not mon.egg and #cart:member(Icons.path,member+1)>0 then
    return member+1,math.floor(colors/16)
  end
  return member,colors%16
end

local function ramp(mon)
  return not mon.egg and require("src.mods.DSSprites").monRamp(mon.id) or nil
end

function Icons.tiles(cart,mon,rows,first)
  local member,palette=Icons.find(cart,mon)
  return require("src.core.game4.UiArt").tiles(cart,Icons.path,member,0,4,rows,
    {palette=palette,first=first,ramp=ramp(mon)})
end

function Icons.cell(cart,mon)
  local member,palette=Icons.find(cart,mon)
  return require("src.core.game4.UiArt").cell(cart,Icons.path,member,2,0,0,palette,nil,ramp(mon))
end

function Icons.key(mon)
  if mon.egg then return mon.id==490 and "manaphy" or "egg" end
  return mon.id+10000*(mon.form or 0)+(mon.gender==1 and 0.5 or 0)
end

return Icons
