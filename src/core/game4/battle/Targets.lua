-- Whom a move is for in a double battle. The page comes up for every move,
-- even if there is nothing to choose, and shows who it reaches (battle_input.c).
-- battle.cursor is the place it is on: 1 and 3 are the player's side, 4 and 2
-- the other one, left and right. 5 is Cancel.
local Widgets = require("src.core.game4.battle.Widgets")
local Targets = {}
local bg = "a/0/0/7"
local CANCEL = 5

local regions = {{0,88,120,56},{136,8,120,72},{136,88,120,56},{0,8,120,72},{8,152,240,40}}
local seats = {{1,1},{2,1},{1,2},{2,2}} -- side and slot
local grid = {{4,2},{1,3},{CANCEL,CANCEL}}

-- BattleInput_GetTargetSelectionType, by the RANGE_* of the move, for the
-- first and the second place of the player's side. lit are the places it
-- reaches. With whole there is only one choice, all of them together.
local kinds = {[0]={8,9},[1]={4,6},[2]={4,6},[16]={4,6},[4]={1,1},[128]={1,1},[8]={2,7},[256]={6,4},[64]={3,3},
  [512]={10,10},[32]={5,5},[1024]={11,11}}
local lit = {{2,4},{2,3,4},{1,2,3,4},{1},{1,3},{3},{1,2,4},{2,3,4},{1,2,4},{1,3},{2,4}}
local whole = {[1]=true,[2]=true,[3]=true,[5]=true,[7]=true}

function Targets.at(battle,place)
  local seat = seats[place]
  local mon = seat and battle:monAt(seat[1],seat[2])
  return mon and mon.hp>0 and mon or nil
end

local function reaches(battle,place)
  for _,other in ipairs(lit[battle.aiming]) do if other==place then return true end end
  return false
end
-- Whoever can be chosen there.
local function choice(battle,place) return reaches(battle,place) and Targets.at(battle,place) or nil end

