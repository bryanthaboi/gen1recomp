-- Letters: what they say, the mailbox, the word picker, giving and taking
-- them, and the field commands. Everything is played by key or touch, frame
-- by frame. Needs HEARTGOLD_ROM.
local T=require("tests.harness").suite("HeartGold mail")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then return T.finish() end
love=setmetatable({},{__index=require("tests.love_stub")})
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
require("src.core.Input"):init()
local Ops=require("src.core.game4.field.ops.Mail").ops
local Dialogue=require("src.core.game4.Dialogue")
local EasyChat=require("src.core.game4.mail.EasyChat")
local Handing=require("src.core.game4.mail.Handing")
local Inventory=require("src.core.game4.Inventory")
local Letter=require("src.core.game4.mail.Letter")
local Loan=require("src.core.game4.field.Loan")
local Mail=require("src.core.game4.Mail")
local Mailbox=require("src.core.game4.mail.Mailbox")
local Profile=require("src.core.game4.Profile")
local Records=require("src.core.game4.Records")
local text=Dialogue.new(cart)
local check,eq=T.check,T.eq
local GRASS,ORAN=137,155

local function player()
  local p=Profile.new(0,"Ethan")
  p.trainerId,p.flags,p.vars=70000,{},{}
  p.settings={2}
  p.party={{species=155,level=20,moves={33}},{species=16,level=10,moves={33},nickname="Birdie"},
    {species=175,egg=true}}
  p.seen={["25"]=true,["155"]=true}
  return p
end
local function named(id) return Inventory.name(cart,id) end

