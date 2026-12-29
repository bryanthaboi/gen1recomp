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

local function partners(session)
  local rows={}
  for _,slot in ipairs(session:partners()) do
    rows[#rows+1]={label=slot,right="View",select=function(p,row)
      local card,err=session:connect(row.label)
      if not card then session.game:notice(err) return end
      local trainer=page(session,card.name,{
        {label="Badges",right=tostring(card.badges)},
        {label="Seen",right=tostring(card.seen)},
        {label="Play time",right=("%d:%02d"):format(math.floor(card.time/60),card.time%60)},
      },"Saved trainer card. Read only.")
      local survey=card.survey
      if survey then
        local rows=trainer.view
        if survey.greeting then rows[#rows+1]={label="Greeting",right=survey.greeting} end
        if survey.thanks then rows[#rows+1]={label="Their thanks",right=survey.thanks} end
        rows[#rows+1]={label="Say thanks",right=survey.thanked and "On card" or "Add",select=function(_,row)
          if require("src.core.game5.script.CityActivities").thank(session.game,survey) then
            row.right="On card"
            trainer.footer="Save to keep it on your card."
          end
        end}
        trainer.footer="Thanks go on your own card."
      end
      trainer.onClose=function() session.peer=nil end
    end}
  end
  page(session,"LOCAL CARDS",rows,#rows>0 and "Choose a saved adventure." or "No other saved adventures.")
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

local function gear(session)
  if not session.owner.cgear then return session.game:notice("Get the C-Gear first.") end
  local link=require("src.core.game5.script.Entralink")
  local menu=page(session,"C-GEAR",{
    {label="Local cards",right="View",select=function() partners(session) end},
    {label="Forest match",right="Practice",select=function() matches(session,false) end},
    {label="Berry match",right="Practice",select=function() matches(session,true) end},
    {label="Entralink",right=link.inside(session.owner) and "Return" or "Visit",
      select=function() link.visit(session.game) end},
  },"Local play. No deliveries.")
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
