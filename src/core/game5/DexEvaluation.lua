-- Lab evaluations read the Pokédex, leaving dialogue, fanfares and
-- one-time rewards to the original common event (member 884, bank 281).
local Binary=require("src.import.gen5.Binary")
local Evaluation={}

-- Overlay 21 +0x2ded0 selects the first inclusive upper bound. The
-- fallback row repeats the last ordinary message even for a higher
-- count when some of the species required for completion are missing.
-- Tables at 0x021d992c, 0x021d9904 and 0x021d98dc respectively.
local reports={
  {first=34,complete=50,limits={39,79,119,159,199,249,299,349,399,449,499,549,599,614,629,633}},
  {first=4,complete=13,limits={14,24,39,59,89,114,134,144,149}},
  {first=21,complete=30,limits={29,49,69,89,104,119,134,144,149}},
}

-- ARM9 0x0209de20 and 0x0209de2c. Optional species still contribute
-- to the number displayed, but cannot substitute for a required entry.
local optional={}
for _,id in ipairs({494,645,646,647,648,649,151,251,385,386,489,490,491,492,493}) do
  optional[id]=true
end

function Evaluation.report(g,mode)
  local report=assert(reports[mode],"unsupported Pokédex evaluation")
  local p=g.player
  local records=mode==2 and p.seen or p.caught
  -- 0x0200cf08 uses the currently unlocked list for the reported total.
  -- Its completion check (0x0200d298) always uses the national list.
  local national=mode==1 and p.nationalDex==true
  local regional=not national and Binary.reader(g.cart:member("a/0/1/6",668))
  local count,required=0,0
  for id=1,649 do
    if records[tostring(id)]==true then
      local localEntry=national or regional.u16(2*id)~=999
      if localEntry then count=count+1 end
      if (mode==1 or localEntry) and not optional[id] then required=required+1 end
    end
  end
  if required>=(mode==1 and 634 or 150) then return report.complete,count,true end
  for i,limit in ipairs(report.limits) do
    if count<=limit then return report.first+i-1,count,false end
  end
  return report.complete-1,count,false
end

function Evaluation.install(C)
  C[0x1ce]=function(s)
    local dest,mode=s:word(),s:value()
    local _,_,complete=Evaluation.report(s.g,mode)
    s:write(dest,complete and 1 or 0)
  end
  C[0x1cf]=function(s)
    local mode,message,total=s:value(),s:word(),s:word()
    local id,count=Evaluation.report(s.g,mode)
    s:write(message,id)
    s:write(total,count)
  end
end

function Evaluation.run(s,id)
  if id<10380 or id>10382 then return false end
  s:common(884,id-10379,281)
  return true
end

return Evaluation
