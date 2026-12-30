-- queueScript on real US maps. The game's own field runs under it.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("[skip] Black mod scripts (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local DSHost=require("src.mods.DSHost")
local Lifecycle=require("src.core.game5.Lifecycle")
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
love.filesystem.write("mods/writer/manifest.json",[[{"id":"writer","name":"Scripts","version":"1.0",
  "api":3,"games":["black"],"entry":"main.lua"}]])
love.filesystem.write("mods/writer/main.lua",[[
  local mod=...
  local out=mod.exports
  out.world,out.seen,out.rows,out.supports=mod.world,{},{},mod.supports and function(...) return mod:supports(...) end
  for _,name in ipairs({"script.started","script.ended","pokemon.before_give","flag.changed"}) do
    mod.events:on(name,function(ev)
      table.insert(out.seen,name)
      out[name]=ev
      if out.edit and name=="pokemon.before_give" then out.edit(ev) end
    end)
  end
  mod.hooks:wrap("script.command",function(nextLink,ctx,verb,args)
    table.insert(out.rows,verb)
    if out.verb then return out.verb(nextLink,ctx,verb,args) end
    return nextLink(ctx,verb,args)
  end)
]])
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not g.mods then DSHost.start(g,"black") end
local out=assert(g.mods and g.mods.exports.writer)
local w=out.world
local p=g.player
p.stage,p.starter,p.name,p.season,p.townMap,p.gender=5,495,"Test",1,true,"boy"
p.party[1],p.party[2]=g.battle:mon(497,50,20),g.battle:mon(504,20,20)
p.money=1000
g:scene("field")
local here="ZONE_319"
g:place({map="zone:319",x=754,y=634,dir="up"})
Lifecycle.enter(g,true)
local function open(x,y)
  local kind=g.field:tile(p,x,y)
  return (kind=="floor" or kind=="grass") and not (x==p.x and y==p.y)
end
local sx,sy
for r=1,12 do for y=p.y-r,p.y+r do for x=p.x-r,p.x+r do
  local fits=true
  for i=0,3 do fits=fits and open(x,y+i) and open(x+1,y+i) end
  if fits and not sx then sx,sy=x,y end
end end end
T.check(sx,"open ground")

