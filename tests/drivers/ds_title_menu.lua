return function(game)
  local U=require("tests.drivers.util")
  local Preferences=require("src.core.game4.Preferences")
  local dir=os.getenv("POKEPORT_SHOT_DIR")
  local gen5=game.version=="black" or game.version=="white"
  local failed,left=false,0
  local function check(ok,what)
    print((ok and "PASS " or "FAIL ")..what)
    failed=failed or not ok
  end
  game.returnToLauncher=function() left=left+1 end
  local function frames(n) for _=1,n do coroutine.yield() end end
  local function key(name)
    game:keypressed(name)
    frames(2)
    game:keyreleased(name)
    frames(2)
  end
  local function click(how,u,v,lower)
    local x,y,s,across,down=Preferences.viewport(game.dualScreen)
    if lower then x,y=x+across*s,y+down*s end
    x,y=x+2*s*u,y+2*s*v
    if how=="touch" then
      game:touchpressed(1,x,y)
      frames(2)
      game:touchreleased(1,x,y)
    else game:mousepressed(x,y,1,false) end
  end
  local function gone(what)
    for _=1,600 do
      if left>0 then break end
      coroutine.yield()
    end
    check(left==1,what)
    left,game.leaving=0,nil
  end

  local open,rows,cursor,place
  if gen5 then
    while game.background~="title" and game.background~="opening" do coroutine.yield() end
    local p=require("src.core.game5.Profile").new(game.version)
    p.name,p.stage,p.starter="Hilbert",65,495
    p.map,p.x,p.y,p.dir="zone:41",10,5,"up"
    p.party={game.battle:mon(495,20)}
    local Persistence=require("src.core.game5.Persistence")
    game.player=p
    local ok,why=Persistence.write(game)
    check(ok,"test save "..tostring(why))
    p=assert(Persistence.read(game))
    local Title=require("src.core.game5.menu.Title")
    function open(saved)
      game.script,game.motion=nil,nil
      game.continue,game.hasFile,game.refused=saved and p or nil,saved,nil
      game:scene("titlesave")
      game.cursor=1
    end
    function rows() return #Title.rows(game) end
    function cursor() return game.cursor end
    function place()
      local top,card,row=Title.place(game)
      return 128,top+card+row*(rows()-(card>0 and 1 or 0))-row/2,false
    end
  else
    local title=game.title
    local save={name="Ethan",playtime=0,badges=0,caught={},dex=true}
    function open()
      title.opening,title.save,title.notice=nil,save,false
      title.mode,title.index,title.since="menu",1,game.time
    end
    function rows() return 4 end
    function cursor() return title.index end
    function place() return 100,176,game.dualScreen end
  end

  for _,dual in ipairs({false,true}) do
    if (game.dualScreen or false)~=dual then
      game:keypressed("f6")
      game:keyreleased("f6")
      frames(4)
    end
    check((game.dualScreen or false)==dual,"screens")
    for _,saved in ipairs(gen5 and {true,false} or {true}) do
      local name=(dual and "dual" or "single")..(saved and ", save" or ", no save")
      open(saved)
      frames(4)
      if dir then U.shot(game,dir.."/"..game.version.."-"..name:gsub(", ","-"):gsub(" ","-").."-top.png") end
      for _=2,rows() do key("down") end
      check(cursor()==rows(),name..": down reaches the last row")
      if dir then U.shot(game,dir.."/"..game.version.."-"..name:gsub(", ","-"):gsub(" ","-").."-exit.png") end
      key("z")
      gone(name..": keyboard leaves")
      for _,how in ipairs({"mouse","touch"}) do
        open(saved)
        frames(4)
        local u,v,lower=place()
        click(how,u,v,lower)
        gone(name..": "..how.." leaves")
      end
    end
  end
  love.event.quit(failed and 1 or 0)
  while true do coroutine.yield() end
end
