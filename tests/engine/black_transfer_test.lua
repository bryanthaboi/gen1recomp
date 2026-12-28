-- Decoded test records only. Never open a player's profile.
local ffi=require("ffi")
require("src.core.game5.native.Client").bind()
local Donor=require("src.core.game5.native.Donor")
local Serializer=require("src.core.SaveSerializer")
local T=require("tests.harness").suite("Black local donor")
local fixtureData=require("tests.black.donor_fixture")
local little,fixture=fixtureData.little,fixtureData.box
local curve={}
for i=0,100 do curve[i+1]=little(i^3,4) end
local cart={member=function(_,path)
  if path=="a/0/1/6" then return string.rep("\0",22) end
  assert(path=="a/0/1/7")
  return table.concat(curve)
end}
local hg={schema=1,engine="game4",version="heartgold",name="LYRA",sprite=97,trainerId=1234,
  party={{species=155}},box={
    {species=19,pid=0xfeeeeeee,level=22,ball=495,moves={33,39},ppUps={["33"]=3},
     nickname="Rémy",ivs={1,2,3,4,5,6},item=123},
    {species=172,egg=true},{species=25,form=1,level=1,pid=0,moves={84}},
    {species=158,pid=7,level=8,moves={33,57}},
    {species=251,pid=112233,level=50,moves={93,105},fateful=true},
    {species=22,pid=0,level=17,ot="REED",otId=0,otGender=0,moves={33}},
  }}
local function source(mode)
  return Donor.read(cart,Serializer.encode(hg),"lua",mode or 1)
end
local box=assert(source())
T.eq(#box,6,"only boxed entries")
T.eq(box[1].record.pid,0xfeeeeeee,"personality")
T.eq(box[1].record.ball,20,"Heavy Ball item to capture ball")
T.eq(box[1].record.ot_gender,1,"original Trainer gender")
T.eq(box[1].record.nickname[2],233,"accented nickname")
T.eq(box[1].record.pp_ups[1],3,"PP Ups keyed by move")
T.eq(box[1].record.ivs[4],4,"Speed IV")
T.check(box[1].held and box[1].record.item==nil,"leave item with donor")
for i=2,4 do T.check(box[i].reason and not box[i].record,"excluded box member "..i) end
T.eq(box[5].record.fateful,0,"an HG profile is not an event export")
T.eq(box[6].record.ot_id,0,"legitimate zero Trainer ID")
T.eq(box[6].record.ot_gender,0,"traded Trainer gender")
T.check(source(2)[5].reason,"no event made from a profile")
T.check(not Donor.read(cart,"return os.exit(1)","lua",1),"no evaluation")
T.check(not Donor.read(cart,"return {}","lua",1),"unrelated save")
T.check(not Donor.read(cart,"","sav",1),"no raw saves")
T.check(not Donor.read(cart,string.rep("x",Donor.limit+1),"lua",1),"file size cap")
T.check(not Donor.read(cart,string.rep("\0",136),"pk4",2),"empty record")

local data=fixture(251,112233,true,93)
local events=assert(Donor.read(cart,data,"pk4",2))
local mon=events[1].record
T.eq(mon.species,251,"decoded species")
T.eq(mon.level,50,"level from experience")
T.eq(mon.experience,125001,"progress to next level")
T.eq(mon.ot_gender,1,"exported gender")
T.eq(events[1].ot,"TE","original Trainer")
T.eq(mon.nickname[2],233,"exported nickname")
T.eq(mon.pp_ups[1],2,"PP Ups preserved")
T.eq(mon.ivs[1],31,"IV byte order")
T.eq(mon.evs[4],200,"EV byte order")
T.eq(mon.contest[4],47,"Smart condition")
T.eq(mon.ribbons[2],0x92345678,"Hoenn ribbons")
T.eq(mon.ribbons[3],0x90001,"contest ribbons")
T.eq(mon.ball,16,"HGSS ball")
T.check(not Donor.read(cart,data:sub(1,135).."\1","pk4",2),"bad checksum")
T.check(not Donor.read(cart,fixture(251,112233,false,93),"pk4",2),"ordinary Celebi")
T.check(not Donor.read(cart,fixture(251,1234,true,93),"pk4",2),"shiny Celebi")
T.check(not Donor.read(cart,fixture(243,112233,true,93),"pk4",2),"ordinary Raikou")
T.check(Donor.read(cart,fixture(243,1234,true,93),"pk4",2),"event beast")
T.check(not Donor.read(cart,fixture(19,1234,false,250),"pk4",1),"HGSS Whirlpool")
T.check(Donor.read(cart,fixture(19,1234,false,250,10),"pk4",1),"Diamond Whirlpool")
T.check(not Donor.read(cart,fixture(19,1234,false,432,12),"pk4",1),"Platinum Defog")
local req=ffi.new("BlackInput")
Donor.write(req,{box[1],events[1]},42)
T.eq(req.donor_count,2,"batch size")
T.eq(req.donor[0].pid,0xfeeeeeee,"unsigned personality")
T.eq(req.donor[1].moves[1],105,"moves written")
T.eq(req.donor[1].nickname[2],0,"nickname terminated")
T.eq(req.donor[1].ribbons[1],0x92345678,"unsigned ribbons")
T.eq(req.donor_score,42,"Lab score")
T.check(not pcall(Donor.write,req,{box[1],box[1]},42),"duplicate offer")
T.eq(req.donor_action,0,"failed batch cleared action")
Donor.write(req,{},0)
T.eq(req.donor[0].species,0,"empty batch cleared data")
T.eq(req.donor_action,1,"deliberate empty offer")
T.finish()
