-- The party of a battle, overlay 198: the list, SHIFT, both pages about a Pokémon,
-- its moves, and the moves to restore or to forget.
local UiArt=require("src.core.game4.UiArt")
local DSArt=require("src.mods.DSArt")
local Gear=require("src.core.game5.battle.Gear")
local Progression=require("src.core.game5.Progression")
local PartyIcon=require("src.core.game5.battle.PartyIcon")
local Press=require("src.core.game5.battle.Press")
local BattleParty={}
local floor,max=math.floor,math.max
local art="a/1/0/0"
local white={1,1,1}
local ink,shade={29/31,29/31,29/31},{16/31,16/31,16/31}
local male,maleShade={14/31,18/31,1},{0,0,26/31}
local female,femaleShade={1,14/31,14/31},{24/31,0,0}

-- Overlay 198 0x022122f8: the middle and size of each cursor, the places up, down,
-- left and right of it, and the area to touch.
local function spot(x,y,w,h,up,down,left,right,l,t,r,b)
  return {x=x,y=y,w=w,h=h,up=up,down=down,left=left,right=right,area={l,t,r,b}}
end
local pages={
  party={spot(64,24,140,56,7,3,7,2,0,0,127,47),spot(192,32,140,56,5,4,1,3,128,8,255,55),
    spot(64,72,140,56,1,5,2,4,0,48,127,95),spot(192,80,140,56,2,6,3,5,128,56,255,103),
    spot(64,120,140,56,3,2,4,6,0,96,127,143),spot(192,128,140,56,4,7,5,7,128,104,255,151),
    spot(236,172,52,48,6,1,6,1,216,152,255,191)},
  menu={spot(128,82,164,116,1,2,1,1,52,24,203,131),spot(52,172,116,48,1,2,2,3,0,152,103,191),
    spot(156,172,116,48,1,3,2,4,104,152,207,191),spot(236,172,52,48,1,4,3,4,216,152,255,191)},
  summary={spot(20,172,52,48,1,1,1,2,0,152,39,191),spot(60,172,52,48,2,2,1,3,40,152,79,191),
    spot(148,172,116,48,3,3,2,4,96,152,199,191),spot(236,172,52,48,4,4,3,4,216,152,255,191)},
  moves={spot(64,72,140,56,1,3,1,2,0,48,127,95),spot(192,72,140,56,2,4,1,2,128,48,255,95),
    spot(64,120,140,56,1,5,3,4,0,96,127,143),spot(192,120,140,56,2,8,3,4,128,96,255,143),
    spot(20,172,52,48,3,5,5,6,0,152,39,191),spot(60,172,52,48,3,6,5,7,40,152,79,191),
    spot(148,172,116,48,4,7,6,8,96,152,199,191),spot(236,172,52,48,4,8,7,8,216,152,255,191)},
  move={spot(108,160,52,32,1,3,1,2,88,152,127,167),spot(148,160,52,32,2,4,1,5,128,152,167,167),
    spot(108,176,52,32,1,3,3,4,88,168,127,183),spot(148,176,52,32,2,4,3,5,128,168,167,183),
    spot(236,172,52,48,5,5,4,5,216,152,255,191)},
  restore={spot(64,72,140,56,1,3,1,2,0,48,127,95),spot(192,72,140,56,2,4,1,2,128,48,255,95),
    spot(64,120,140,56,1,5,3,4,0,96,127,143),spot(192,120,140,56,2,5,3,4,128,96,255,143),
    spot(236,172,52,48,4,5,5,5,216,152,255,191)},
  learn={spot(64,72,140,56,1,3,1,2,0,48,127,95),spot(192,72,140,56,2,4,1,2,128,48,255,95),
    spot(64,120,140,56,1,5,3,4,0,96,127,143),spot(192,120,140,56,2,6,3,4,128,96,255,143),
    spot(128,168,140,56,3,5,5,6,64,144,191,191),spot(236,172,52,48,4,6,5,6,216,152,255,191)},
  forget={spot(104,172,220,48,1,1,1,2,0,152,207,191),spot(236,172,52,48,2,2,1,2,216,152,255,191)},
}
-- Overlay 198 0x022121d4: the background of each page.
local screens={party=0,menu=14,summary=4,moves=2,move=6,restore=8,learn=10,forget=12}

