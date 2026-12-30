-- Calls in a scene, rematches and what contacts give: 142, 216, 430, 431, 460
-- to 462, 613, 614 and 811 to 813.
local Calls=require("src.core.game4.Calls")
local Phone=require("src.core.game4.field.Phone")
local Trainer=require("src.core.game4.battle.Trainer")

-- The call itself, in the message window. A script has set the caller (430),
-- or it is a forced call. The rings (2168) are over by now.
local function talk(s)
  local how
  if s.caller then how={contact=s.caller,incoming=true,scripted=2,script=s.callIndex}
  else how=Phone.incoming(Phone.forced(s.game)) end
  s.caller,s.callIndex=nil,nil
  -- The script has faded the field out for this.
  if s.game.shade then s.game.shade.under=true end
  local call=Calls.new(s.cart,s.p,how,s.game.dialogue)
  local event=call:next()
  while event do
    if event.menu then event=call:next(s:flush(true) and 1 or 2)
    else
      s:message(event.bank,event.index,call.vars)
      event=call:next()
    end
  end
  s:flush()
  s.game:effect(2170)
end

return {ops={
  [142]={"GetPhoneBookRematch","hh",run=function(s,contact,to)
    contact=s:get(contact)
    -- Kenji only fights by day.
    local away=contact==16 and Calls.time(os.date("*t").hour)~=1
    s:set(to,away and 0 or Phone.rematch(s.cart,s.p,contact))
  end},
  -- Which of a trainer's lines open a rematch. Two trainers have one each.
  [216]={"GetRematchMsgParams","hhh",run=function(s,intro,after,alone)
    local double=Trainer.isDouble(s.cart,s.object.trainer)
    s:set(intro,not double and 17 or s.object.partner and 19 or 18)
    s:set(after,0)
    s:set(alone,not double and 0 or s.object.partner and 10 or 6)
  end},
  [430]={"SetPhoneCall","hhh",run=function(s,caller,_,index) s.caller,s.callIndex=s:get(caller),s:get(index) end},
  [431]={"RunPhoneCall","",run=talk},
  [460]={"LoadPhoneDat","hh",run=function(s,trainer,to)
    s.contact=Calls.trainer(s.cart,s:get(trainer))
    s:set(to,s.contact and s.contact.id or 255)
  end},
  [461]={"GetPhoneContactMsgIds","bhh",run=function(s,index,bank,message)
    s:set(bank,s.contact and s.contact.bank or 0)
    s:set(message,s.contact and (index>4 and 0 or index)+1 or 0)
  end},
  [462]={"ClearPhoneRematchSeeking","h",run=function(s,contact) Calls.seek(s.p,s:get(contact),false) end},
  [613]={"GetPhoneContactRandomGiftBerry","h",run=function(s,to)
    s:set(to,s.contact and Calls.present(s.contact.gift) or 0)
  end},
  [614]={"GetPhoneContactGiftItem","h",run=function(s,to)
    local id=s.contact and s.contact.id
    s:set(to,id and Calls.gift(s.p,id) or 0)
    if id then Calls.setGift(s.p,id,0) end
  end},
  -- Mom's parcels, at the counter of a Poké Mart.
  [811]={"PeekMomGift","hh",run=function(s,item,count)
    local parcel=Calls.parcels(s.p)[1]
    if parcel then s:set(item,parcel[1]) end
    s:set(count,parcel and parcel[2] or 0)
  end},
  [812]={"PopMomGift","",run=function(s) table.remove(Calls.parcels(s.p),1) end},
  [813]={"MomGiftCheck","h",run=function(s,to) s:set(to,#Calls.parcels(s.p)>0) end},
}}
