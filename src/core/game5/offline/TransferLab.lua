-- Poké Transfer, overlay 21 command 0x1c0. Banks 71 and 72 are the texts of the
-- two consoles; this one plays both parts.
local Input=require("src.core.Input")
local Postgame=require("src.core.game5.script.Postgame")
local Services=require("src.core.game5.menu.Services")
local Slingshot=require("src.core.game5.offline.Slingshot")
local Strings=require("src.core.Strings")
local Transfer=require("src.core.game5.offline.Transfer")
local TransferArt=require("src.core.game5.offline.TransferArt")
local Lab={}
local bank=71
local highScore=120

local function words(g,id) return (g.text:get(bank,id):gsub("{.-}","")) end
local function title(g) return g.text:get(89,60) end

-- ------- the catching game

local Play={quiet=true}
function Play.press(g,key) if key=="b" then return g:resume("quit") end end
function Play.release() end
function Play.tap(g,x,y)
  local s=g.service
  if not g.dualScreen and x<64 and y>=168 and not s.play.finished then return g:resume("quit") end
  s.pointer=s.play:pull(x,y,not g.dualScreen)
end
function Play.drag(g,x,y) if g.service.pointer then g.service.play:drag(x,y) end end
function Play.lift(g)
  if g.service.pointer then g.service.play:release() g.service.pointer=nil end
end

function Play.update(g,dt)
  local s=g.service
  local p=s.play
  s.sound:update(dt)
  if not s.pointer then
    if not p.grip and Input:wasPressed("a") and p:pull(128,70) then p:drag(128,115) s.pad=true end
    if s.pad and p.grip then
      if not Input:isDown("a") then p:release() s.pad=nil
      else
        local dx=(Input:isDown("left") and 1 or 0)-(Input:isDown("right") and 1 or 0)
        local dy=(Input:isDown("up") and 1 or 0)-(Input:isDown("down") and 1 or 0)
        p:drag(p.grip.x+dx*dt*60,p.grip.y+dy*dt*60)
      end
    end
  end
  s.ticks=s.ticks+dt*60
  while s.ticks>=1 do
    p:step()
    s.ticks=s.ticks-1
  end
  if p.finished and p.tick-p.finished>=75 then return g:resume("done") end
end

function Play.upper(g) g.service.art:render(g.service.play,1) end
function Play.draw(g)
  local s=g.service
  if g.dualScreen then s.art:render(s.play,2) else s.art:single(s.play) end
end
Lab.Play=Play

local function catch(g,rows)
  local art=TransferArt.new(g)
  local sound=art:audio()
  local play=Slingshot.new(rows,love.math.random,function(id) sound:effect(id) end)
  g.audio:pause(true)
  sound:play(1000)
  local ran,over=pcall(function()
    while true do
      local how=Services.open(g,Play,{art=art,sound=sound,play=play,ticks=0})
      if how=="done" then return play end
      play.grip=nil
      sound:pause(true)
      if g:ask(words(g,26)) then return end
      sound:pause(false)
    end
  end)
  sound:stop()
  g.audio:pause(false)
  if not ran then error(over,0) end
  return over
end

-- ------- who goes

local function adventure(g)
  local list=Transfer.sources()
  if #list==0 then return g:say(words(g,14)) end
  local at
  while true do
    local rows={}
    for i,one in ipairs(list) do rows[i]=one.game.."   "..(one.label or one.name) end
    at=Services.choose(g,title(g),rows,at)
    if not at then return end
    local from,why=Transfer.open(g,list[at])
    if from then return from end
    if why=="data" then g:say(Strings.get("Please re-import %s first."):format(list[at].game))
    else g:say(words(g,14)) end
  end
end

local refusals={["Eggs cannot be transferred."]=19,["Forget the HM move first."]=20}
local function refused(g,row)
  local id=refusals[row.reason] or row.id==172 and (row.stored.form or 0)>0 and 23 or 21
  g:say(words(g,id))
end

local function able(from)
  local count=0
  for _,box in ipairs(from.boxes) do
    for _,row in ipairs(box.rows) do if not row.reason then count=count+1 end end
  end
  return count
end

local function name(g,row) return g.battle:label(row.mon.egg and row.mon or {id=row.id,nickname=row.nickname}) end

local function choose(g,from)
  local picked,order={},{}
  local function toggle(row)
    if row.reason then return refused(g,row) end
    if order[row] then
      table.remove(picked,order[row])
      order={}
      for i,one in ipairs(picked) do order[one]=i end
    elseif #picked<Transfer.size then
      picked[#picked+1]=row
      order[row]=#picked
    end
  end
  local function heading() return ("%s   %d / %d"):format(title(g),#picked,Transfer.size) end
  local at
  while true do
    local rows={}
    for i,box in ipairs(from.boxes) do rows[i]=box.name.."   "..#box.rows end
    at=Services.choose(g,heading(),rows,at)
    if not at then
      if g:ask(words(g,26)) then return end
      at=1
    else
      local one
      repeat
        local names={}
        for i,row in ipairs(from.boxes[at].rows) do
          names[i]=(order[row] and order[row]..". " or "")..name(g,row).."   Lv. "..row.level
        end
        one=Services.choose(g,heading(),names,one)
        if one then toggle(from.boxes[at].rows[one]) end
        if #picked==Transfer.size and one then
          local held=false
          for _,row in ipairs(picked) do held=held or row.held end
          if g:ask(words(g,22)) and (not held or g:ask(words(g,24))) then
            g:say(words(g,28))
            return picked
          end
          toggle(picked[#picked])
        end
      until not one
    end
  end
end

-- ------- command 0x1c0

local function names(g,rows)
  local out={}
  for i,row in ipairs(rows) do out[i]=name(g,row) end
  return table.concat(out,", ")
end

-- Answers what member 878 tells apart: 0 and 1 with a catch, 2 without one, 4
-- for a player who changed their mind. The second value is the score.
local function run(g,write)
  local ok,why=pcall(g.cart.archive,g.cart,"a/1/4/2")
  if not ok then
    g:say((tostring(why):gsub("^.-:%d+: ","")))
    return 4,0
  end
  if Transfer.space(g.player)<Transfer.size then g:say(words(g,7)) return 4,0 end
  local from=adventure(g)
  if not from then return 4,0 end
  if able(from)<Transfer.size then g:say(words(g,8)) return 4,0 end
  local rows=choose(g,from)
  if not rows then return 4,0 end
  local play=catch(g,rows)
  if not play then return 4,0 end
  if #play.caught==0 then return 2,play.score end
  g:say(Strings.get("%s will leave %s for good."):format(names(g,play.caught),from.source.game))
  if not g:ask(words(g,12),true) then
    g:say(words(g,13))
    return 4,0
  end
  local best=Postgame.records and Postgame.records(g.player)[highScore] or 0
  if play.score>best then Postgame.record(g.player,highScore,play.score-best) end
  local saved,trouble=Transfer.commit(g,from,play.caught,write)
  if trouble=="twice" then g:say(Strings.get("Neither game could be saved. Please save before you quit.")) end
  if not saved then
    g:say(words(g,trouble=="space" and 7 or (trouble=="write" or trouble=="twice") and 11 or trouble=="changed" and 9 or 21))
    g:say(words(g,13))
    return 4,0
  end
  return #play.caught==Transfer.size and 1 or 0,play.score
end

function Lab.run(g,write)
  local speaker=g.speaker
  g.speaker="system"
  local result,score=run(g,write)
  g.speaker=speaker
  return result,score
end

return Lab