local function sound(b,id) if b.audio then b.audio:effect(id) end end

-- Numbers above 6 stand for the partner's team.
local function member(b,index)
  if not index then return end
  if index>6 then return b.allyTrainer.party[index-6] end
  return b.p.party[index]
end

-- Two teams of three stand side by side.
local function paired(b) return b.allyTrainer and #b.p.party<=3 end

-- Pokémon in battle come first in the list.
local function arrange(b)
  local party=b.p.party
  if paired(b) then
    local order={}
    for i=1,3 do
      order[2*i-1]=party[i] and i or nil
      order[2*i]=b.allyTrainer.party[i] and 6+i or nil
    end
    return order
  end
  if not b.order or #b.order~=#party then
    b.order={}
    for i=1,#party do b.order[i]=i end
  end
  local place=0
  for _,mon in ipairs(b.allies or {b.hero}) do
    for i,member in ipairs(party) do
      if member==mon then
        place=place+1
        for k,at in ipairs(b.order) do
          if at==i then b.order[place],b.order[k]=b.order[k],b.order[place] end
        end
      end
    end
  end
  return b.order
end

local function slotOf(s,index)
  for k=1,6 do if s.order[k]==index then return k end end
end

function BattleParty.owns(mode) return mode=="party" or mode=="learn" or mode=="restore" end

function BattleParty.open(b,mode)
  local s={page=mode,order=arrange(b),kind=b.targeting and "item" or b.mustPick and "forced" or "switch"}
  b.roster=s
  if mode~="party" then
    for i,mon in ipairs(b.p.party) do if mon==b.learning then s.index=i end end
  end
  s.line,b.notice=b.notice,nil
  return s
end

local function state(b)
  local s=b.roster
  if not s or not s.page then s=BattleParty.open(b,b.mode) end
  return s
end

local function fighting(b,mon)
  for _,ally in ipairs(b.allies or {b.hero}) do if ally==mon then return true end end
  return false
end

-- Why a Pokémon can't be sent out, overlay 198 0x02210da8.
function BattleParty.refused(b,index)
  local mon=member(b,index)
  if index>6 then return b:msg(18,90,(b:owner(b.allyTrainer))) end
  if mon.hp==0 and not mon.egg then return b:msg(18,87,b:label(mon)) end
  if fighting(b,mon) then return b:msg(18,86,b:label(mon)) end
  if mon.egg then return b:msg(18,89) end
  if b.reserved and b.reserved[mon] then return b:msg(18,103,b:label(mon)) end
  if b.stuck then return b:msg(18,88,b:label(b.stuck)) end
end

local function shown(b,s) return b.learning or member(b,s.index) end

local function moveAt(b,s,i)
  if i==5 then return b.candidate and {id=b.candidate.id,pp=b.candidate.pp} end
  local mon=shown(b,s)
  return mon.moves[i]
end

local function usable(b,s,i)
  if s.page=="party" then return i==7 and s.kind~="forced" or s.order[i]~=nil end
  if s.page=="menu" then return i==1 or i==4 or not shown(b,s).egg end
  if s.page=="moves" or s.page=="restore" then return i>4 or moveAt(b,s,i)~=nil end
  if s.page=="move" then return i==5 or moveAt(b,s,i)~=nil end
  return true
end

local function at(b,s)
  if s.page=="party" then return s.leaving and 7 or slotOf(s,b.cursor) or 1 end
  if s.page=="learn" or s.page=="restore" then return s.leaving and #pages[s.page] or b.cursor end
  return s.cursor
