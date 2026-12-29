-- Mail: written from the Bag, read, taken, and kept in the PC's Mailbox.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then return T.finish("Black Mail") end
love=require("tests.love_stub")
love.audio=nil
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Apps=require("src.core.game5.Apps")
local Inventory=require("src.core.game5.Inventory")
local Mail=require("src.core.game5.Mail")
local Menu=require("src.core.game5.menu.Mail")
local Persistence=require("src.core.game5.Persistence")
local Phrases=require("src.core.game5.script.Phrases")
local Services=require("src.core.game5.menu.Services")
local Storage=require("src.core.game5.Storage")
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
g.opening=nil
g:scene("field")
local p=g.player
p.stage,p.starter,p.name,p.season=5,495,"Test",1
p.services={visited={},claimed={},care={},objects={}}
p.party={g.battle:mon(497,50,20),g.battle:mon(506,20,20)}
p.party[1].item,p.party[2].item=nil,nil
g.audio.effect=function() end
local mon=p.party[1]

local said
local function step(n) for _=1,n or 1 do g:update(1/60) end end
local function start(fn)
  said={}
  g.say=function(_,text) said[#said+1]=text end
  g.ask=function(_,text) said[#said+1]=text return g.yes end
  g:event(fn)
end
local function done()
  step(2)
  T.check(not g.script,"the event ends")
end
local function switch() end
local function press(...) for _,key in ipairs({...}) do g:press(key) step(20) end end

-- Every printed sentence and the free ones.
for kind=0,11 do
  local letter=Mail.new(p,137+kind)
  T.check(Mail.valid(letter) and not Mail.written(letter),"a new letter of kind "..kind)
  T.eq(Mail.fixed(letter),kind<7,"printed sentences on kind "..kind)
end
T.eq(Phrases.sentence(g.text,5,Mail.new(p,143).lines[1][2]):match("^[^\n]+"),"Thank you for taking your time","Reply Mail")

-- Choose the first word on offer for the slot under the cursor.
local function word()
  press("a")
  local groups=g.words
  while #groups:group(groups:targets()[groups.cursor].index)==0 do press("right") end
  press("a","a")
end

-- Written from the Bag.
Inventory.add(p,143,2)
start(function() Apps.useItem(g,143,switch) end)
T.eq(g.service.rows[1],"CHECK","the Bag's choices")
press("down","a")
T.eq(g.mode,"party","asks who holds it")
press("a")
T.check(g.service.write,"the letter opens")
g.service.index=5
press("a")
T.eq(g.service.message,2,"an empty letter isn't finished")
press("a","up","up","up","up")
g.service.index=1
press("a")
T.eq(g.mode,"words","a sentence opens the word list")
T.check(g.words.fixed,"with its printed text")
word()
press("a")
T.eq(g.mode,"services","back to the letter")
T.check(g.service.letter.lines[1][3]~=Phrases.blank,"the word is in it")
g.service.index=5
press("a")
done()
T.eq(mon.item,143,"it holds the Mail")
T.eq(Inventory.count(p,143),1,"one less in the Bag")
T.eq(said[#said],g.battle:label(mon).." was given the\nReply Mail to hold.","the line of the original")
T.eq(mon.mail.author,"Test","signed")

-- Given up.
start(function() Menu.give(g,p.party[2],143) end)
press("b")
T.eq(g.service.message,3,"asks before giving up")
press("a")
done()
T.check(not p.party[2].item and Inventory.count(p,143)==1,"nothing changes")

-- A second letter or item can't replace it.
start(function() Menu.give(g,mon,143) end)
done()
T.eq(said[1],"Must remove Mail before the\nPokémon is allowed to hold an item.","one letter at a time")

T.check(Persistence.write(g),"saves with a letter")
local loaded=assert(Persistence.read(g))
T.eq(loaded.party[1].mail.lines[1][3],mon.mail.lines[1][3],"and keeps its words")
T.check(not Storage.move(p,0,1,1,1),"a letter keeps its Pokémon out of a Box")

-- Read and taken.
local rows=require("src.core.game5.menu.Member").rows(g,mon)
T.eq(rows[3].label,"MAIL","MAIL in the party list")
start(function() Menu.held(g,mon) end)
press("a")
T.check(g.service.letter==mon.mail,"reads the letter")
g.yes=true
press("a","down","a")
done()
T.check(not mon.item and not mon.mail and #p.mailbox==1,"sent to the PC")
T.check(Persistence.write(g) and #assert(Persistence.read(g)).mailbox==1,"the Mailbox is saved")

-- The Mailbox.
local function settle()
  g.time=g.time+10
end
local function pressing(...)
  for _,key in ipairs({...}) do settle() press(key) end
end
start(function() Menu.open(g) end)
press("a")
T.eq(g.service.step,"menu","a letter's choices")
press("a")
T.eq(g.service.step,"menu","the first press only ends the line")
press("a")
T.eq(g.service.sheet and g.service.sheet.letter,p.mailbox[1],"reads from the Mailbox")
pressing("b","a","down","down","a")
T.eq(g.mode,"party","asks who takes it")
press("a","b")
done()
T.check(mon.item==143 and mon.mail and #p.mailbox==0,"given to a Pokémon")
start(function() Menu.open(g) end)
press("a")
T.eq(g.service.step,nil,"an empty place has no choices")
press("down","right")
T.eq(g.service.index,4,"the cursor moves over empty places")
press("right","down","down","down","down")
T.eq(g.service.index,10,"to the last one on the only page")
press("b")
done()
for _=1,20 do
  local other={item=137}
  Mail.store(p,other)
end
T.check(not Mail.store(p,mon) and mon.item==143,"20 letters at most")
start(function() Menu.open(g) end)
press("right","right")
T.eq(g.service.index,12,"the next page in the same column")
press("left","left")
T.eq(g.service.index,1,"and back")
pressing("a","down","a","down","a")
T.check(g.service.step==nil and #p.mailbox==20,"NO keeps the message")
pressing("a","down","a","a","a")
T.eq(g.service.step,"hold","a Pokémon can hold the Mail")
pressing("down","a")
T.eq(g.service.step,"bagged","or it goes to the Bag")
pressing("a","b")
done()
T.eq(#p.mailbox,19,"erased")
T.eq(Inventory.count(p,137),1,"the Mail goes back to the Bag")

-- The PC's front menu.
start(function() Menu.pc(g) end)
T.eq(table.concat(g.service.rows,"|"),"Someone's PC|"..p.name.."'s PC|Help|Switch off","nobody's PC is missing")
press("down","a")
T.eq(table.concat(g.service.rows,"|"),"Mailbox|Log out","the player's own PC")
T.check(g.service.box.about[1]:find("20",1,true),"each row is explained")
press("a","start")
done()
T.eq(#p.mailbox,19,"the cross turns the PC off")
p.flags=p.flags or {}
p.flags[0x96d],p.flags[0x962]=true,true
start(function() Menu.pc(g) end)
T.eq(table.concat(g.service.rows,"|"),"Amanita's PC|"..p.name.."'s PC|Professor's PC|Help|Switch off","the names change")
press("b")
done()

-- The Record System.
local Postgame=require("src.core.game5.script.Postgame")
Postgame.firstClear(p)
p.flags[0x960]=true
start(function() Menu.pc(g) end)
press("down","down","down","a")
T.eq(table.concat(g.service.rows,"|"),"First game clear|Log out","the Hall of Fame needs a second clear")
press("a")
local team=#p.party
T.eq(#g.service.entries[1].party,team,"the saved team is shown")
if team>1 then
  press("a","left")
  T.eq(g.service.at,2,"the next Pokémon steps into the light")
  T.check(g.service.left>0,"the team turns")
end
g.service.left=0
press("b","x")
done()
p.flags[0x960]=nil

-- A new game has a letter from Bianca, with an animated word.
local box=p.mailbox
Mail.welcome(g)
T.check(Mail.validBox(p.mailbox) and p.mailbox[1].author=="Bianca","the first letter")
local Phrases=require("src.core.game5.script.Phrases")
T.eq(Phrases.word(g.text,p.mailbox[1].lines[3][4]),"BYE-BYE!","says goodbye")
T.eq(#Phrases.group(g,11),0,"animated words are only for Mail")
T.eq(table.concat(Phrases.group(g,11,true),","),"2049,2050,2051,2052,2053,2054,2055,2056,2057,2058","all ten")
p.mailbox=box
p.mailbox[21]={}
T.check(not Persistence.write(g),"a damaged Mailbox is not saved")
T.finish("Black Mail")
