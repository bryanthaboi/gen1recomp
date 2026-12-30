-- One of 17 routes has an outbreak each day once the Hall of Fame has
-- been entered. Overlay 21 +0x21aa8 finds it and +0x21ae4 uses it.
local Binary=require("src.import.gen5.Binary")
local dice=require("src.core.game5.battle.Random").dice
local Outbreak={archive="outbreak_tables",rows=17}
local entered=0x960

-- Overlay 10 +0x13ea4 and ARM9 0x0200d440.
function Outbreak.daily(s) s.outbreak=dice(0,Outbreak.rows-1) end

function Outbreak.current(cart,p)
  if not (p.flags and p.flags[entered] and p.services) then return end
  local ok,archive=pcall(cart.archive,cart,Outbreak.archive)
  if not ok then return end
  local r=Binary.reader(archive.member(p.services.outbreak or 0))
  return {zone=r.u16(0),species=r.u16(2),form=r.u8(4),low=r.u8(5),high=r.u8(6)}
end

-- Only the ordinary table of a route gives way to it.
function Outbreak.roll(g,options)
  if options.method~=1 or not g.cart then return end
  local row=Outbreak.current(g.cart,g.player)
  if not row or row.zone~=g.field:zone(g.player.map).id or dice(0,999)>400 then return end
  return row.species,dice(row.low,row.high),row.form
end

-- Overlay 48 +0x998: Route 8 is frozen in winter, so its news waits.
function Outbreak.announced(cart,p)
  local row=Outbreak.current(cart,p)
  if row and not (row.zone==345 and p.season==4) then return row.zone end
end

return Outbreak
