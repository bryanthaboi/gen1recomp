-- Mail, the mailbox and the word picker: 376, 377, 426, 428, 493 and 781.
-- Kenya's letter counts as such only with its own words, so a letter the
-- player wrote on the same paper is not taken for it.
local Mail=require("src.core.game4.Mail")

-- The screens lie over the field, and the script goes on when they are gone.
local function covered(s,open)
  s:flush()
  open()
  coroutine.yield("wait",0)
end

return {ops={
  [376]={"OpenMailbox","",run=function(s)
    covered(s,function() require("src.core.game4.mail.Mailbox").open(s.game) end)
  end},
  [377]={"CountMailboxMessages","h",run=function(s,to) s:set(to,#Mail.box(s.cart,s.p)) end},
  [426]={"KenyaCheck","hhb",run=function(s,to,index,kenya)
    s:set(to,Mail.carried(s.cart,s.p,s:get(index),kenya==0))
  end},
  [428]={"MonGiveMail","h",run=function(s,index)
    local mon=s.p.party[s:get(index)+1]
    if mon and Mail.is(mon.item) then Mail.strip(mon) end
  end},
  [493]={"PromptEasyChat","hhh",run=function(s,result,one,two)
    s:set(one,Mail.none)
    s:set(two,Mail.none)
    local picked
    covered(s,function()
      require("src.core.game4.mail.EasyChat").pick(s.game,{},2,function(words) picked=words end)
    end)
    s:set(result,picked~=nil)
    if picked then
      s:set(one,picked[1] or Mail.none)
      s:set(two,picked[2] or Mail.none)
    end
  end},
  [781]={"KenyaCheckPartyOrMailbox","h",run=function(s,to) s:set(to,Mail.kenyaKept(s.cart,s.p)) end},
}}
