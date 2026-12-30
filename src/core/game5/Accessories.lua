-- File drops are scoped to an open offline activity. An inactive screen
-- never opens a file or carries a previous player's selection forward.
local Session=require("src.core.game5.offline.Session")
local Samples=require("src.core.game5.offline.Microphone")
local Donor=require("src.core.game5.offline.Donor")
local Dream=require("src.core.game5.offline.Dream")
local Accessories={}

local function active(game,kind)
  local menu=game.menu and game.menu.recomp
  local page=menu and menu:top()
  if page and page.kind==kind and page.session:current() then
    return page
  end
end

function Accessories.dropDonor(game,file,filename)
  local ext=filename:lower():match("%.([a-z0-9]+)$")
  if ext~="lua" and ext~="pk4" then return false end
  local page=active(game,"donor")
  if not page then return false end
  page:receive(file,ext)
  return true
end

function Accessories.dropMicrophone(game,file)
  local page=active(game,"mic")
  if not page then return game:notice("Open Unova > Mic Test first.") end
  page:receive(file)
end

local function page(session,title,rows,footer)
  local menu=session.menu
  local p={session=session,title=title,view=rows,index=1,footer=footer}
  function p:update()
    local key=menu.key
    if key=="b" or not session:current() then
      if self.onClose then self:onClose() end
      return menu:pop()
    end
    local n=#self.view
    if n==0 then return end
    if key=="up" then self.index=(self.index-2)%n+1
    elseif key=="down" then self.index=self.index%n+1
    elseif key=="a" then
      local row=self.view[self.index]
      if row and row.select then row.select(self,row) end
    end
  end
  menu:push(p)
  return p
end

local function mic(session)
  local p=page(session,"MIC TEST",{
    {label="Virtual puff",right="Test"},
    {label="Peak",right="0%"},
    {label="Samples",right="0"},
  },"Drop a short 16-bit PCM WAV.")
  p.kind="mic"
  local function measure(pcm,length)
    local peak=0
    for i=0,length-1 do peak=math.max(peak,math.abs(pcm[i])) end
    p.view[2].right=math.floor(100*peak/32768+0.5).."%"
    p.view[3].right=tostring(length)
  end
  p.view[1].select=function()
    local pcm={}
    Samples.puff(pcm,1)
    measure(pcm,268)
    p.footer="Virtual input only."
  end
  function p:receive(file)
    local ok,clip=pcall(Samples.clip,file)
    if not ok then
      measure({},0)
      self.footer="Use a short 16-bit PCM WAV."
      return
    end
    measure(clip.pcm,clip.length)
    self.footer="16 kHz mono. Clip discarded."
  end
end

local function readFile(file)
  local n=file:getSize()
  if not n or n<1 or n>Donor.limit then return end
  if not file:open("r") then return end
  local ok,data=pcall(file.read,file,n)
  file:close()
  if ok and type(data)=="string" and #data==n then return data end
end

