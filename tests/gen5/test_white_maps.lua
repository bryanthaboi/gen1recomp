-- pokeblack/asm/overlay_010_02155160.s:10689
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("White map replacements")
local Version=require("src.core.GameVersion")
local Binary=require("src.import.gen5.Binary")
local ran=false

local function check(version,path)
  if not path or path=="" then return end
  ran=true
  Version.set(version)
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"),version)
  file:close()
  local g=require("src.core.Game5").new(version)
  g:init(cart,{})
  local field,white=g.field,version=="white"
  local h=field.headers
  local function raw(id,cx,cy)
    local r=Binary.reader(cart:member("a/0/0/9",id))
    return r.u32(8+4*(cy*r.u16(4)+cx)),r.u16(4),r.u16(6)
  end
  local function cells(zone,season)
    local p,out={map="zone:"..zone,season=season,vars={}},{}
    local _,w,ht=raw(h.u16(zone*48+4),0,0)
    for cy=0,ht-1 do
      for cx=0,w-1 do
        local index,owner=field:cell(p,cx,cy)
        if owner==zone then out[#out+1]=index end
      end
    end
    table.sort(out)
    return out
  end
  local function whole(id)
    local _,w,ht=raw(id,0,0)
    local out={}
    for cy=0,ht-1 do
      for cx=0,w-1 do
        local index=raw(id,cx,cy)
        if index~=0xffffffff then out[#out+1]=index end
      end
    end
    table.sort(out)
    return out
  end
  for season=1,4 do
    T.same(cells(120,season),white and {200,201,202,203} or {74,75,76,77},version.." Opelucid City, season "..season)
    T.same(cells(107,season),white and {215,216,217,218} or {56,57,58,59},version.." Mistralton City, season "..season)
    T.same(cells(105,season),whole(white and 213+season or 60),version.." Driftveil room, season "..season)
    for _,zone in ipairs({123,125,127,129,134}) do
      T.same(cells(zone,season),whole(white and 67 or 68),version.." Opelucid house "..zone)
    end
    for _,zone in ipairs({124,126,128,130,135}) do
      T.same(cells(zone,season),whole(white and 160 or 161),version.." Opelucid room "..zone)
    end
  end
  for _,id in ipairs({120,107,105,123,124,125,126,127,128,129,130,134,135}) do
    local z=field:zone("zone:"..id)
    local p={map="zone:"..id,season=1,vars={},stage=5}
    for i=0,z.warpCount-1 do
      local w=z.warps[i]
      local open=false
      for _,d in ipairs({{0,0},{0,1},{0,-1},{1,0},{-1,0}}) do
        local x,y=w.x+d[1],w.y+d[2]
        local block=field:block((field:cell(p,math.floor(x/32),math.floor(y/32))))
        if block and block.grid and x>=0 and y>=0 then
          local at=block.grid+((y%32)*block.width+x%32)*8
          if block.r.u16(at+6)%2==0 then open=true end
        end
      end
      T.check(open,version.." zone "..id.." warp "..i.." can be reached")
    end
  end
  local function has(zone,season,vars,want,label)
    local p={map=field:mapName(zone),season=season,vars=vars or {},stage=5}
    local seen={}
    for cy=0,31 do for cx=0,31 do
      local index=field:cell(p,cx,cy)
      if index then seen[index]=true end
    end end
    for _,id in ipairs(want) do T.check(seen[id],version.." "..label.." shows "..id) end
    return seen
  end
  local blocks={{273,274},{275,276},{277,278}}
  T.check(has(317,1,nil,{3,4},"spring Route 1")[273]==nil,version.." spring Route 1 has no summer blocks")
  for season=2,4 do
    T.check(not has(317,season,nil,blocks[season-1],"Route 1, season "..season)[3],version.." Route 1 changes")
  end
  T.same(cells(346,4),whole(253),version.." winter Moor of Icirrus")
  T.same(cells(346,3),whole(183),version.." autumn Moor of Icirrus")
  T.same(cells(199,4),whole(193),version.." winter Twist Mountain")
  for option,row in pairs({[0]={17,52,181,0x4031,0x1220},[5]={165,22,77,0x4036,0x1227},
      [6]={391,40,242,0x4037,0x830},[7]={385,237,238,0x4038,0x408}}) do
    local zone,off,on,var,value=unpack(row)
    local name=field:mapName(zone)
    local p={map=name,season=1,vars={[var]=0},stage=5}
    local function shown()
      local out={}
      local _,w,ht=raw(off,0,0)
      for cy=0,ht-1 do for cx=0,w-1 do out[#out+1]=field:cell(p,cx,cy) end end
      table.sort(out)
      return out
    end
    local commands=require("src.core.game5.script.Commands")
    local function set(state)
      local at={option,state,1}
      commands[0xda]({g={player=p},value=function() return table.remove(at,1) end,
        write=function(_,id,v) p.vars[id]=v end})
    end
    T.same(shown(),whole(off),version.." zone "..zone.." before the event")
    set(1)
    T.eq(p.vars[var],value,version.." zone "..zone.." variable")
    T.same(shown(),whole(on),version.." zone "..zone.." after the event")
    p.vars[var]=nil
    T.same(shown(),whole(on),version.." zone "..zone.." from an older save")
    set(0)
    T.same(shown(),whole(off),version.." zone "..zone.." switched back")
  end
  local view=has(293,1,{[0x4033]=0x206},{200,201,202,203},"Opelucid view with its switch")
  T.check(not view[74],version.." Opelucid view changes")
  T.eq(field.lastError,nil,version.." maps load")
end

check("black",os.getenv("BLACK_ROM"))
check("white",os.getenv("WHITE_ROM"))
if not ran then print("[skip] White map replacements (set BLACK_ROM or WHITE_ROM)") return end
T.finish()