end

local function put(b,s,i)
  if s.page=="party" then
    s.leaving=i==7
    if i<7 then b.cursor=s.order[i] end
  elseif s.page=="learn" or s.page=="restore" then
    s.leaving=i==#pages[s.page]
    if not s.leaving then b.cursor=i end
  else s.cursor=i end
end

local function turn(s,page,cursor) s.page,s.cursor,s.leaving=page,cursor,nil end

-- The Pokémon before or after this one.
local function browse(b,s,step)
  local k=slotOf(s,s.index)
  for _=1,6 do
    k=(k-1+step)%6+1
    local i=s.order[k]
    if i==s.index then return end
    if i and not member(b,i).egg then
      sound(b,0x54d)
      s.index,b.cursor=i,i
      return
    end
  end
end

local function back(b,s)
  if s.page=="party" and s.kind=="forced" then return end
  Press.start(b,"roster",#pages[s.page])
  sound(b,0x552)
  if s.page=="party" or s.page=="learn" or s.page=="restore" then return b:advance(nil) end
  if s.page=="menu" then turn(s,"party")
  elseif s.page=="move" then turn(s,"moves",s.move)
  elseif s.page=="forget" then turn(s,"learn") b.cursor=s.move
  else turn(s,"menu",s.page=="summary" and 2 or 3) end
end

local function choose(b,s)
  local i=at(b,s)
  if i==#pages[s.page] or not usable(b,s,i) then return back(b,s) end
  Press.start(b,"roster",i)
  if s.page=="party" then
    sound(b,0x54d)
    if s.kind=="item" then
      local line=b.cursor>6 and BattleParty.refused(b,b.cursor) or b.targeting(b.cursor)
      if line then s.line=line return end
      return b:advance(b.cursor)
    end
    s.index=b.cursor
    return turn(s,"menu",1)
  elseif s.page=="menu" then
    sound(b,0x54d)
    if i==1 then
      local line=BattleParty.refused(b,s.index)
      if line then s.line=line return end
      return b:advance(s.index)
    end
    return turn(s,i==2 and "summary" or "moves",i==2 and 3 or 1)
  elseif s.page=="summary" then
    if i<3 then return browse(b,s,i==1 and -1 or 1) end
    sound(b,0x54d)
    return turn(s,"moves",7)
  elseif s.page=="moves" then
    if i==5 or i==6 then return browse(b,s,i==5 and -1 or 1) end
    sound(b,0x54d)
    if i==7 then return turn(s,"summary",3) end
    s.move=i
    return turn(s,"move",i)
  elseif s.page=="move" then
    sound(b,0x54d)
    s.move=i
  elseif s.page=="restore" then
    sound(b,0x54d)
    local line=b.targeting and b.targeting(s.index,i)
    if line then s.line=line return end
    b:advance(i)
  elseif s.page=="learn" then
    sound(b,0x54d)
    s.move=i
    turn(s,"forget",1)
  else
    sound(b,0x54d)
    if s.move==5 then return b:advance(nil) end
    if Progression.hidden(b.data,moveAt(b,s,s.move).id) then s.line=b:msg(18,70) return end
    b:advance(s.move)
  end
end

function BattleParty.press(b,key,linear)
  local s=state(b)
  if s.line then
    if key=="a" or key=="b" then s.line=nil end
    return
  end
  if key=="a" then return choose(b,s) elseif key=="b" then return back(b,s) end
  if key~="up" and key~="down" and key~="left" and key~="right" then return end
  local spots,i=pages[s.page],at(b,s)
  if linear and s.page=="party" and (key=="up" or key=="down") then
    b.cursor=(b.cursor-1+(key=="up" and -1 or 1))%b.count+1
    return sound(b,0x548)
  end
  local to=i
  for _=1,#spots do
    to=spots[to][key]
    if usable(b,s,to) then break end
  end
  if to~=i and usable(b,s,to) then
    sound(b,0x548)
    put(b,s,to)
  end
end

function BattleParty.tap(b,x,y)
  local s=state(b)
  if s.line then s.line=nil return end
  for i,entry in ipairs(pages[s.page]) do
    local r=entry.area
    if x>=r[1] and x<=r[3] and y>=r[2] and y<=r[4] and usable(b,s,i) then
      put(b,s,i)
      return choose(b,s)
    end
  end
end

-- ------- drawing

local typeBank={[0]=0,0,1,1,0,0,2,1,0,0,1,2,0,1,1,2,0}
-- ARM9 0x020276c4

local function load(controls)
  if controls.roster then return controls.roster end
  local cart=controls.cart
  local a={back={},digits=require("src.core.game5.Font").new(cart,3),
    frame=UiArt.tiles(cart,"a/0/0/5",9,3,3,3)}
  local function sheet(id,bank,rows) return UiArt.screen(cart,art,18,id,19,{bank=bank,width=256,height=8*rows}) end
  a.plates,a.fainted,a.partner=sheet(16,0,61),sheet(16,-7,6),sheet(16,-5,6)
  a.tiles=sheet(17,0,63)
  a.gauge=UiArt.tiles(cart,art,18,19,9,1,{first=22,palette=4})
  function a.screen(id)
    a.back[id]=a.back[id] or UiArt.screen(cart,art,18,id,19,{opaque=true})
    return a.back[id]
  end
  PartyIcon.load(cart,a)
  controls.roster=a
  return a
end

local function kind(a,id,x,y) a.cell(34+id,33,59,0,x,y,typeBank[id]) end
local function category(a,id,x,y) a.cell(56+id,33,59,0,x,y,id==2 and 1 or 0) end

local function draw(font,line,x,y,color,shadow)
  font:draw(line,floor(x),y,{color=color or ink,shadow=shadow or shade,spacing=16})
end
local function middle(font,line,x,w,y) draw(font,line,x+floor((w-font:width(line))/2),y) end
local function right(font,line,x,y) draw(font,line,x-font:width(line),y) end

local function gender(b,font,mon,x,y)
  if mon.egg or mon.gender~=0 and mon.gender~=1 then return end
  local girl=mon.gender==1
  draw(font,b:msg(18,girl and 23 or 22),x,y,girl and female or male,girl and femaleShade or maleShade)
end

-- Overlay 198 0x0220c2f8
local hpColors={{{12/31,1,12/31},{3/31,24/31,4/31}},{{1,27/31,0},{29/31,21/31,0}},{{1,15/31,12/31},{21/31,7/31,7/31}}}
local function health(mon,x,y)
  local g=love.graphics
  local part=mon.hp/mon.maxHp
  local n=mon.hp>0 and max(1,floor(48*part)) or 0
  for row,color in ipairs(hpColors[part>0.5 and 1 or part>0.2 and 2 or 3]) do
    g.setColor(color)
    g.rectangle("fill",x,y+2+row,n,1)
  end
  g.setColor(white)
end

local function points(font,b,mon,x,y)
  local slash=b:msg(18,12)
  local w=font:width(slash)
  local left=x-floor(w/2)
  draw(font,slash,left,y)
  right(font,b:msg(18,13,mon.hp),left,y)
  draw(font,b:msg(18,13,mon.maxHp),left+w,y)
end

-- Overlay 198 0x0220f158: the less HP, the slower.
local function plate(controls,a,b,s,slot)
  local x,y=(slot-1)%2*128,(slot-1)%2*8+floor((slot-1)/2)*48
  local mon=member(b,s.order[slot])
  if not mon then return controls:drawPart(a.plates,0,144,128,48,x,y) end
  local font=controls.view.font
  local down=mon.hp==0 and not mon.egg
  local column=fighting(b,mon) and 0 or 128
  local whole=down and a.fainted or s.order[slot]>6 and a.partner or a.plates
  local from=s.pressed==slot and 48 or 0
  if mon.egg then
    controls:drawPart(a.plates,column,from,128,48,x,y)
    for row=2,3 do controls:drawPart(a.plates,column+40,from+8*row,8,8,x+48,y+8*row,72,8) end
  else controls:drawPart(whole,column,whole==a.plates and from or 0,128,48,x,y) end
  draw(font,b:label(mon),x+32,y+7)
  if mon.egg then return end
  gender(b,font,mon,x+120-font:width(b:msg(18,mon.gender==1 and 23 or 22)),y+7)
  points(a.digits,b,mon,x+92,y+32)
  if not PartyIcon.condition(mon) and DSArt.level(mon,"party") then draw(a.digits,b:msg(18,11,mon.level),x+8,y+32) end
end

local function leave(controls,a,s)
  controls:drawPart(a.plates,208,s.pressed==#pages[s.page] and 232 or 192,40,40,216,152)
end

local places={{16,16},{144,24},{16,64},{144,72},{16,112},{144,120}}
local function list(controls,a,b,s,time)
  for slot=1,6 do plate(controls,a,b,s,slot) end
  if s.kind~="forced" then leave(controls,a,s) end
  for slot,at in ipairs(places) do
    local mon=member(b,s.order[slot])
    if mon then
      PartyIcon.draw(controls,a,mon,at[1],at[2],time)
      local sick=PartyIcon.condition(mon)
      if sick then a.cell(12,11,13,sick,at[1]+12,at[2]+24) end
      if not mon.egg then
        -- The gauge's own cell has a black trough, so the fill goes on top.
        a.cell(2,0,5,0,at[1]+71,at[2]+12)
        health(mon,at[1]+48,at[2]+8)
      end
    end
  end
end

local function frame(controls,a,x,y,w,h,line)
  for row=0,h/8-1 do
    local sy=row==0 and 0 or row==h/8-1 and 16 or 8
    controls:drawPart(a.frame,0,sy,8,8,x,y+8*row)
    controls:drawPart(a.frame,8,sy,8,8,x+8,y+8*row,w-16,8)
    controls:drawPart(a.frame,16,sy,8,8,x+w-8,y+8*row)
  end
  controls.view.font:draw(line,x+8,y+8,{color={11/31,10/31,10/31},shadow={20/31,20/31,21/31},spacing=16})
end

local function button(controls,a,on,x,pressed)
  controls:drawPart(a.plates,on and 0 or 104,(pressed or not on) and 352 or 312,104,40,x,152)
end

local function heading(controls,a,b,mon,time)
  local font=controls.view.font
  draw(font,b:label(mon),40,8)
  gender(b,font,mon,112-font:width(b:msg(18,mon.gender==1 and 23 or 22)),8)
  PartyIcon.draw(controls,a,mon,24,12,time)
  local sick=PartyIcon.condition(mon)
  if sick then a.cell(12,11,13,sick,198,20) end
  local species=b.data:personal(mon.id,mon.form)
  kind(a,species.kind,130,16)
  if species.secondary~=species.kind then kind(a,species.secondary,164,16) end
end

local function browsing(controls,a,b,one,two)
  local n=paired(b) and 2 or 0
  for _,mon in ipairs(b.p.party) do if not mon.egg then n=n+1 end end
  local x=n>1 and 0 or 120
  controls:drawPart(a.plates,n>1 and one and 40 or x,392,40,40,0,152)
  controls:drawPart(a.plates,n>1 and two and 40 or x,432,40,40,40,152)
end

local function menu(controls,a,b,s,time)
  local font,mon=controls.view.font,shown(b,s)
  controls:drawPart(a.tiles,0,s.pressed==1 and 136 or 0,240,136,8,0)
  button(controls,a,not mon.egg,0,s.pressed==2)
  button(controls,a,not mon.egg,104,s.pressed==3)
  leave(controls,a,s)
  local name=b:label(mon)
  local sign=not mon.egg and (mon.gender==0 or mon.gender==1) and b:msg(18,mon.gender==1 and 23 or 22)
  local wide=font:width(name)
  local extra=sign and font:width(sign)+8 or 0
  local x=80+floor((96-wide-extra)/2)
  draw(font,name,x,39)
  if sign then gender(b,font,mon,x+wide+8,39) end
  local label=(s.index or 0)>6 and 29 or mon.hp==0 and not mon.egg and 26 or fighting(b,mon) and 27 or mon.egg and 21
    or b.reserved and b.reserved[mon] and 28 or 21
  middle(font,b:msg(18,label),88,80,101)
  if not mon.egg then
    middle(font,b:msg(18,24),8,88,165)
    middle(font,b:msg(18,25),112,88,165)
  end
  PartyIcon.draw(controls,a,mon,128,72,time)
end

local statRows={{42,2,72},{44,3,88},{46,5,104},{48,6,120},{50,4,136}}
local statLines={56,72,88,104,120}
local function summary(controls,a,b,s,time)
  local font,mon=controls.view.font,shown(b,s)
  browsing(controls,a,b,s.pressed==1,s.pressed==2)
  button(controls,a,true,96,s.pressed==3)
  leave(controls,a,s)
  heading(controls,a,b,mon,time)
  draw(font,b:msg(18,33),8,32)
  draw(font,b:msg(18,34,mon.level),40,32)
  draw(font,b:msg(18,35),8,48)
  local exp=b.data:personal(mon.id,mon.form).exp
  local low,high=exp[mon.level],exp[mon.level+1]
  right(font,b:msg(18,36,high and high-(mon.exp or low) or 0),152,48)
  draw(font,b:msg(18,38),168,32)
  local slash=b:msg(18,41)
  local w=font:width(slash)
  local left=192+floor((56-w)/2)
  draw(font,slash,left,32)
  right(font,b:msg(18,39,mon.hp),left,32)
  draw(font,b:msg(18,40,mon.maxHp),left+w,32)
  a.cell(2,0,5,0,223,52)
  health(mon,200,48)
  for i,row in ipairs(statRows) do
    draw(font,b:msg(18,row[1]),168,statLines[i])
    right(font,b:msg(18,row[1]+1,b.data:stat(mon,row[2])),248,statLines[i])
  end
  local ability=Gear.ability(b,mon)
  draw(font,b:msg(182,ability),8,72)
  draw(font,b.data.text:get(183,ability),16,88)
  local held=mon.item or 0
  draw(font,held==0 and b:msg(18,30) or b:msg(54,held),32,128)
  if held>0 then a.cell(65,66,67,held>=137 and held<=148 and 1 or 0,20,132) end
  local n=high and floor(64*((mon.exp or low)-low)/(high-low)) or 0
  for i=0,7 do
    local part=max(0,math.min(8,n-8*i))
    controls:drawPart(a.gauge,8*part,0,8,8,80+8*i,64)
  end
  middle(font,b:msg(18,25),104,88,165)
end

local function strength(b,move)
  local left=b:msg(18,54,move.pp)
  return left,b:msg(18,55,b.data:pp(move))
end

-- Overlay 198 0x0220c4dc and 0x0220d6dc
local function tiles(controls,a,b,s)
  local font=controls.view.font
  for i=1,s.page=="learn" and 5 or 4 do
    local x,y=8+128*((i-1)%2),48*floor((i-1)/2)+48
    if i==5 then x,y=72,144 end
    local move=moveAt(b,s,i)
    if move then
      local entry=b:move(move.id)
      middle(font,entry.name,x,112,y+7)
      draw(font,b:msg(18,53),x+40,y+24)
      local slash=b:msg(18,56)
      local now,most=strength(b,move)
      draw(font,slash,x+80,y+24)
      draw(font,most,x+80+font:width(slash),y+24)
      right(font,now,x+80,y+24)
      kind(a,entry.kind,x+18,y+32)
    end
  end
end

local function moves(controls,a,b,s,time)
  local mon=shown(b,s)
  for i=1,s.page=="learn" and 5 or 4 do
    local x,y=128*((i-1)%2),48*floor((i-1)/2)+48
    if i==5 then x,y=64,144 end
    local on=moveAt(b,s,i)
    controls:drawPart(a.tiles,on and s.pressed~=i and 0 or 128,on and 408 or 456,128,48,x,y)
  end
  if s.page=="moves" then
    browsing(controls,a,b,s.pressed==5,s.pressed==6)
    button(controls,a,true,96,s.pressed==7)
    middle(controls.view.font,b:msg(18,24),104,88,165)
  end
  leave(controls,a,s)
  heading(controls,a,b,mon,time)
  tiles(controls,a,b,s)
end

local function details(controls,a,b,s,time)
  local font,mon=controls.view.font,shown(b,s)
  local move=moveAt(b,s,s.move)
  local entry=b:move(move.id)
  if s.page=="move" then
    for i=1,4 do
      controls:drawPart(a.plates,i==s.move and 80 or i==s.pressed and 40 or 0,472,40,16,i%2==1 and 88 or 128,i<3 and 152 or 168)
    end
  else controls:drawPart(a.plates,0,s.pressed==1 and 232 or 192,208,40,0,152) end
  leave(controls,a,s)
  heading(controls,a,b,mon,time)
  draw(font,entry.name,32,32)
  draw(font,b:msg(18,20),160,32)
  local slash=b:msg(18,56)
  local now,most=strength(b,move)
  local w=font:width(slash)
  local left=184+floor((40-w)/2)
  draw(font,slash,left,32)
  right(font,now,left,32)
  draw(font,most,left+w,32)
  draw(font,b:msg(18,63),32,56)
  draw(font,b:msg(18,({[0]=65,64,66})[entry.category]),48,72)
  draw(font,b:msg(18,58),128,56)
  right(font,entry.power>1 and b:msg(18,59,entry.power) or b:msg(18,60),224,56)
  draw(font,b:msg(18,61),128,72)
  right(font,entry.accuracy>0 and entry.accuracy<=100 and b:msg(18,62,entry.accuracy) or b:msg(18,60),224,72)
  draw(font,b.data.text:get(202,move.id),8,96)
  kind(a,entry.kind,136,40)
  category(a,entry.category,24,80)
  if s.page=="forget" then middle(font,b:msg(18,s.move==5 and 69 or 68),56,96,165) end
end

function BattleParty.draw(controls,b,time)
  local g=love.graphics
  local s,a=state(b),load(controls)
  local page=s.page
  g.setColor(white)
  g.draw(a.screen(screens[page]),0,0)
  if page=="party" then list(controls,a,b,s,time)
  elseif page=="menu" then menu(controls,a,b,s,time)
  elseif page=="summary" then summary(controls,a,b,s,time)
  elseif page=="move" or page=="forget" then details(controls,a,b,s,time)
  else moves(controls,a,b,s,time) end
  g.setColor(white)
  if s.line then return frame(controls,a,8,144,232,48,s.line) end
  if page=="party" then frame(controls,a,8,160,192,32,b:msg(18,s.kind=="item" and 7 or s.kind=="forced" and 9 or 6))
  elseif page=="restore" then frame(controls,a,8,160,192,32,b:msg(18,104)) end
  local spots=pages[page][at(b,s)]
  if b.showCursor and spots then
    g.setColor(white)
    controls:cursor(spots.x-floor(spots.w/2)+6,spots.y-floor(spots.h/2)+4,spots.w-12,spots.h-8)
  end
end

return BattleParty
