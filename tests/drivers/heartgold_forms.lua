-- Pictures of Pokémon with forms, the key items and the Bag's TRASH and MOVE,
-- twelve moments to a sheet. Use a fresh, imported test identity.
--   HG_FORMS_OUT=/out hg-driver tests/drivers/heartgold_forms.lua
-- HG_FORMS_ONLY names some of pics, battle, party, boxes, bag, dowsing, pad,
-- flower and rotom.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_FORMS_OUT"),"set HG_FORMS_OUT")
  local only=os.getenv("HG_FORMS_ONLY")
  local Forms=require("src.core.game4.Forms")
  local Inventory=require("src.core.game4.Inventory")
  local Portrait=require("src.core.game4.battle.Portrait")
  local Profile=require("src.core.game4.Profile")
  local Registered=require("src.core.game4.field.Registered")
  local Roster=require("src.core.game4.battle.Roster")
  game.strict,game.title=true,nil
  local p
  local function wanted(name) return not only or only:find(name,1,true) end
  local sheet,count,columns
  local function open(across,down)
    columns,count=across,0
    sheet=love.graphics.newCanvas(across*256,down*(game.dualScreen and 384 or 192),{dpiscale=1})
  end
  local function take()
    game:draw()
    love.graphics.push("all")
    love.graphics.setCanvas(sheet)
    love.graphics.setBlendMode("alpha","premultiplied")
    local x,tall=count%columns*256,game.dualScreen and 384 or 192
    local y=math.floor(count/columns)*tall
    love.graphics.draw(game.canvas,x,y,0,.5,.5)
    if game.dualScreen then love.graphics.draw(game.bottom,x,y+192,0,.5,.5) end
    love.graphics.pop()
    count=count+1
  end
  local function save(name)
    local data=sheet:newImageData()
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(data:encode("png"):getString())
    f:close()
    data:release() sheet:release()
    print("FORMS",name)
  end
  local function run(n) for _=1,n or 30 do game:update(1/60) end end
  local function key(k,n) game:keypressed(k) game:keyreleased(k) run(n) end
  local function dual(on) game.options.dualScreen=on game:applyOptions() end
  local function begin(party,map,x,z,dir)
    p=Profile.new(0,"Ethan")
    Profile.prepare(p)
    p.map,p.x,p.z,p.dir=map or 33,x or 665,z or 404,dir or "up"
    p.starter=155
    p.bag,p.shoes,p.dex,p.gear=true,true,true,true
    p.party={}
    for i,row in ipairs(party) do
      p.party[i]={species=row[1],form=row[2],level=50,moves=row.moves or {33},ivs={9,9,9,9,9,9},pid=0x12345678,
        item=row.item,fateful=row.fateful,markings=row.markings,ot="Ethan",otId=p.trainerId}
    end
    Roster.prepare(game.cart,p)
    game.player,game.menu,game.pc,game.battle,game.dowsing,game.fieldPanel=p,nil,nil,nil,nil,nil
    game:place()
    game.fade,game.areaTimer=nil,0
    if game.events then game.events.thread=nil end
    return p
  end
  dual(false)

  if wanted("pics") then
    local list={}
    for _,species in ipairs({172,351,386,412,413,421,422,423,479,487,492}) do
      for form=0,Forms.counts[species]-1 do list[#list+1]=Forms.look(species,form) end
    end
    for _,form in ipairs({0,1,5,9,13,17}) do list[#list+1]=Forms.look(493,form) end
    local ui=require("src.core.game4.battle.Widgets").new(game.cart)
    local canvas=love.graphics.newCanvas(12*80,math.ceil(#list/6)*80,{dpiscale=1})
    love.graphics.setCanvas(canvas)
    love.graphics.clear(1,1,1,1)
    for i,look in ipairs(list) do
      local x,y=(i-1)%6*160,math.floor((i-1)/6)*80
      love.graphics.draw(Portrait.get(game.cart,look,false,1,false),x,y)
      love.graphics.draw(Portrait.get(game.cart,look,true,1,false,true),x+80,y)
      ui:icon({species=look%1000,form=math.floor(look/1000),hp=1,maxHp=1},x+64,y+48,0)
    end
    love.graphics.setCanvas()
    sheet=canvas save("pics")
  end

  if wanted("battle") then
    begin({{351,item=234},{421}})
    p.party[1].ability=59
    game:startBattle(492,30,function() end,nil,nil,{form=1})
    local b=game.battle
    for _=1,4000 do
      game:update(1/60)
      if b.phase=="choose" then break end
      if not b.anim and b.timer and b.timer>1 then game:keypressed("z") game:keyreleased("z") end
    end
    open(4,3)
    take()
    b.weather="rain"
    b.actions={}
    b:_settle(function() b:_choose() end)
    for _,n in ipairs({6,8,8,8,10,10,10,20,30,30}) do run(n) take() end
    save("battle")
    run(60)
    open(4,1)
    b.weather=nil b:_choose() run(10)
    b:_select() run(5)
    game.battle=nil
    begin({{351,item=234},{487,1,item=112},{413,2,item=140},{386,3},{492,1},{479,4,item=155}})
    for i,record in ipairs(p.party) do record.capsule=i<3 and 1 or nil end
    game:startBattle(422,30,function() end,nil,nil,{form=1})
    b=game.battle
    for _=1,4000 do game:update(1/60) if b.phase=="choose" then break end end
    take()
    local Panels=require("src.core.game4.battle.Panels")
    b.panel=Panels.new(b.cart,b.player,"party",nil,b) run(5) take()
    key("down",10) key("z",20) take()
    key("z",20) take()
    save("battle-party")
    game.battle=nil
  end

  if wanted("party") then
    begin({{351,item=234,markings=5},{487,1,item=112,markings=63},{413,2,item=140},{386,3},{492,1},{479,4,item=155}})
    open(4,2)
    game.menu=require("src.core.game4.Party").new(game.cart,p,function() game.menu=nil end)
    game.menu.game,game.menu.audio,game.fieldPanel=game,game.audio,true
    run(20) take()
    game.menu=nil
    local Summary=require("src.core.game4.Summary")
    for slot=1,6 do
      game.menu=Summary.new(game.cart,p,p.party,slot,function() game.menu=nil end,{})
      game.menu.game,game.menu.audio=game,game.audio
      run(60) take()
    end
    save("party")
  end

  if wanted("boxes") then
    begin({{351,item=234,markings=5},{487,1,item=112}})
    for i=1,14 do p.box[i]={species=({201,386,413,422,492,479,412})[(i-1)%7+1],form=i%3>0 and i%3 or nil,level=20,moves={33},
      ivs={1,1,1,1,1,1},pid=i*7,markings=i*3%64} end
    Roster.prepare(game.cart,p)
    open(4,2)
    game.pc=require("src.core.game4.field.PC").new(game,function() game.pc=nil end)
    local pc=game.pc
    local function keys(...)
      for _,key in ipairs({...}) do
        pc:action(key)
        for _=1,60 do pc:update(1/60) end
      end
      take()
    end
    keys("select","select")
    keys("z")
    keys("down","down","down","z")
    keys("z","right","z","down")
    keys("down","down","z")
    save("boxes")
    game.pc=nil
  end

  if wanted("bag") then
    begin({{155}})
    for _,row in ipairs({{17,150},{18,3},{19,1},{20,7},{23,2},{24,1},{25,2}}) do Inventory.add(p,row[1],row[2]) end
    for _,id in ipairs({437,466,468,469,470,471,502,450}) do Inventory.add(p,id,1) end
    for _,two in ipairs({false,true}) do
      dual(two)
      open(4,3)
      local bag=require("src.core.game4.Bag").new(game.cart,p,function() game.menu=nil end)
      bag.game,bag.audio=game,game.audio
      game.menu,game.fieldPanel=bag,true
      bag:select(Inventory.pocket(17)) run(10)
      key("z",20) take()
      key("down",10) take()
      for i,action in ipairs(bag.actions) do if action==1 then bag.choice=i end end
      key("z",20) take()
      key("down",5) key("left",5) take()
      key("z",40) run(60) take()
      key("z",10) run(90) take()
      key("z",20)
      key("z",10) for i,action in ipairs(bag.actions or {}) do if action==75 then bag.choice=i end end
      key("z",20) take()
      key("down",10) key("right",10) run(60) take()
      key("z",20) take()
      bag:select(8) run(10) take()
      save(two and "bag-two" or "bag")
      game.menu=nil
    end
    dual(false)
  end

  if wanted("dowsing") then
    for _,two in ipairs({false,true}) do
      dual(two)
      begin({{155}},33,665,404)
      Inventory.add(p,471,1)
      p.registered={471}
      -- Two things lie about, near and far.
      local data=game.events:mapData(p.map)
      data.background=data.background or {}
      table.insert(data.background,{kind=2,id=8250,x=p.x+3,z=p.z})
      table.insert(data.background,{kind=2,id=8251,x=p.x-5,z=p.z-2})
      open(4,2)
      Registered.use(game,1)
      run(3) take() run(20) take()
      local machine=assert(game.dowsing,"no machine")
      -- As if the stylus were held at each of these.
      local held
      local Preferences=require("src.core.game4.Preferences")
      local isDown,position,touch=love.mouse.isDown,love.mouse.getPosition,Preferences.touch
      love.mouse.isDown=function() return held~=nil end
      love.mouse.getPosition=function() return 0,0 end
      Preferences.touch=function() if held then return held[1]*2,held[2]*2 end end
      for _,at in ipairs({{170,100},{128,40},{80,100},{128,150},{160,130}}) do
        held=at
        machine:touch(at[1],at[2])
        run(70) take()
      end
      held=nil
      love.mouse.isDown,love.mouse.getPosition,Preferences.touch=isDown,position,touch
      save(two and "dowsing-two" or "dowsing")
      machine:close(true)
      game.menu=nil
    end
    dual(false)
  end

  if wanted("pad") then
    begin({{155}})
    Inventory.add(p,437,1)
    dual(true)
    open(5,1)
    require("src.core.game4.PalPad").open(game)
    local function press(k,n) game.pc:action(k) run(n or 30) end
    run(30) take()
    press("z",60) take()
    press("right",40) take()
    press("x",40)
    press("down",20) press("down",20) press("z",60) take()
    press("z",40) press("up",20) press("z",60) take()
    save("pad")
    game.pc=nil
    dual(false)
  end

  if wanted("flower") then
    begin({{155},{492,fateful=true}})
    Inventory.add(p,466,1)
    p.registered={466}
    -- Only by day.
    local date=os.date
    os.date=function(format,time)
      local now=date(format,time)
      if format=="*t" and not time then now.hour=12 end
      return now
    end
    open(4,2)
    Registered.use(game,1) run(20)
    key("right",10) take()
    key("z",20) take()
    for _=1,6 do run(35) take() end
    os.date=date
    save("flower")
    game.menu,game.fieldPanel=nil,nil
  end

  if wanted("rotom") then
    local Maps=require("src.core.game4.Maps")
    Maps[403]=Maps.all[403]
    package.loaded["src.core.game4.World"]=nil -- it lists the open maps when it is loaded
    game.world=require("src.core.game4.World").new(game.cart)
    game.scene=require("src.core.game4.Scene").new(game.cart,game.world)
    begin({{479,moves={84,86,109}},{155}},403,10,7,"up")
    game.world:setPlayer(p)
    game:place() game.fade,game.areaTimer=nil,0
    open(4,3)
    run(60) take()
    key("z",60) take()
    for _=1,60 do
      if not game.events.thread then break end
      key("z",25)
      if count<11 and (_%2==0) then take() end
    end
    run(60) take()
    print("FORMS form",p.party[1].form,table.concat(p.party[1].moves," "))
    save("rotom")
  end
  print("heartgold_forms: passed")
end