-- Receiving a transfer requires the Lab or Relocator's original admission,
-- capture and save events. This standalone check never grants a party member.
local function donor(session)
  local p=page(session,"DONOR CHECK",{
    {label="Transfer Lab",right="--"},
    {label="Relocator",right="--"},
    {label="Excluded",right="--"},
  },"Drop an HG .lua or decoded .pk4.")
  p.kind="donor"
  function p:receive(file,ext)
    for _,row in ipairs(self.view) do row.right="--" end
    local ok,data=pcall(readFile,file)
    if not ok or not data then self.footer="Could not read donor file." return end
    local lab,why=Donor.read(session.game.cart,data,ext,1)
    if not lab then self.footer=why return end
    local eligible,events,used=0,0,{}
    for _,row in ipairs(lab) do
      if row.record and not used[row.key] then
        eligible,used[row.key]=eligible+1,true
      end
    end
    if ext=="pk4" and Donor.read(session.game.cart,data,ext,2) then events=1 end
    self.view[1].right=tostring(eligible)
    self.view[2].right=tostring(events)
    self.view[3].right=tostring(#lab-eligible)
    self.footer="File check only. No transfer."
  end
end

-- A trainer card, with what the survey office made of it. thank is called
-- when the player says thanks.
local function card(session,peer,footer,thank)
  local trainer=page(session,peer.name,{
    {label="Badges",right=tostring(peer.badges)},
    {label="Seen",right=tostring(peer.seen)},
    {label="Play time",right=("%d:%02d"):format(math.floor(peer.time/60),peer.time%60)},
  },footer)
  local survey=peer.survey
  if survey then
    local rows=trainer.view
    local thanks=survey.thanks or survey.thankful and session.game.text:get(47,345,true)
    if survey.greeting then rows[#rows+1]={label="Greeting",right=survey.greeting} end
    if thanks then rows[#rows+1]={label="Their thanks",right=thanks} end
    rows[#rows+1]={label="Say thanks",right=survey.thanked and "On card" or "Add",select=function(_,row)
      if require("src.core.game5.script.CityActivities").thank(session.game,survey) then
        row.right="On card"
        if thank then thank(trainer) else trainer.footer="Save to keep it on your card." end
      end
    end}
    if not thank then trainer.footer="Thanks go on your own card." end
  end
  return trainer
end

local function partners(session)
  local rows={}
  for _,slot in ipairs(session:partners()) do
    rows[#rows+1]={label=slot,right="View",select=function(p,row)
      local peer,err=session:connect(row.label)
      if not peer then session.game:notice(err) return end
      card(session,peer,"Saved trainer card. Read only.").onClose=function() session.peer=nil end
    end}
  end
  page(session,"LOCAL CARDS",rows,#rows>0 and "Choose a saved adventure." or "No other saved adventures.")
end

-- Work for the server, while a page waits for the answer.
local function jobs(session,terminal)
  local Link=require("src.core.game5.global.Link")
  local function run(on,work,done)
    if on.downloadJob then return end
    on.downloadJob=Link.job(function() return {work()} end)
    on.job=function(result)
      on.downloadJob,on.job=nil,nil
      done((unpack or table.unpack)(result))
    end
  end
  local function watch(on)
    local update=on.update
    function on:update()
      if self.downloadJob then
        if not session:current() or session.menu.key=="b" then
          terminal:cancel()
          self.downloadJob,self.job=nil,nil
        else
          local ready,result=self.downloadJob()
          if ready then self.job(result) end
          return
        end
      end
      update(self)
    end
  end
  return run,watch
end

-- Cards of other players from the server.
local refusals={rate_limited="Please wait a moment.",not_saved="The game could not be saved.",
  not_found="Nobody can be found right now."}
local function passersby(session)
  local Link=require("src.core.game5.global.Link")
  local Passes=require("src.online.global.Passes")
  local City=require("src.core.game5.script.CityActivities")
  local game,p=session.game,session.owner
  local terminal=Link.terminal(game)
  local passes=Passes.new(terminal,game)
  local known=game.passersby
  if not known or known.owner~=p then
    known={owner=p,list={}}
    game.passersby=known
  end
  local own
  local run,watch=jobs(session,terminal)
  local function fill()
    local rows=own.view
    for i=#rows,3,-1 do rows[i]=nil end
    for _,one in ipairs(known.list) do
      rows[#rows+1]={label=one.name,right=one.version=="white" and "White" or "Black",select=function()
        require("src.core.game5.script.Entralink").meet(game,one)
        local shown
        shown=card(session,{name=one.name,badges=one.badges,seen=one.seen,time=math.floor(one.playtime/60),
          survey=one.survey},"Their visitors are in the Entralink.",function(on)
          run(on,function() return passes:thank(one.key) end,function(data)
            on.footer=data and "Your thanks are on the way." or "It will stay on your card."
          end)
        end)
        watch(shown)
      end}
    end
  end
  local function look()
    if not Passes.agreed(p) then own.footer="Turn on Share my card first." return end
    own.footer="Looking around..."
    run(own,function() return passes:look(p) end,function(list,more)
      if not list then own.footer=refusals[more] or "The server cannot be reached." return end
      City.thanked(p,more)
      local new=0
      for _,one in ipairs(list) do
        if one.fresh then
          new=new+1
          one.survey=City.meet(p,one)
        else
          for _,old in ipairs(known.list) do if old.key==one.key then one.survey=old.survey end end
          one.survey=one.survey or City.card(p,one)
        end
      end
      known.list=list
      fill()
      own.footer=new>0 and ("%d passed by. Save to keep it."):format(new)
        or #list>0 and "Nobody new right now." or "Nobody has passed by yet."
    end)
  end
  own=page(session,"PASSERSBY",{
    {label="Share my card",right=Passes.agreed(p) and "On" or "Off",select=function(self,row)
      local on=not Passes.agreed(p)
      Passes.agree(p,on)
      row.right=on and "On" or "Off"
      self.footer=on and "Looking around saves the game." or "Your card is no longer sent."
    end},
    {label="Look around",right="Go",select=look},
  },"Name, badges, play time and survey.")
  watch(own)
  fill()
end

local function tables(game)
  return game.cart:member("menu_tables",0),game.cart:member("menu_tables",2)
end

local function matches(session,garden)
  local game,menu=session.game,session.menu
  local areas=garden and Dream.beds(game) or Dream.areas
  local rows={}
  for i,area in ipairs(areas) do
    rows[i]={label=area.name,right="Play",select=function()
      -- Practice rounds have no pending delivery or reward.
      local board=Dream.board(game,menu,area,nil,function() end,tables)
      board.finishedText="All six pairs! Practice complete."
      board.finishedButton="Done"
      menu:push(board)
    end}
  end
  page(session,garden and "BERRY GARDEN" or "HABITATS",rows)
end

-- One dream a day. The matching game is the dream, and what it brings waits
-- in the Entralink.
local function sync(session)
  local Link=require("src.core.game5.global.Link")
  local Dreams=require("src.online.global.Dreams")
  local Forest=require("src.core.game5.script.DreamForest")
  local Inventory=require("src.core.game5.Inventory")
  local game,p,menu=session.game,session.owner,session.menu
  local terminal=Link.terminal(game)
  local run,watch=jobs(session,terminal)
  local own
  local mon,berry
  local party,bag={},{}
  for _,one in ipairs(p.party) do if not one.egg then party[#party+1]=one end end
  for id=Dreams.FIRST,Dreams.LAST do if Inventory.count(p,id)>0 then bag[#bag+1]=id end end
  mon=party[1]
  local function after(list,value)
    for i,one in ipairs(list) do if one==value then return list[i+1] end end
    return list[1]
  end
  local function dream() return p.services and p.services.dream end
  local fill
  local function bring(garden)
    return function(_,_,ids)
      local rows={}
      for i,id in ipairs(ids) do
        rows[i]={label=Dream.name(game,id),right=garden and "× 3" or "Invite",select=function()
          local d=dream()
          if garden then
            if not Forest.send(p,-id,3) then return end
            d.garden=nil
            own.footer="The Berries are at the Entree Forest."
          else
            if not Forest.invite(game.battle.data,p,id) then return end
            d.asleep=nil
            own.footer=Dream.name(game,id).." is in the Entree Forest."
          end
          menu:pop()
          fill()
        end}
      end
      page(session,garden and "PICK BERRIES" or "INVITE ONE",rows)
    end
  end
  local function play(garden)
    local d=dream()
    if garden and #d.parcels>=Forest.parcels then own.footer="Pick up your parcels first." return end
    if not garden and not Forest.room(p) then own.footer="The Entree Forest is full." return end
    if garden then
      local beds=Dream.beds(game)
      menu:push(Dream.board(game,menu,beds[love.math.random(#beds)],nil,bring(true),tables))
    else
      menu:push(Dream.board(game,menu,Dream.areas[d.area],nil,bring(false),tables))
    end
  end
  local function sleep()
    local d=dream()
    if not mon then own.footer="There is nobody to tuck in." return end
    if d and #d.parcels>=Forest.parcels then own.footer="Pick up your parcels first." return end
    if not pcall(game.cart.archive,game.cart,"forest_tables") then
      own.footer="Please re-import the game first."
      return
    end
    own.footer="Falling asleep..."
    run(own,function()
      local data,why=Dreams.new(terminal,game):sleep(mon.id,berry)
      if not data then return nil,why end
      local services=require("src.core.game5.Services").care(p)
      d=services.dream
      if d and d.day>=data.day then return data,false end
      services.dream={day=data.day,area=data.area,asleep=true,garden=true,visitors=d and d.visitors or {},
        parcels=d and d.parcels or {}}
      if data.took then Inventory.remove(p,data.took,1) end
      if data.found then Forest.send(p,data.found,1) end
      if not Link.write(game) then return nil,"not_saved" end
      return data,true
    end,function(data,more)
      if not data then own.footer=refusals[more] or "The server cannot be reached." return end
      game.dreamers={owner=p,pals=data.pals}
      own.footer=not more and "One dream a day."
        or data.found and "Someone left you a "..Dream.name(game,-data.found).."." or "Sweet dreams!"
      berry=nil
      fill()
    end)
  end
  own=page(session,"GAME SYNC",{},"One dream a day. Saves the game.")
  watch(own)
  function fill()
    local rows={
      {label="Tuck in",right=mon and game.battle:label(mon) or "--",select=function()
        mon=after(party,mon) or party[1]
        fill()
      end},
      {label="Leave a Berry",right=berry and Dream.name(game,-berry) or "None",select=function()
        berry=after(bag,berry)
        fill()
      end},
      {label="Sleep",right="Go",select=sleep},
    }
    local d=dream()
    if d and d.asleep then
      rows[#rows+1]={label=Dream.areas[d.area].name,right="Dream",select=function() play(false) end}
    end
    if d and d.garden then rows[#rows+1]={label="Berry garden",right="Dream",select=function() play(true) end} end
    local known=game.dreamers
    for _,pal in ipairs(known and known.owner==p and known.pals or {}) do
      rows[#rows+1]={label=pal.name,right=game.text:get(70,pal.species)}
    end
    own.view,own.index=rows,math.min(own.index,#rows)
  end
  fill()
end

local function gear(session)
  if not session.owner.cgear then return session.game:notice("Get the C-Gear first.") end
  local link=require("src.core.game5.script.Entralink")
  local menu=page(session,"C-GEAR",{
    {label="Local cards",right="View",select=function() partners(session) end},
    {label="Forest match",right="Practice",select=function() matches(session,false) end},
    {label="Berry match",right="Practice",select=function() matches(session,true) end},
    {label="Entralink",right=link.inside(session.owner) and "Return" or "Visit",
      select=function() link.visit(session.game) end},
    {label="Passersby",right="Online",select=function() passersby(session) end},
    {label="Game Sync",right="Online",select=function() sync(session) end},
  },"The last two go online.")
  menu.onClose=function() session.peer=nil end
end

function Accessories.attach(game,menu)
  local root=menu:top()
  root.shortcut=function()
    local session=Session.new(game,menu)
    local localPage=page(session,"UNOVA",{
      {label="C-Gear",right=game.player.cgear and "Offline" or "Locked",select=function() gear(session) end},
      {label="Mic Test",right="Virtual",select=function() mic(session) end},
      {label="Donor check",right="Read only",select=function() donor(session) end},
    },"Local activities only.")
    localPage.onClose=function() session:close() end
  end
  local pointer=menu.pointer
  function menu:pointer(x,y)
    local top=self:top()
    if top.dreamTap then return top:dreamTap(x,y) end
    return pointer(self,x,y)
  end
end

return Accessories