local pages={}
local function tick()
  if g.mode=="dialogue" or g.mode=="confirm" then
    local text=table.concat(g.page," ")
    if pages[#pages]~=text then pages[#pages+1]=text end
  end
  g:step(1/60)
end
local function press(key) g:keypressed(key) g:keyreleased(key) end
local function settle(key,limit)
  for _=1,limit or 9000 do
    if not g.script and g.mode=="field" then return true end
    if key and (g.mode=="dialogue" or g.mode=="confirm" or g.mode=="services") then press(key) end
    tick()
  end
end
local result
local function queue(rows)
  result={}
  pages,out.seen,out.rows={}, {}, {}
  local ok,why=w:queueScript(rows,{onDone=function(done,reason) result={done=done,why=reason,count=(result.count or 0)+1} end})
  if not ok then result.refused=why end
  return ok
end
local function run(rows,key)
  T.check(queue(rows),"queued: "..tostring(result.refused))
  T.check(settle(key or "z"),"the script ends")
  return result
end
local function finished(name) T.check(result.done==true and result.count==1,name..": "..tostring(result.why)) end
local function refused(why,rows)
  local before=p.money
  T.check(not queue(rows) and result.refused==why,why..": "..tostring(result.refused))
  T.check(p.money==before and not g.script and #out.seen==0,"nothing ran")
end

run({{"text","Hello {PLAYER}, {WHO}",{WHO="friend"}},{"give_money",50},{"check_money",1050},
  {"jump_if_false","end"},{"set_field","mod:step",3},{"check_flag","mod:step"},{"set_flag","mod:done"},
  {"check_item","POTION"},{"jump_if_true","skip"},{"give_item","POTION",2},{"label","skip"},{"take_item","POTION",1}})
finished("a plain script")
T.eq(pages[1],"Hello Test, friend","substitutions")
T.check(pages[2] and pages[2]:find("Test",1,true) and pages[2]:find("2",1,true),"received: "..tostring(pages[2]))
T.eq(p.money,1050,"money")
T.eq(require("src.core.game5.Inventory").count(p,17),1,"items")
T.same({p.modData.writer.step,w:getFlag("mod:done")},{3,true},"fields and flags")
T.same({out.seen[1],out.seen[#out.seen]},{"script.started","script.ended"},"events")
T.eq(out["script.ended"].completed,true,"completed")
T.eq(#out.rows,12,"every row passes the hook")

refused("unsupported script command: dance",{{"give_money",5},{"dance"}})
refused("Black and White keep no coins",{{"give_money",5},{"take_coins",1}})
refused("missing or invalid script jump target",{{"jump","nowhere"}})
refused("unknown item: NOTHING",{{"give_item","NOTHING"}})
refused("native gift text unavailable",{{"give_pokemon","PATRAT",5,true,true}})
refused("native emote bubble unavailable: happy",{{"emote","player","happy"}})

local again
T.check(w:queueScript({{"wait",3}},{onDone=function()
  again=w:queueScript({{"give_money",7}},{onDone=function(done) result={done=done,count=1} end})
end}),"queued")
local second,busy=w:queueScript({{"wait",1}})
T.check(second==nil and busy=="a script is already running","one at a time: "..tostring(busy))
settle("z")
T.check(again and p.money==1057,"onDone can queue the next one")
finished("the next one")

p.dir="up"
run({{"warp",here,sx,sy,"left"},{"move_player","down",2},{"face_player_dir","right"}})
finished("warp and walk")
T.same({p.x,p.y,p.dir},{sx,sy+2,"right"},"the player's place")
run({{"move_player","up",900}})
T.check(result.done==false and result.why:find("leaves the map",1,true),"too far: "..tostring(result.why))

local model
for number,texture in pairs(g.field.models) do if texture>0 and (not model or number<model) then model=number end end
local id=assert(w:spawnNpc(here,{x=sx+1,y=sy,sprite=model,facing="down"}))
local function at() local x,y=w:npc(here,id):position() return x-sx,y-sy end
run({{"move_npc",id,"down",2},{"emote",id,"shock",20},{"emote","player","question"},{"face_object",id,"left"}})
finished("people")
T.same({at()},{1,2},"moved")
run({{"walk_npc",id,{"up","up"},{wait=false}},{"text","Look!"},{"move_npc_to",id,sx+1,sy+3}})
finished("walks in the background")
T.same({at()},{1,3},"and by path")
run({{"place_npc",id,sx+1,sy,"up"}})
T.same({at()},{1,0},"placed")

run({{"ask","Yes?"},{"jump_if_false","no"},{"give_money",3},{"label","no"}},"x")
T.eq(p.money,1057,"no")
run({{"choice",{"One","Two","Three"},{default=2}},{"jump_if_true",3},{"set_field","mod:pick","second"}})
T.eq(p.modData.writer.pick,"second","choice")
run({{"fade","out","white"},{"wait",5},{"fade","in","white"},{"fade","out"}})
finished("fades")
T.check(g.blackHold==nil,"the picture comes back")
run({{"text_opts",{auto=true}},{"text","Closes by itself"}},"none")
finished("auto text")
run({{"play_music",1009},{"wait",1},{"play_sound",1351},{"wait_sound"},{"play_once",1302},{"play_default_music"}})
finished("sound")
T.check(g.keptMusic==nil,"the map's own music is back")
run({{"play_music",1009}})
T.eq(g.track,1009,"music stays after the script")
run({{"play_default_music"}})

out.edit=function(ev)
  out.gift={ev.species,ev.level,ev.isEgg}
  ev.species,ev.level,ev.nickname="LILLIPUP",9,"Rex"
end
run({{"give_pokemon","PATRAT",5}})
finished("a changed gift")
T.same(out.gift,{"PATRAT",5,false},"pokemon.before_give")
local mon=p.party[3]
T.same({mon.id,mon.level,mon.nickname},{506,9,"Rex"},"the gift")
local C=require("src.core.game5.script.Commands")
local args,answer
local function native()
  args={7,504,0,5}
  C[0x10c]({g=g,word=function() return table.remove(args,1) end,value=function() return table.remove(args,1) end,
    write=function(_,_,value) answer=value end})
  return table.remove(p.party)
end
mon=native()
T.same({out.gift[1],mon.id,mon.level,mon.nickname,answer},{"PATRAT",506,9,"Rex",1},"the game's own gifts")
out.edit=function(ev) ev.cancel=true end
T.eq(native().id,504,"which can't be refused")
run({{"give_pokemon","PATRAT",5},{"jump_if_true","end"},{"set_field","mod:none",true}})
T.check(#p.party==3 and p.modData.writer.none,"a refused gift")
out.edit=nil
for i=4,6 do p.party[i]=g.battle:mon(504,20,20) end
run({{"give_pokemon","PATRAT",5,true}})
finished("a gift to the Box")
T.check(p.boxes[1][1].id==504 and pages[#pages]:find("BOX 1",1,true),"Box: "..tostring(pages[#pages]))

local battle
local fight=g.fight
g.fight=function(_,kind,options) battle={kind,options.species or options.trainerId} return out.fight end
out.fight="win"
run({{"static_battle","PATRAT",5,"mod:beaten"},{"check_battle_result","win"},{"jump_if_false","end"},{"set_field","mod:won",true}})
T.same({battle[1],battle[2],p.modData.writer.won,w:getFlag("mod:beaten")},{"wild",504,true,true},"static_battle")
run({{"start_battle","trainer",1}})
T.same(battle,{"trainer",1},"a trainer")
out.fight="none"
run({{"start_battle","wild","PATRAT",5}})
T.check(result.done==false and result.why:find("no battle",1,true),"no battle")
out.fight="lose"
p.party[1].hp=1
run({{"start_battle","wild","PATRAT",5},{"give_money",9}})
T.check(result.done==false and result.why=="world changed","a loss: "..tostring(result.why))
T.check(p.money==1057 and p.party[1].hp==p.party[1].maxHp and p.map~="zone:319","and a blackout")
g.fight=function() error({cancelled=true},0) end
run({{"start_battle","trainer",1}})
T.eq(result.why,"battle cancelled","a cancelled battle")
g.fight=fight

out.verb=function(nextLink,ctx,verb,args)
  if verb=="give_money" then error("broken") end
  return nextLink(ctx,verb,args)
end
run({{"give_money",1},{"give_money",1}})
out.verb=nil
T.check(result.done~=nil and not g.script,"a broken hook ends or skips: "..tostring(result.why))

queue({{"text","Waiting"},{"give_money",500}})
for _=1,30 do tick() end
local money=p.money
T.eq(g.mode,"dialogue","a text box is open")
g.mods.hooks:removeOwner("writer")
settle("z")
T.check(result.done==false and result.why=="world changed" and p.money==money,"a disabled mod's script stops: "..tostring(result.why))
T.check(not g.beside and not g.modScript,"nothing is left behind")
T.finish("Black mod scripts")
