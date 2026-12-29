-- Common events have their own members and message banks.
local Common={}
local Rewards=require("src.core.game5.script.Rewards")

-- Overlay 10 +0x1b048, searched in this order by +0x3b70.
local ranges={
  {10520,10524,898,462},{10510,10519,897,158},{10500,10509,896,469},{10480,10499,895,427},
  {10470,10479,894,0},{10460,10469,893,422},{10440,10459,892,286},{10435,10439,891,316},
  {10430,10434,890,461},{10425,10429,889,264},{10405,10424,888,261},{10400,10404,887,464},
  {10395,10399,886,348},{10390,10394,885,315},{10380,10389,884,281},{10350,10379,883,159},
  {10330,10349,882,9},{10325,10329,881,282},{10315,10324,880,421},{10310,10314,879,284},
  {10290,10309,878,313},{10280,10289,877,285},{10270,10279,876,257},{10260,10269,875,10},
  {10250,10259,874,158},{10200,10249,873,155},{10130,10149,872,263},{10110,10119,871,424},
  {10105,10109,870,471},{10100,10104,869,470},{10090,10099,868,314},{10000,10089,867,280},
  {9600,9699,866,158},{8000,8799,865,158},{7000,7799,864,283},{5000,6999,863,158},
  {3000,4999,863,158},{2800,2819,862,283},{2500,2799,861,8},{2280,2299,860,425},
  {2260,2279,859,347},{2250,2259,858,260},{2225,2249,857,302},{2200,2224,856,426},
  {2100,2199,855,346},{2000,2099,854,158},
}

function Common.resolve(id)
  for _,row in ipairs(ranges) do
    if id>=row[1] then
      assert(id<=row[2],"unsupported common event "..id)
      return row[3],id-row[1]+1,row[4]
    end
  end
  error("unsupported common event "..id)
end

function Common.run(s,id)
  if Rewards.run(s,id) then return end
  if require("src.core.game5.script.SubwayStop").choose(s,id) then return end
  if (s.member==870 or s.member==869) and (id==2105 or id==2106) then return require("src.core.game5.script.Terminal").walk(s,id==2105) end
  if id>3000 and id<=3615 or id>5000 and id<=5615 then
    return require("src.core.game5.script.Trainers").run(s,id)
  end
  local member,entry,bank=Common.resolve(id)
  assert(member~=864 and member~=865,"unsupported common event "..id)
  return s:common(member,entry,bank)
end
return Common