-- A game with nothing but what these screens ask for.
local function game(p)
  local self={cart=cart,player=p,sounds={}}
  self.audio={effect=function(_,id) self.sounds[#self.sounds+1]=id end}
  return self
end
local function run(g,count) for _=1,count or 1 do if g.pc then g.pc:update(1/30) end end end
local function key(g,k,count) g.pc:action(k); run(g,count or 40) end
local function touch(g,x,y,count) g.pc:pointer(x,y); run(g,count or 40) end

-- ------- what a letter says
local kenya=Mail.kenya(cart)
do
  eq(kenya.author,"Webster","Kenya's letter is signed")
  eq(Mail.item(kenya),GRASS,"on Grass Mail")
  for i=1,3 do check(Mail.line(cart,kenya.messages[i]):find("%a"),"line "..i.." says something") end
  eq(select(2,Mail.parts(cart,1,7)),1,"its first sentence has a gap")
  check(Mail.complete(cart,kenya.messages[1]),"which is filled")
  check(not Mail.complete(cart,{bank=1,number=7,words={}}),"and shows when it isn't")
  for bank=0,4 do for number=0,Mail.sentences-1 do
    local parts,count=Mail.parts(cart,bank,number)
    check(#parts>0 and count<=2,"sentence "..bank.."/"..number)
  end end
  eq(Mail.word(cart,25),"PIKACHU","words start with the Pokémon")
  eq(Mail.word(cart,496+33),"TACKLE","then the moves")
  eq(Mail.word(cart,Mail.none),nil,"no word")
  local p=player()
  local letter=Mail.new(p,3,2)
  eq(#letter.icons,2,"a letter shows its Pokémon and the ones after it")
  eq(letter.icons[1].species,16,"that Pokémon first")
  check(letter.icons[2].egg,"an Egg stays an Egg")
  eq(letter.otId,70000%65536,"its number")
  check(Mail.same(letter,Mail.copy(letter)) and not Mail.same(letter,kenya),"letters are told apart")
end

-- ------- the words the player knows
do
  local p=player()
  local words=Mail.words(cart,p)
  eq(#words.categories[0]+#words.categories[1],2,"Pokémon that were seen")
  eq(#words.categories[2]+#words.categories[3],0,"no moves yet")
  local function has(list,word) for _,w in ipairs(list) do if w==word then return true end end return false end
  local function anywhere(from,to)
    local count=0
    for i=0,11 do for w=from,to do if has(words.categories[i],w) then count=count+1 end end end
    return count
  end
  eq(anywhere(Mail.greetings,Mail.greetings+5),1,"one language says hello")
  eq(anywhere(Mail.sayings,Mail.sayings+31),0,"no sayings yet")
  local first=Mail.learnSaying(p,function() return 1 end)
  eq(first,0,"a saying is learned")
  words=Mail.words(cart,p)
  eq(anywhere(Mail.sayings,Mail.sayings+31),1,"and can be used")
  for _=2,32 do Mail.learnSaying(p,function(n) return n end) end
  check(Mail.knowsSayings(p),"all 32 of them")
  eq(Mail.learnSaying(p,function() return 1 end),32,"and no more")
  p.flags[tostring(0x964)]=true
  words=Mail.words(cart,p)
  check(#words.categories[2]+#words.categories[3]>400,"moves come with the Hall of Fame")
  local listed=0
  for i=0,26 do listed=listed+#words.initials[i] end
  check(listed>500,"the words by letter")
end

-- ------- the mailbox keeps its places
do
  local p=player()
  eq(#Mail.box(cart,p),0,"an empty mailbox")
  for i=1,20 do
    local mon={species=16,item=GRASS+i%12,mail=Mail.new(p,i%12,1)}
    check(Mail.send(cart,p,mon) and not mon.item and not mon.mail,"letter "..i.." is sent")
  end
  local mon={species=16,item=GRASS,mail=Mail.new(p,0,1)}
  check(not Mail.send(cart,p,mon) and mon.item==GRASS and mon.mail,"a full mailbox takes no more")
  check(Profile.fields.mailbox.valid(p.mailbox),"it can be saved")
  Mail.discard(cart,p,3)
  eq(Mail.at(cart,p,3),nil,"a gap")
  check(Mail.at(cart,p,4)~=nil,"the others stay where they are")
  eq(Mail.file(cart,p,Mail.copy(kenya)),3,"and the next one goes into the gap")
  check(Mail.kenyaKept(cart,p),"where Kenya's is found")
end

-- ------- saves from before letters could be read
do
  local p=player()
  p.party[1].item=GRASS
  check(Mail.same(Mail.held(cart,p.party[1]),kenya),"Grass Mail is Kenya's")
  p.party[2].item=138
  local blank=Mail.held(cart,p.party[2])
  eq(blank.kind,1,"any other is an empty one")
  check(not Mail.same(blank,kenya),"of its own kind")
  p=player()
  p.vars[tostring(0x4114)]=1
  Inventory.add(p,GRASS)
  check(Mail.kenyaKept(cart,p),"one from the Bag is in the mailbox")
  eq(Inventory.count(p,GRASS),0,"and no longer in the Bag")
  p=player()
  Inventory.add(p,GRASS)
  check(not Mail.kenyaKept(cart,p),"without the errand it is only paper")
end

-- ------- the field commands
do
  local p=player()
  local s={cart=cart,p=p,vars={},buffers={},game=game(p),flush=function() end}
  function s:get(id) return id end
  function s:set(id,value) self.vars[id]=value==true and 1 or value or 0 end
  p.party[4]=Loan.record(cart,text,7,20)
  local function ask(op,...) Ops[op].run(s,900,...) return s.vars[900] end
  eq(ask(426,3,0),1,"Kenya holds a letter")
  eq(ask(426,3,1),1,"which is Kenya's")
  eq(ask(426,0,0),0,"the starter holds none")
  eq(ask(781),1,"the letter is around")
  p.party[4].mail=Mail.new(p,0,1)
  eq(ask(426,3,0),1,"another letter")
  eq(ask(426,3,1),0,"is not Kenya's")
  eq(ask(781),0,"and Kenya's is lost")
  p.party[4].mail=nil
  Mail.send(cart,p,p.party[4])
  eq(ask(781),1,"in the PC it is not")
  eq(ask(377),1,"one letter there")
  Mail.give(p.party[1],Mail.copy(kenya))
  Ops[428].run(s,0)
  check(not p.party[1].item and not p.party[1].mail,"the letter was handed over")
  Mail.give(p.party[2],Mail.copy(kenya))
  p.party[1].item=ORAN
  Ops[428].run(s,0)
  eq(p.party[1].item,ORAN,"anything else stays")

  -- The word picker for two words.
  s.game.pc=nil
  local co=coroutine.create(function() Ops[493].run(s,1,2,3) end)
  local ok,kind,amount=coroutine.resume(co)
  check(ok and kind=="wait" and amount==0 and s.game.pc,"the picker opens and the script waits")
  eq(s.vars[2],Mail.none,"no first word yet")
  local words=Mail.words(cart,p).categories[0]
  local g=s.game
  run(g,20)
  key(g,"z",80) key(g,"z",60) key(g,"z",80)
  key(g,"right") key(g,"z",80) key(g,"z",60) key(g,"z",80)
  key(g,"down") key(g,"z") key(g,"z",80)
  coroutine.resume(co)
  check(not g.pc and coroutine.status(co)=="dead","it closes, and the script goes on")
  eq(s.vars[1],1,"with an answer")
  check(s.vars[2]==words[1] and s.vars[3]==words[1],"the words that were picked")
end

-- ------- in-game trades leave letters alone, and may bring one
do
  local with=0
  for i=0,12 do
    local ok,mon=pcall(Loan.record,cart,text,i,20)
    if ok and Mail.is(mon.item) then
      with=with+1
      check(Mail.same(Mail.held(cart,mon),kenya),"trade "..i.." brings Kenya's letter")
    end
  end
  eq(with,1,"only Kenya comes with a letter")
end

-- ------- writing by key and by touch
local function write(p,byTouch)
  local g,letter=game(p),nil
  Letter.write(g,140,1,function(result) letter=result or "none" end)
  run(g,20)
  if byTouch then touch(g,100,40) else key(g,"z") end
  check(g.pc and g.pc.sentence,"the sentences open")
  local chat=g.pc
  key(g,"right") key(g,"z",60) key(g,"z",60) key(g,"z",80)
  eq(chat.line.words[1],Mail.words(cart,p).categories[0][1],"the first word of the list")
  key(g,"down") key(g,"z") key(g,"z",80)
  check(g.pc and g.pc.writing,"back at the letter")
  check(not Mail.empty(g.pc.letter.messages[1]),"with its first line")
  return g,function() return letter end
end
for _,byTouch in ipairs({false,true}) do
  local p=player()
  local g,letter=write(p,byTouch)
  key(g,"escape") key(g,"z",60)
  check(type(letter())=="table" and letter().kind==3,"the letter is done")
  check(Profile.fields.mailbox.valid({letter()}),"and can be saved")
end
do
  local p=player()
  local g,letter=game(p),nil
  Letter.write(g,140,1,function(result) letter=result or "none" end)
  run(g,20)
  key(g,"x",120) key(g,"z",60)
  eq(letter,"none","giving up")
  eq(g.pc,nil,"closes the writer")
end

-- ------- in the party menu
local function party(p,cursor)
  local g=game(p)
  local menu={game=g,cart=cart,player=p,cursor=cursor,refreshed=0}
  function menu:refresh() self.refreshed=self.refreshed+1 end
  return menu,g
end
-- Answers what comes. Each list entry is true, false or a message to expect.
local function answer(menu,steps)
  for _,step in ipairs(steps) do
    local errand=menu.errand
    check(errand~=nil,"something is asked")
    if not errand then return end
    if type(step)=="string" then
      for _=1,400 do if errand.message and errand.message.text==step then break end; errand:update(1/30) end
      eq(errand.message and errand.message.text,step,"the right words")
      for _=1,200 do errand:update(1/30) end
      errand:action("z")
      errand:update(1/30) errand:update(1/30)
    else
      for _=1,400 do if errand.prompt then break end; errand:update(1/30) end
      check(errand.prompt~=nil,"yes or no")
      errand:pointer(210,step and 90 or 120)
      for _=1,14 do errand:update(1/30) end
    end
  end
end
local wide=require("src.core.game4.Font").new(cart,1)
local function line(id,vars) return table.concat(wide:wrap(text:message(300,id,vars),27*8),"\n") end
do
  local p=player()
  Mail.give(p.party[1],Mail.new(p,2,1))
  local menu=party(p,1)
  Handing.choose(menu,Handing.take)
  answer(menu,{true,line(47)})
  check(not menu.errand and #p.mailbox==1 and not p.party[1].item,"taken to the PC")
  check(menu.refreshed>0,"and the menu shows it")
  Mail.give(p.party[1],Mail.new(p,2,1))
  Handing.choose(menu,Handing.take)
  answer(menu,{false,true,line(52)})
  check(Inventory.count(p,139)==1 and not p.party[1].mail,"taken as paper, its words are gone")
  Mail.give(p.party[1],Mail.new(p,2,1))
  Handing.choose(menu,Handing.take)
  answer(menu,{false,false})
  check(not menu.errand and p.party[1].mail,"or left where it is")
  p.inventory["139"]=999
  Handing.choose(menu,Handing.take)
  answer(menu,{false,true,line(84)})
  check(p.party[1].mail and Inventory.count(p,139)==999,"a full Bag takes no more")
  for i=2,20 do Mail.file(cart,p,Mail.new(p,i%12,1)) end
  Handing.choose(menu,Handing.take)
  answer(menu,{true,line(51)})
  check(p.party[1].mail~=nil,"nor does a full mailbox")
  Handing.choose(menu,Handing.read)
  check(menu.game.pc~=nil,"reading it")
  run(menu.game,30) key(menu.game,"z",40)
  eq(menu.game.pc,nil,"until a key is pressed")
  local result="?"
  Handing.give(menu,ORAN,function(given) result=given end)
  answer(menu,{line(78)})
  eq(result,false,"nothing else can be held with a letter")
end
do
  -- Giving one: it is written first, and what was held goes to the Bag.
  local p=player()
  local g=game(p)
  local menu={game=g,cart=cart,player=p,cursor=2,refresh=function() end}
  p.party[2].item=ORAN
  Inventory.add(p,140,2)
  local result="?"
  Handing.give(menu,140,function(given) result=given end)
  answer(menu,{true})
  for _=1,10 do if menu.errand then menu.errand:update(1/30) end end
  check(g.pc and g.pc.writing,"the writer opens")
  -- After a touch the first key only brings the cursor back.
  run(g,20) key(g,"down") key(g,"z") key(g,"right") key(g,"z",60) key(g,"z",60) key(g,"z",80) key(g,"down") key(g,"z") key(g,"z",80)
  key(g,"escape") key(g,"z",60)
  answer(menu,{line(85,{"Birdie",named(ORAN),named(140)})})
  eq(result,true,"it is given")
  check(p.party[2].item==140 and p.party[2].mail and p.party[2].mail.kind==3,"Birdie holds the letter")
  eq(p.party[2].mail.icons[1].species,16,"with its own picture")
  eq(Inventory.count(p,140),1,"one paper is used")
  eq(Inventory.count(p,ORAN),1,"the Berry is back")
  eq(Records.get(p,46),1,"a letter is counted")
  menu.cursor=1
  Handing.give(menu,140,function(given) result=given==nil and "gave up" or given end)
  for _=1,5 do if menu.errand then menu.errand:update(1/30) end end
  run(g,20) key(g,"down") key(g,"x",120) key(g,"z",60)
  for _=1,5 do if menu.errand then menu.errand:update(1/30) end end
  eq(result,"gave up","nothing written, nothing given")
  check(not p.party[1].item and Inventory.count(p,140)==1,"the paper is still there")
end

-- ------- the mailbox screen
do
  local p=player()
  for i=1,12 do
    local letter=Mail.new(p,i-1,1)
    letter.author="W"..i
    Mail.file(cart,p,letter)
  end
  -- The party menu needs a screen. What it does with letters is tried above.
  local opened
  package.loaded["src.core.game4.Party"]={new=function(_,player,onClose)
    opened={cart=cart,player=player,cursor=2,onClose=onClose,refresh=function() end}
    function opened:update(dt) if self.errand then self.errand:update(dt) end end
    function opened:keypressed(k) if self.errand then self.errand:action(k) elseif k=="x" then self.onClose() end end
    function opened:mousepressed(x,y) if self.errand then self.errand:pointer(x/2,y/2) end end
    return opened
  end}
  local g,closed=game(p),false
  Mailbox.open(g,function() closed=true end)
  local box=g.pc
  run(g,20)
  eq(box.last,1,"twelve letters are two pages")
  key(g,"right",12) eq(box.at,1,"across")
  key(g,"right",12) eq(box.page,1,"and on to the next page")
  key(g,"left",12) key(g,"left",12) eq(box.page,0,"and back")
  touch(g,20,40,160)
  check(box.letter and box.letter.author=="W3","a touch picks a letter")
  check(box.list and #box.list.items==4,"read, wipe, give or leave")
  key(g,"z",40)
  check(box.reading,"it is read on the upper screen")
  key(g,"x",60)
  check(not box.reading and not box.letter,"and put back")
  for _,dual in ipairs({true,false}) do
    g.dualScreen=dual
    touch(g,20,40,160) key(g,"z",40) touch(g,50,50)
    eq(box.reading==true,dual,"a touch anywhere closes it only where the button is out of sight")
    if dual then touch(g,220,175) end
    check(not box.reading,"closed")
  end
  -- Given to a Pokémon with empty hands.
  touch(g,20,40,160) key(g,"down",4) key(g,"down",4) key(g,"z",60)
  check(box.party==opened,"the party opens")
  opened.game=g
  opened.onTarget()
  answer(opened,{line(116)})
  run(g,30)
  check(not box.party and p.party[2].mail and p.party[2].mail.author=="W3","Birdie got it")
  eq(#p.mailbox,11,"it left the mailbox")
  -- With full hands it stays.
  touch(g,20,8,160) key(g,"down",4) key(g,"down",4) key(g,"z",60)
  opened.game=g
  opened.onTarget()
  answer(opened,{line(117)})
  run(g,30)
  eq(#p.mailbox,11,"full hands leave it there")
  -- Wiped, it is paper again.
  touch(g,20,8,160) key(g,"down",4) key(g,"z",200)
  check(box.prompt~=nil,"wiping asks first")
  touch(g,210,90,200) key(g,"z",200)
  check(box.prompt~=nil,"and whether to write a new one")
  touch(g,210,120,200) key(g,"z",60)
  eq(#p.mailbox,10,"the letter is gone")
  eq(Inventory.count(p,GRASS),1,"its paper is in the Bag")
  eq(box.last,0,"one page is left")
  key(g,"x",30)
  check(not closed,"after a touch the first key brings the cursor back")
  key(g,"x",30)
  check(closed and not g.pc,"and out")
end

-- ------- from a Pokémon Center's PC, by its own script
do
  local Run=require("tests.gen4.support.field_run")
  local p=player()
  p.map,p.x,p.z,p.starter,p.party[3]=69,6,9,155,nil
  local r=Run.new(cart,p)
  local tried,seen=0,0
  local function use()
    tried=0
    r.choose=function(run,list)
      for i,item in ipairs(list.items) do
        local label=type(item)=="table" and (item.label or item.text or item[1]) or item
        if label=="Ethan’s PC" and tried==0 then tried=1; return i end
        if label=="MAILBOX" and tried==1 then tried=2; return i end
      end
    end
    r.messages={}
    r.ev:begin(2010)
    r:drain()
  end
  use()
  eq(tried,2,"the PC lists the mailbox")
  check(r.messages["40/47"]~=nil,"which is empty")
  Mail.file(cart,p,Mail.copy(kenya))
  local open=Mailbox.open
  Mailbox.open=function(...)
    seen=seen+1
    local box=open(...)
    -- The runner answers with A, which would read the letter for ever.
    function box:action() self.nextKey="x" end
    return box
  end
  use()
  Mailbox.open=open
  eq(seen,1,"with a letter it opens")
  check(not r.messages["40/47"] and not r.game.pc and not r.ev.thread,"and the PC goes on after it")
end
T.finish()
