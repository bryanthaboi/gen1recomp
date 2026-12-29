local T=require("tests.harness")
local Route=require("src.core.game5.field.Route")
local Field=require("src.core.game5.Field")
local p={map="zone:195",x=16,y=39,dir="up"}
local stone={id="stone:0",model=253,stone=0,kind="stone",x=15,y=39,level=0}
local field={camera=Field.camera}
function field:pose() end
function field:confine(_,x,y) return x,y end
function field:preset() return {scale=1,sine=0.8,cosine=0.6,ground=240,shift=0} end
function field:cell() return 1 end
function field:block() return {grid=0,r={u32=function() return p.y==16 and 0xe0000 or 0 end}} end
function field:actors() return {stone} end
function field:objectAt(_,x,y) if x==stone.x and y==stone.y then return stone end end
local g={mode="field",time=0,field=field,player=p}
function g:walk(dir) self.pushed=dir end
function g:interact() error("touch must dispatch a directional push") end
Route.tap(g,110,79)
T.eq(g.route.goal.stone,0,"select the first dynamic actor")
Route.update(g,1/60)
T.eq(g.pushed,"left","push without interacting")
g.pushed=nil
Route.tap(g,110,79)
stone.x=12
Route.update(g,1/60)
T.check(not g.route and not g.pushed,"cancel a moved target")
p.x,p.y=25,16
stone.x,stone.y,stone.stone,stone.level=24,16,5,1
Route.tap(g,110,74)
T.eq(g.route.goal.stone,5,"the upper stone uses its actual height")
T.finish("Black stone touch")
