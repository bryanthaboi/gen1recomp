-- Search is local to the open Pokédex. The save contains only earned
-- sightings and the upgrade flag, never the current filters or selection.
local Binary=require("src.import.gen5.Binary")
local Records=require("src.core.game5.menu.Records")
local Data=require("src.core.game5.battle.Data")
local bit=require("bit")
local Search={}

-- Bank 244 puts the default labels at species IDs, then lists additional
-- forms in species order starting at 651. This differs from sprite order.
local function catalogue(cart)
  local list,offset={},650
  for id=1,cart.maxSpecies do
    local r=Binary.reader(cart:member("a/0/1/6",id))
    local total=r.u8(32)
    list[id]={total=total,offset=offset,first=r.u16(28)}
    offset=offset+total-1
  end
  return list
end

local function read(cart,index)
  local r=Binary.reader(cart:member("a/0/1/6",index))
  return {primary=r.u8(6),secondary=r.u8(7),color=r.u8(33)%64,
    height=r.u16(36),weight=r.u16(38)}
end

function Search.open(g)
  local p=g.player
  if p.dexUpgrade~=true then return end
  local masks={}
  for _,seen in ipairs({p.seenForms or {},p.seenShinyForms or {}}) do
    for id,mask in pairs(seen) do masks[tonumber(id)]=bit.bor(masks[tonumber(id)] or 0,mask) end
  end
  -- Earlier saves know only species. A living record proves its own form,
  -- never the other forms or even the default one.
  local function add(mon)
    local f=Data.formIndex(mon.id,mon.form)
    masks[mon.id]=bit.bor(masks[mon.id] or 0,2^f)
  end
  for _,mon in ipairs(p.party) do add(mon) end
  for _,box in pairs(p.boxes or {}) do for _,mon in pairs(box) do add(mon) end end
  for _,entry in ipairs(p.services and p.services.care or {}) do add(entry.mon) end
  local entries={}
  local list=catalogue(g.cart)
  local caught=Records.caught(p)
  for _,id in ipairs(g.regional) do
    if p.seen[tostring(id)] then
      local species=list[id]
      local e={id=id,name=g.text:get(70,id),caught=caught[id],forms={},multiple=species.total>1}
      entries[id]=e
      for f=0,species.total-1 do
        if not e.multiple or bit.band(masks[id] or 0,2^f)~=0 then
          local index=f>0 and species.first>0 and species.first+f-1 or id
          local row=read(g.cart,index)
          row.id,row.form=id,f
          row.label=g.text:get(244,f==0 and id or species.offset+f)
          e.forms[#e.forms+1]=row
        end
      end
    end
  end
  g.dex={entries=entries,filters={0,0,0,0,0,0},row=1}
end

-- Two type criteria can match either order of the same observed form.
local function matches(f,row)
  local function has(n) return n==0 or n-1==row.primary or n-1==row.secondary end
  return has(f[3]) and has(f[4]) and (f[5]==0 or f[5]-1==row.color)
end

function Search.run(g)
  local s=g.dex
  local f=s.filters
  local results,keys,forms={},{},{}
  for _,id in ipairs(g.regional) do
    local e=s.entries[id]
    -- Weight and height are obtained details. Do not rank unknown values.
    if e and (e.caught or f[6]==0 and f[1]<2)
        and (f[2]==0 or e.name:sub(1,1):upper()==string.char(64+f[2])) then
      for i,row in ipairs(e.forms) do
        if matches(f,row) then forms[id]=i break end
      end
      -- A species-only sighting can still be found by name or number.
      if forms[id] or f[3]+f[4]+f[5]==0 and f[1]<2 then
        results[#results+1]=id
        local row=e.forms[forms[id]]
        if f[1]==1 then keys[id]=e.name:upper()
        elseif f[1]>=2 then
          local value=f[1]<4 and row.weight or row.height
          keys[id]=f[1]%2==0 and -value or value
        end
      end
    end
  end
  if f[1]>0 then
    table.sort(results,function(a,b)
      if keys[a]==keys[b] then return a<b end
      return keys[a]<keys[b]
    end)
  end
  if #results==0 then s.page="empty" return end
  s.results,s.matches,s.page=results,forms,nil
  g.cursor=1
end

local limits={6,27,18,18,11,2}
function Search.press(g,key)
  local s=g.dex
  if s.page=="empty" then
    if key=="a" or key=="b" or key=="select" then s.page="search" end
  elseif key=="b" then s.page=nil
  elseif key=="up" or key=="down" then s.row=(s.row+(key=="up" and -2 or 0))%7+1
  elseif key=="select" or key=="a" and s.row==7 then Search.run(g)
  elseif s.row<=6 and (key=="right" or key=="a" or key=="left") then
    local f,i=s.filters,s.row
    f[i]=(f[i]+(key=="left" and -1 or 1))%limits[i]
  end
end

local function value(g,i,n)
  if i==1 then return g.text:get(277,25+n) end
  if i==6 then return g.text:get(276,2+n) end
  if n==0 then return g.text:get(277,95) end
  if i==2 then return g.text:get(277,50+n) end
  if i==5 then return g.text:get(277,95+n) end
  return g.text:get(199,n-1)
end

function Search.draw(g,art)
  local s,lg=g.dex,love.graphics
  lg.draw(art.lower)
  lg.setColor(0,0,0,0.65)
  lg.rectangle("fill",0,0,256,192)
  lg.setColor(1,1,1,1)
  local style={color={1,1,1},shadow={0,0,0},align="center"}
  g.font:draw(g.text:get(277,g.national and 18 or 17),128,4,style)
  if s.page=="empty" then
    g.font:draw(g.text:get(277,10),128,79,style)
  else
    for i,label in ipairs({12,13,14,14,15,0}) do
      local name=label==0 and "RECORD" or g.text:get(277,label)
      if i==3 or i==4 then name=name.." "..(i-2) end
      local y=i*24
      g.font:draw(name,12,y+5,{color=style.color,shadow=style.shadow})
      art.actions:draw("<",88,y,32,s.row==i)
      art.actions:draw(">",224,y,32,s.row==i)
      g.font:draw(value(g,i,s.filters[i]),172,y+5,s.row==i and art.focus or style)
    end
    art.actions:draw(g.text:get(277,20),0,168,160,s.row==7)
  end
  art.actions:draw(g.text:get(9,66),168,168,88,false,true)
end

return Search
