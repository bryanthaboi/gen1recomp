-- The desks of the Global Terminal with their own scripts: up to the Battle
-- Videos and out again, and the ones that open nothing yet. Run in an isolated
-- heartgold-test-* identity.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_terminal_desks must run in a heartgold-test-* profile")
  local Link=require("src.core.game4.global.Link")
  local Profile=require("src.core.game4.Profile")
  local Recording=require("src.core.game4.battle.Recording")
  local Roster=require("src.core.game4.battle.Roster")
  local WifiClub=require("src.core.game4.field.WifiClub")
  local failed=false
  local function check(ok,what)
    print((ok and "PASS " or "FAIL ")..what)
    failed=failed or not ok
  end
  local server=require("tests.gen4.support.videos").new(Recording.cast)
  Link.transport=server.transport
  if game.audio then game.audio.fanfarePlaying=function() return false end end
  game.write=function() return true end

  local function desk(map,id,label,mode,away)
    server.away=away or false
    game.strict,game.title=true,nil
    local p=Profile.new(0,"Ethan") Profile.prepare(p)
    p.map,p.x,p.z,p.dir,p.starter,p.bag=map,8,8,"up",155,true
    p.flags["106"]=true
    p.party={{species=155,level=30}}
    Roster.prepare(game.cart,p)
    game.player=p
    game:place()
    game.fade,game.areaTimer=nil,0
    local opened
    local function free() return not game.events.thread and not game.events.active and not game.pc and not game.menu end
    for _=1,60 do game:update(1/30) end
    game.events:begin(id)
    check(not free(),label.." has a script")
    local since,n=love.timer.getTime(),0
    repeat
      n=n+1
      if game.pc and game.pc.mode then
        opened=opened or game.pc.mode
        if n%5==0 then
          local app=game.pc
          if app.choices and app.idle then
            local notice=app.sub.notice
            app:action(notice and "z" or "x")
          else app:action("z") end
        end
      else
        local key=game.menu and getmetatable(game.menu)==WifiClub and not mode and n>400 and "x" or "z"
        if n%5==0 then game:keypressed(key) game:keyreleased(key) end
      end
      game:update(1/30)
      if n%200==0 then coroutine.yield() end
    until free() or love.timer.getTime()-since>4
    check(free(),label.." lets the player go")
    check(opened==mode,label.." opens "..tostring(opened))
  end
  desk(413,12,"3F",2)
  desk(207,12,"1F, top videos",3)
  desk(413,12,"3F without a server",nil,true)
  desk(207,13,"1F, rankings",nil)
  love.event.quit(failed and 1 or 0)
end
