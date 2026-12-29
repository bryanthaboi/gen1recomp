local T=require("tests.harness").suite("Black Xtransceiver")
local source=os.getenv("BLACK_ROM")
if not source then
  print("Black Xtransceiver checks skipped (set BLACK_ROM)")
  T.finish()
  return
end
love=love or require("tests.love_stub")
local Cart=require("src.import.gen5.Cart")
local Game5=require("src.core.Game5")
local file=assert(io.open(source,"rb"))
local cart=Cart.open(file:read("*a"))
file:close()

local g=Game5.new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
g.player.name="Hero"

local function call(id)
  local seen={lines={}}
  g:event(function()
    local C=require("src.core.game5.script.Commands")
    C[0x155]({g=g,app=true,value=function() return id end})
  end)
  for _=1,6000 do
    if not g.script then break end
    local stage=g.stage
    if stage then
      seen.stage=stage
      if g.mode=="dialogue" and g.page~=seen.page then
        seen.page=g.page
        seen.lines[#seen.lines+1]={who=stage.speaker,top=g.textTop,text=table.concat(g.page," ")}
      end
    end
    if g.mode=="dialogue" and not g:printing() then g:press("a") else g:update(1/60) end
  end
  return seen
end

local four=call(1)
T.check(not g.script and not g.stage,"the call ends and gives the field back")
T.check(four.stage and not four.stage.wide,"the first call shows four callers")
local who={}
for _,line in ipairs(four.lines) do if who[#who]~=line.who then who[#who+1]=line.who end end
T.eq(table.concat(who," "),"0 1 0 1 0","the callers of the first call take turns")
T.eq(four.stage.panels[3].name,"Hero","the player has the last panel")

local two=call(2)
T.check(two.stage.wide and not two.stage.panels[2],"Mom's call shows two callers side by side")

local top
for id=3,6 do
  local seen=call(id)
  T.check(#seen.lines>0 and not g.stage,"call "..id.." plays to its end")
  for _,line in ipairs(seen.lines) do
    if (line.who>=2)~=(line.top==true) then top=line end
  end
end
T.check(not top,"the words stay clear of the caller")

g.player.gender="girl"
local girl=require("src.core.game5.Xtransceiver").new(g,1)
T.check(girl.panels[3].picture==26,"a girl sees herself in the last panel")
T.finish()
