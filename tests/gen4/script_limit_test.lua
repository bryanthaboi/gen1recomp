-- A script that never waits is stopped, but whoever answers a question can go
-- round in one for as long as they like: the Move Deleter asks for another
-- Pokémon every time the one chosen knows a single move.
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then print("script_limit_test: skipped, set HEARTGOLD_ROM");return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Profile=require("src.core.game4.Profile")
local Script=require("src.core.game4.field.Script")
local p=Profile.new(0,"Ethan")
p.map,p.flags,p.vars,p.party=291,{},{},{{species=7,level=5,moves={33}}}
local game=setmetatable({player=p,events={},cart=cart,dialogue=require("src.core.game4.Dialogue").new(cart)},
  {__index=function() return function() end end})
local thread=coroutine.create(function() Script.new(game):execute(1) end)
local asked,kind,value=0
repeat
  local ok,what,_,prompt=coroutine.resume(thread,value)
  assert(ok,("After %d answers: %s"):format(asked,tostring(what)))
  kind,value=what,nil
  if kind=="party" then asked=asked+1;value=asked<1000 and 0 or 255
  elseif kind=="text" and prompt then value=true end
until coroutine.status(thread)=="dead"
assert(asked==1000,"The Move Deleter asked "..asked.." times")
print("script_limit_test: ok")