-- Every place that can be chosen. One less is the number of the battler.
function Targets.choices(battle)
  local list = {}
  for place=1,4 do if choice(battle,place) then list[#list+1]=place end end
  return list
end

-- The first place of a list that has somebody.
local function first(battle,list)
  for _,place in ipairs(list) do if choice(battle,place) then return place end end
end

-- Opens the page. Returns false for a move that goes on without it.
function Targets.open(battle,move)
  if not battle.double then return false end
  local range,mon = move.target or 0,battle.ally
  if move.effect==109 and mon.primary~=7 and mon.secondary~=7 then range=16 end -- Curse without a Ghost
  if range==256 and not Targets.at(battle,battle.commandSlot==2 and 1 or 3) then return false end
  battle.aiming = (kinds[range] or kinds[0])[battle.commandSlot==2 and 2 or 1]
  battle.pendingMove,battle.menu = move,"target"
  -- The place chosen last time, if it was for a move like this one. Whoever
  -- comes in has no last time.
  local last = mon.volatile.aimed
  Targets.point(battle,whole[battle.aiming] and (first(battle,{1,2,3,4}) or lit[battle.aiming][1])
    or last and last.kind==battle.aiming and last.place or first(battle,{4,2,1}) or 3)
  return true
end

-- Puts the cursor on a place.
function Targets.point(battle,place)
  battle.cursor,battle.column = place,(place==4 or place==1) and 1 or 2
end

function Targets.press(battle,dir)
  if whole[battle.aiming] then
    if dir=="down" then battle.cursor=CANCEL
    elseif dir=="up" and battle.cursor==CANCEL then battle.cursor=first(battle,{1,2,3,4}) or lit[battle.aiming][1] end
    return
  end
  local function free(x,y) return y==3 or reaches(battle,grid[y][x]) end
  local x,y = battle.column,3
  for row=1,2 do if grid[row][x]==battle.cursor then y=row end end
  if dir=="left" or dir=="right" then
    local other = dir=="left" and 1 or 2
    if y<3 and free(other,y) then x=other end
  else
    local step = dir=="up" and -1 or 1
    local to = y+step
    while grid[to] and not free(x,to) do to=to+step end
    if grid[to] then y=to end
  end
  battle.column,battle.cursor = x,grid[y][x]
end

-- The one the cursor is on, or true for Cancel. Nothing for an empty place.
function Targets.chosen(battle)
  if battle.cursor==CANCEL then return true end
  local mon = choice(battle,battle.cursor)
  if mon then battle.ally.volatile.aimed={kind=battle.aiming,place=battle.cursor} end
  return mon
end

function Targets.hit(battle,x,y)
  local place = Widgets.hit(regions,x,y)
  return place and (place==CANCEL or choice(battle,place)) and place or nil
end

-- ------- drawing

-- Where the button of each place is on the screen, what turns its tiles into
-- those of an empty one, and its palette.
local tiles = {{0,11,15,7,0x238,6},{17,1,15,9,0x235,12},{17,11,15,7,0x232,13},{0,1,15,9,0x23B,5}}
local names = {{60,116,4},{196,32,1},{196,116,4},{60,32,1}}
-- Lines between places that are hit together: the two places, and tiles.
local LINK = 676
local links = {{1,3,15,12,2,5},{1,4,2,10,11,1},{2,3,19,10,11,1},{2,4,15,3,2,5}}

local function screens(battle,ui)
  local buttons,back = Widgets.map(battle.cart,bg,38),Widgets.map(battle.cart,bg,42)
  local palette = ui.palette
  if whole[battle.aiming] then
    for _,l in ipairs(links) do
      if reaches(battle,l[1]) and reaches(battle,l[2]) then back:fill(LINK,l[3],l[4],l[5],l[6]) end
    end
  end
  for place,t in ipairs(tiles) do
    if not reaches(battle,place) then
      buttons:copy(38,t[1],t[2],t[3],t[4],t[1],t[2],nil,t[5])
      back:fill(767,t[1],t[2],t[3],t[4])
      local at,from = 40+t[6]*32,40+14*32
      palette = palette:sub(1,at)..palette:sub(from+1,from+32)..palette:sub(at+33)
    end
  end
  return {buttons=buttons:render(28,palette),back=back:render(28,palette)}
end

-- The frame around all of them has five corners when one place is left out.
local corners = {{0,8,255,80},[3]={0,8,255,144},[5]={0,88,255,144}}
local function frame(battle,ui)
  local kind,r = battle.aiming,corners[battle.aiming]
  if battle.cursor==CANCEL or not whole[kind] then
    return ui:cursor(regions[battle.cursor],battle.time,true)
  elseif r then return ui:cursor({r[1],r[2],r[3]-r[1],r[4]-r[2]},battle.time,true) end
  local bent = kind==2 and {{0,80,1,-1},{255,144,-1,-1},{136,144,1,-1}} or {{0,144,1,-1},{255,80,-1,-1},{120,144,-1,-1}}
  ui:corners({{0,8,1,1},{255,8,-1,1},bent[1],bent[2],bent[3]},battle.time)
end

function Targets.draw(g,battle,ui,label)
  ui.targets = ui.targets or {}
  local page = ui.targets[battle.aiming] or screens(battle,ui)
  ui.targets[battle.aiming] = page
  -- Blended like the shadows behind the commands (see View).
  g.push("all")
  g.setColor(1,1,1,.25)
  g.draw(page.back)
  g.setBlendMode("add")
  g.draw(page.back)
  g.pop()
  g.draw(page.buttons)
  for place,at in ipairs(names) do
    local mon = choice(battle,place)
    if mon then
      local gender = Widgets.gender(mon)
      label(ui,962+(gender or 2),at[1],at[2],at[3],{ui:species(mon)})
      if place%2==0 then ui:icon(mon,at[1]-16,40,battle.time) end
    end
  end
  label(ui,930,128,175,10)
  if not battle.touch then frame(battle,ui) end
end

return Targets
