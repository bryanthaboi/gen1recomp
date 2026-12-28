-- A save as the Route 33 preview wrote it: before Azalea, badgeSet, the
-- Escape Rope exit, phone calls and hatching existed. Only the player's own
-- progress is listed. Everything else comes from the ROM when it is loaded.
local set = {
  {106,107}, {109}, {111,112}, {115,118}, {120,121}, {153,154}, {156}, {159}, {167}, {238},
  {244}, {283,286}, {372}, {400}, {402,403}, {405,408}, {411,413}, {416,424}, {427}, {429},
  {431}, {445}, {456}, {464}, {467,468}, {470}, {473}, {476,477}, {481,482}, {484}, {487},
  {494,497}, {499,500}, {504}, {507}, {509}, {511}, {513}, {515}, {519,527}, {547}, {551},
  {553}, {559}, {565}, {567,568}, {572}, {574,576}, {578,581}, {584}, {587,589}, {591,599},
  {601}, {612}, {614,617}, {625,626}, {638}, {650}, {663}, {666,684}, {690,692}, {711,712},
  {716}, {725,729}, {732}, {734,736}, {739}, {742,744}, {761}, {764,771}, {776,777}, {780,782},
  {784,786}, {790,791}, {793}, {795}, {805}, {1065}, {1067}, {1081}, {1273}, {2438},
}
local clear = {352,404,409,582,740,741,745,789}
local vars = {
  {0x4020,97}, {0x4021,97}, {0x4072,3}, {0x4073,4}, {0x4074,4}, {0x407E,1}, {0x408C,3},
  {0x408D,1}, {0x40A4,1}, {0x4106,2}, {0x4107,2}, {0x4108,7}, {0x4117,1}, {0x4132,1},
}
local beaten = {
  4, 23, 25, 27, 29, 43, 47, 49, 50, 51, 52, 53, 55, 57, 61, 319, 383, 384, 390,
}

return function(sprite,starter)
  local p={engine="game4",version="heartgold",schema=1,fieldVersion=2,map=37,x=448,z=470,dir="left",
    wins=30,sprite=sprite or 0,name="Tester",trainerId=23516,rivalName="Silver",
    friendName=sprite==97 and "Ethan" or "Lyra",started="Dec 27, 2026",playtime=3600,spawn=28,
    settings={1,0,0,0,0,0},money=6000,badges=1,starter=starter or 155,eggReturned=true,
    towerCleared=true,bag=true,trainerCard=true,canSave=true,optionsButton=true,dex=true,gear=true,
    mapCard=true,shoes=true,saveMoney=true,
    inventory={["17"]=6,["4"]=5,["78"]=1,["239"]=1,["336"]=1,["378"]=1,["397"]=1,["437"]=1,
      ["445"]=1,["465"]=1,["468"]=1,["494"]=2},
    apricorns={["3"]=1,["4"]=1,["6"]=1},trees={},contacts={["0"]=true,["1"]=true,["2"]=true},
    seen={},caught={},taken={["33:8"]=true,["36:12"]=true,["36:16"]=true,["99:5"]=true},
    flags={},vars={},trainers={},box={},party={
      {species=starter or 155,isStarter=true,level=18},{species=175,level=1,egg=true}}}
  for _,range in ipairs(set) do
    for i=range[1],range[2] or range[1] do p.flags[tostring(i)]=true end
  end
  for _,i in ipairs(clear) do p.flags[tostring(i)]=false end
  for _,v in ipairs(vars) do p.vars[tostring(v[1])]=v[2] end
  for _,i in ipairs(beaten) do p.trainers[tostring(i)]=true end
  return p
end
