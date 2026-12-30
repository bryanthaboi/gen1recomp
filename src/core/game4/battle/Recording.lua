-- Battle Videos (battle_record.c and the RECORDING parts of battle_system.c).
-- What is kept is not a film: who stood there at the start, the number the
-- random numbers began with, and what the player chose. The battle is then
-- fought again. A video only shows what happened while every rule and every
-- table is as it was. So a sum of the whole battle is kept with it, and
-- Recording.check fights it once out of sight before anybody sees it.
-- A video is plain data, small enough for the save:
--   version, seed, facts, log, sum, result      see below
--   party      the player's records, as Fight.launch got them
--   trainer    {id,flags,mons} and what else isn't the cartridge's.
--              second and partner likewise
--   double, backdrop, weather
--   name, sprite, trainerId, frame              the player and the text frame
--   patch      what a place changed just before the start (Fight's prepare)
--   type, streak                                from the desk, for the list
-- log has a word for every choice: m and the number of the move (0 goes on
-- with a move of several turns, 5 is Struggle) and the place of the target (1
-- and 2 are the player's side, 3 and 4 the other, 0 nobody), s and the number
-- of who comes in, or r for giving up. +n says how many random numbers had
-- been taken since the last choice, for a target or for one that was undone.
local Choice = require("src.core.game4.battle.Choice")
local Rules = require("src.core.game4.battle.Rules")
local Recording = {version=1,limit=1024}
local floor = math.floor

local function copy(value)
  if type(value)~="table" then return value end
  local out={}
  for key,inner in pairs(value) do out[key]=copy(inner) end
  return out
end

-- ------- random numbers

-- BattleSystem_Random, with what is asked of math.random. The second result
-- tells and sets how far it is.
function Recording.random(seed)
  local state,count=seed%4294967296,0
  local function draw(low,high)
    local top=floor(state/65536)
    state=(1103515245*(state%65536)+1103515245*top%65536*65536+24691)%4294967296
    count=count+1
    local n=floor(state/65536)
    if not low then return n/65536 end
    if not high then low,high=1,low end
    return low+n%(high-low+1)
  end
  return draw,{seed=function() return state end,count=function() return count end}
end

-- ------- Pokémon and trainers as plain data

local function scalar(value)
  local kind=type(value)
  return kind=="number" and value==value and value<math.huge and value>-math.huge or kind=="string" or kind=="boolean"
end

-- What differs between two of them, and names that are gone. Nil if nothing.
local function difference(from,to)
  local set,gone={},{}
  for key,value in pairs(to) do if scalar(value) and from[key]~=value then set[key]=value end end
  for key,value in pairs(from) do if scalar(value) and to[key]==nil then gone[#gone+1]=key end end
  table.sort(gone)
  return (next(set) or gone[1]) and {set=set,gone=gone[1] and gone or nil} or nil
end
local function apply(cart,to,change)
  if not change then return end
  for key,value in pairs(change.set) do to[key]=value end
  for _,key in ipairs(change.gone or {}) do to[key]=nil end
  if change.set.item~=nil then Rules.hold(cart,to,change.set.item) end
  for _,key in ipairs(change.gone or {}) do if key=="item" then Rules.hold(cart,to,nil) end end
end

local function bare(cart,mon) return Rules.mon(cart,mon.species,mon.level,nil,mon.moves,nil,nil,mon.form) end
local function pack(cart,mon)
  local out={species=mon.species,level=mon.level,form=mon.form,moves={}}
  for i,move in ipairs(mon.moves) do out.moves[i]=move.id end
  local plain=bare(cart,out)
  out.change=difference(plain,mon)
  for key,left in pairs(mon.pp) do if plain.pp[key]~=left then out.pp=copy(mon.pp) break end end
  if type(mon.iv)=="table" then out.iv=copy(mon.iv) end
  return out
end
local function unpackMon(cart,kept)
  local mon=bare(cart,kept)
  apply(cart,mon,kept.change)
  if kept.pp then mon.pp=copy(kept.pp) end
  if kept.iv then mon.iv=copy(kept.iv) end
  return mon
end

-- A trainer's words come from the cartridge again. Only others are kept.
local said={"name","title","class","wins","loses"}
local function whose(cart,id)
  local ok,known=pcall(function() return require("src.core.game4.frontier.Trainers").opponent(cart,id,{}) end)
  return ok and known or {}
end
local function packTrainer(cart,trainer)
  if not trainer then return nil end
  local out={id=trainer.id,flags=trainer.flags,mons={}}
  local known=whose(cart,trainer.id)
  for _,key in ipairs(said) do if trainer[key]~=known[key] then out[key]=trainer[key] end end
  for i,mon in ipairs(trainer.party) do out.mons[i]=pack(cart,mon) end
  return out
end
local function unpackTrainer(cart,kept)
  if not kept then return nil end
  local out=whose(cart,kept.id)
  out.id,out.flags,out.items,out.party=kept.id,kept.flags,{},{}
  for _,key in ipairs(said) do if kept[key]~=nil then out[key]=kept[key] end end
  for i,mon in ipairs(kept.mons) do out.party[i]=unpackMon(cart,mon) end
  return out
end

-- ------- a sum of what happened

local function add(sum,text)
  for i=1,#text do sum=(sum*31+text:byte(i))%4294967296 end
  return sum
end
local stats={"attack","defense","speed","specialAttack","specialDefense","accuracy","evasion"}
local function describe(b,source)
  local out={source.seed(),b.turns}
  for _,place in ipairs(b:places()) do
    local mon=place.mon
    for _,value in ipairs({place.side,place.slot,mon.species,mon.level,mon.hp,mon.maxHp,mon.status or "",
        mon.sleep or 0,mon.ability,mon.item or 0,mon.attack,mon.defense,mon.speed,mon.specialAttack,mon.specialDefense}) do
      out[#out+1]=value
    end
    for _,stat in ipairs(stats) do out[#out+1]=mon.stages[stat] or 0 end
    for _,move in ipairs(mon.moves) do out[#out+1]=move.id out[#out+1]=mon.pp[move.key] or 0 end
  end
  for _,record in ipairs(b.player.party) do out[#out+1]=record.hp or 0 end
  return table.concat(out," ")
end

-- The number of a place on the field.
local function number(b,mon)
  local side,slot
  if mon then side,slot=b:position(mon) end
  return side and side*2-2+slot or 0
end

-- How many bytes of the 1024 a choice takes on the cartridge, and whose.
local function cost(b,word)
  local kind,first=word:sub(1,1),word:sub(2,2)
  if kind=="m" then return first=="0" and 0 or first=="5" and 1 or b.double and 3 or 2 end
  if kind=="r" then return 3 end
  return b.panel and b.panel.forced and 1 or 2
end
local function owner(b) return b.double and (b.panel and b.panel.forced and b.replaceSlot or b.commandSlot) or 1 end

-- ------- keeping one

local Tape = {}
Tape.__index = Tape

-- Everything a battle begins with, taken before it does. how is as for
-- Fight.launch. Returns the video to be and the how to go on with.
function Recording.start(cart,p,how)
  local video={version=Recording.version,seed=math.random(0,65535)*65536+math.random(0,65535),
    party=copy(how.party),trainer=packTrainer(cart,how.trainer),second=packTrainer(cart,how.second),
    partner=packTrainer(cart,how.partner),double=how.double or nil,backdrop=how.backdrop,weather=how.weather,
    name=p.name,sprite=p.sprite,trainerId=(p.secretId or 0)*65536+p.trainerId,friendName=p.friendName,rivalName=p.rivalName,
    frame=p.settings and p.settings[6] or nil}
  local self=setmetatable({cart=cart,video=video,words={},spent={0,0},sum=7,flags=0},Tape)
  for _,trainer in ipairs({how.trainer,how.second or false,how.partner or false}) do
    if trainer and (trainer.flags or 0)>self.flags then self.flags=trainer.flags end
  end
  local go=setmetatable({},{__index=how})
  if how.prepare then go.prepare=function(battle) self:changed(battle,how.prepare) end end
  return self,go
end

local function everyone(b)
  local list={}
  for i=1,2 do list[#list+1]=b:monAt(1,i) or false end
  for _,trainer in ipairs({b.trainer,b.partner or false}) do
    for _,mon in ipairs(trainer and trainer.party or {}) do list[#list+1]=mon end
  end
  return list
end
-- Turns without an end can't be written as a number.
local function turns(value) return value==math.huge and "ever" or value end
local function endless(value) return value=="ever" and math.huge or value end
local function states(b)
  local out={}
  for i,state in ipairs({b.field,b.sides[1].state,b.sides[2].state}) do
    out[i]={}
    for key,value in pairs(state) do
      value=turns(value)
      if scalar(value) then out[i][key]=value end
    end
  end
  return out
end

-- What a place does to a battle before it begins (Battle Castle and Arcade).
function Tape:changed(b,prepare)
  local before={}
  local list=everyone(b)
  for i,mon in ipairs(list) do before[i]=mon and copy(difference({},mon)) or {set={}} end
  prepare(b)
  local patch={mons={},party=copy(b.player.party),states=states(b),weather=b.weather}
  for i,mon in ipairs(list) do
    if mon then
      local change=difference(before[i] and before[i].set or {},mon)
      local stages=next(mon.stages) and copy(mon.stages) or nil
      if change or stages then patch.mons[tostring(i)]={change=change,stages=stages} end
    end
  end
  self.video.patch=patch
end

local function patched(cart,patch)
  return function(b)
    for i,mon in ipairs(everyone(b)) do
      local kept=patch.mons[tostring(i)]
      if mon and kept then
        apply(cart,mon,kept.change)
        if kept.stages then mon.stages=copy(kept.stages) end
      end
    end
    for i,record in ipairs(b.player.party) do
      for key in pairs(record) do record[key]=nil end
      for key,value in pairs(copy(patch.party[i])) do record[key]=value end
    end
    for i,state in ipairs({b.field,b.sides[1].state,b.sides[2].state}) do
      for key,value in pairs(patch.states[i]) do state[key]=endless(value) end
    end
    b.weather=patch.weather
  end
end

function Tape:note(b,word)
  local drawn=self.source.count()-(self.taken or self.source.count())
  local at,taking=owner(b),cost(b,word)
  local before={sum=self.sum,spent=self.spent[at],taken=self.taken,at=at,full=self.full,idle=self.idle}
  self.idle=nil
  if self.full or self.spent[at]>=Recording.limit then self.full=true return before end
  self.spent[at]=self.spent[at]+taking
  self.words[#self.words+1]=word..(drawn>0 and "+"..drawn or "")
  self.sum=add(self.sum,word..describe(b,self.source))
  before.kept=true
  return before
end
function Tape:undo(before)
  self.full,self.idle=before.full,before.idle
  if not before.kept then return end
  self.words[#self.words]=nil
  self.sum,self.spent[before.at],self.taken=before.sum,before.spent,before.taken
end

-- Listens to a battle that is about to begin.
function Tape:attach(b)
  local tape=self
  b.random,self.source=Recording.random(self.video.seed)
  local act,switch,choose,options,finish=b._act,b.switch,b._choose,b._options,b._finish
  local before={} -- the choices of this turn that can still be undone
  function b:_act(move,target)
    if move then
      local rolling,slot=self.ally.volatile.rolling,5
      if rolling and rolling.move==move then slot=0
      else for i,known in ipairs(self.ally.moves) do if known==move then slot=i end end end
      before[#before+1]=tape:note(self,"m"..slot..number(self,target))
    end
    return act(self,move,target)
  end
  function b:switch(index,required)
    local kept=tape:note(self,"s"..index)
    before[#before+1]=kept
    local result=switch(self,index,required)
    if result==false then
      before[#before]=nil
      tape:undo(kept)
    end
    return result
  end
  -- Back to the first one of two: what it was told doesn't count. The numbers
  -- that were taken for it do.
  function b:_choose(slot)
    if self.double and (self.pendingCommands or {})[1] and (not slot or slot==1) then
      for _=1,#self.pendingCommands do
        local kept=table.remove(before)
        if kept then tape:undo(kept) end
      end
      tape.idle=true
    elseif not tape.idle then tape.taken=tape.source.count() end
    return choose(self,slot)
  end
  function b:_options(first,answer,value)
    return options(self,first,first==940 and function(yes)
      if yes then tape:note(self,"r") end
      return answer(yes)
    end or answer,value)
  end
  function b:_finish(result,...)
    if not tape.result then
      tape.result=result
      if not tape.full then tape.sum=add(tape.sum,result..describe(self,tape.source)) end
    end
    return finish(self,result,...)
  end
end

-- The video once the battle is over.
function Tape:done()
  if not self.result then return nil end
  local video=self.video
  video.log,video.sum,video.result=table.concat(self.words," "),self.sum,self.result
  return video
end

-- ------- playing one

local Deck = {}
Deck.__index = Deck
Recording.stopped,Recording.corrupted,Recording.long=0,1,2

-- The how of a video for Fight.make, and the player as they were.
function Recording.setup(cart,video,settings)
  local set={}
  for key,value in pairs(settings or {}) do set[key]=value end
  set[6]=video.frame and video.frame<20 and video.frame or 0
  return {party=copy(video.party),trainer=unpackTrainer(cart,video.trainer),second=unpackTrainer(cart,video.second),
    partner=unpackTrainer(cart,video.partner),double=video.double,backdrop=video.backdrop,weather=video.weather,
    prepare=video.patch and patched(cart,video.patch) or nil},
    {name=video.name,sprite=video.sprite,trainerId=video.trainerId%65536,secretId=floor(video.trainerId/65536),friendName=video.friendName,
      rivalName=video.rivalName,settings=set}
end

-- Makes the battle again. halt(why) is called when it can't go on. done(result)
-- is Fight.make's.
function Recording.play(cart,video,settings,halt,done)
  local Fight=require("src.core.game4.frontier.Fight")
  local how,p=Recording.setup(cart,video,settings)
  local b=Fight.make(cart,Fight.loan(p,how.party),how,done or function() end)
  local self=setmetatable({battle=b,words={},at=1,sum=7,spent={0,0},halt=halt},Deck)
  for word in video.log:gmatch("%S+") do self.words[#self.words+1]=word end
  b.random,self.source=Recording.random(video.seed)
  local finish=b._finish
  function b._finish(battle,result,...)
    if not self.result then
      self.result=result
      self.sum=add(self.sum,result..describe(battle,self.source))
    end
    return finish(battle,result,...)
  end
  return b,self
end

local function able(b,slot)
  if slot==0 then return b.ally.volatile.rolling and b.ally.volatile.rolling.move end
  if slot==5 then return b.moves[1] and not b.moves[1].key and b.moves[1] or nil end
  local move=b.ally.moves[slot]
  if not move or b.moves[slot]~=move or (b.ally.pp[move.key] or 0)<=0 then return nil end
  return (b.ally.volatile.encore==move.key or not Choice.blocked(b.ally,move)) and move or nil
end

-- Makes the next choice. To be called whenever the battle waits for one.
function Deck:choose()
  local b=self.battle
  local text=self.words[self.at]
  local word,drawn=(text or ""):match("^(%l%d*)%+?(%d*)$")
  local at=owner(b)
  if not word then return self.halt(not text and self.spent[at]>=Recording.limit and Recording.long or Recording.corrupted) end
  if word=="r" and b.menu~="options" then return b:_act() end
  for _=1,tonumber(drawn) or 0 do b.random() end
  local sum,spent=add(self.sum,word..describe(b,self.source)),self.spent[at]+cost(b,word)
  self.at=self.at+1
  self.sum,self.spent[at]=sum,spent
  local kind=word:sub(1,1)
  if kind=="r" then
    b.cursor=1
    return b:_select()
  elseif kind=="s" and b.menu~="options" then
    local panel=b.panel
    if b:switch(tonumber(word:sub(2)) or 0,panel and panel.forced or false)~=false then return end
  elseif kind=="m" and b.menu~="options" and not b.panel then
    local slot,place=tonumber(word:sub(2,2)),tonumber(word:sub(3,3)) or 0
    local move=slot and able(b,slot)
    local target=place>0 and b:monAt(place>2 and 2 or 1,(place-1)%2+1) or nil
    if move and (target or place==0) then return b:_act(move,target) end
  end
  return self.halt(Recording.corrupted)
end

-- Fights it to the end without showing anything. True when it went as it did,
-- otherwise false and Recording.corrupted or long. A long one takes seconds,
-- so pause is called between two steps and may let a frame go by.
function Recording.check(cart,video,pause)
  if type(video)~="table" or video.version~=Recording.version then return false,Recording.corrupted end
  local why
  local ok=pcall(function()
    local b,deck=Recording.play(cart,video,nil,function(reason) why=reason end)
    local left=200000
    while not why and b.phase~="done" do
      left=left-1
      assert(left>0,"The video has no end")
      if b.phase=="choose" then deck:choose() else b:update(4) end
      if pause then pause() end
    end
    -- One that is too long goes as far as it was kept.
    if (why==nil and deck.result~=video.result) or deck.sum~=video.sum then why=Recording.corrupted end
  end)
  if not ok then why=Recording.corrupted end
  return ok and (why==nil or why==Recording.long),why
end

-- ------- in the save

local function whole(v,min,max) return type(v)=="number" and v%1==0 and v>=min and v<=max end
local function text(v,most) return type(v)=="string" and #v<=most end
local function mons(list,check)
  if type(list)~="table" or #list<1 or #list>6 then return false end
  for _,mon in ipairs(list) do
    if type(mon)~="table" or not require("src.core.game4.Species").known(mon.species) or not whole(mon.level,1,100) or type(mon.moves)~="table" then return false end
    if check and not check(mon) then return false end
  end
  return true
end
local function trainer(v)
  return type(v)=="table" and whole(v.id,0,65535) and mons(v.mons,function(mon)
    return mon.change==nil or type(mon.change)=="table" and type(mon.change.set)=="table"
  end)
end

-- Whether that can be a video at all. One of another version can. It stays in
-- the save and isn't played.
function Recording.valid(v)
  return type(v)=="table" and whole(v.version,1,65535) and whole(v.seed,0,4294967295) and whole(v.sum,0,4294967295)
    and text(v.log,16384) and (v.result=="won" or v.result=="lost") and text(v.name,64) and whole(v.sprite,0,65535)
    and whole(v.trainerId,0,4294967295) and mons(v.party) and trainer(v.trainer)
    and (v.second==nil or trainer(v.second)) and (v.partner==nil or trainer(v.partner))
    and whole(v.type,0,32) and whole(v.streak,0,9999) and (v.patch==nil or type(v.patch)=="table")
end

-- The twelve that a list shows, as BattleRecord_FillHeader puts them in order:
-- the player's side and then the other. With four trainers each has three.
function Recording.cast(video)
  local out,four={},video.type%3==2
  local function put(list,first,most)
    for i=1,most do
      local mon=list and list[i]
      out[first+i]=mon and {species=mon.species,form=mon.form or 0} or false
    end
  end
  if four then
    put(video.party,0,3) put(video.partner and video.partner.mons,3,3)
    put(video.trainer.mons,6,3) put(video.second and video.second.mons,9,3)
  else
    put(video.party,0,6) put(video.trainer.mons,6,6)
  end
  return out,four
end

return Recording
