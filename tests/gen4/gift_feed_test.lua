-- luajit tests/gen4/gift_feed_test.lua
local T=require("tests.harness").suite("DS giveaway feed")
local eq,same=T.eq,T.same
local GiftFeed=require("src.online.GiftFeed")
eq(GiftFeed.PUBKEY,"2cecc61cc4d4ea70fc6802a66643e659a0f2c344eec6391ccf20b434ab280ffd","the server's key")
eq(require("src.core.game3.mystery_gift").GIFT_PUBKEY,GiftFeed.PUBKEY,"the same as before DS games")

local KEY="5c4e54e1cea85f8aed3df729648dec54c6b6f5264fd11a9adb2188ef22491ee0"
local BODY=[==[{"v":1,"payload":"{\"gifts\":[{\"about\":\"é\",\"id\":54,\"item\":536,\"key\":\"hgss_54\",\"kind\":3,\"route\":\"wfc\",\"text\":\"A stone.\",\"title\":\"The Enigma Stone!\"}],\"issued\":5,\"kind\":\"ds\",\"v\":1,\"version\":\"heartgold\"}","sig":"7a13490fff93b89ecbf0c1deec2b1723e6eb496b1871bc56c927cb1f153cb2456eb78127fa36eccb202e7cfb96883d261e84cc380b6ef45fbcf47fc7598ca20b","key":"5c4e54e1cea85f8aed3df729648dec54c6b6f5264fd11a9adb2188ef22491ee0"}]==]
local OTHER=[==[{"v":1,"payload":"{\"gifts\":[{\"about\":\"é\",\"id\":54,\"item\":536,\"key\":\"hgss_54\",\"kind\":3,\"route\":\"wfc\",\"text\":\"A stone.\",\"title\":\"The Enigma Stone!\"}],\"issued\":5,\"kind\":\"gen3\",\"v\":1,\"version\":\"heartgold\"}","sig":"032a338fa85555977e24fb69226266e3a5771851a4e69af893f064c92bc9295bd484a12142790a64d0f7bc1ce0329238dfe68fe42080873ed410eabc5afc3b04","key":"5c4e54e1cea85f8aed3df729648dec54c6b6f5264fd11a9adb2188ef22491ee0"}]==]
local function transport(reply,wait)
  local t={released=0,canceled=0}
  function t:begin(request) self.request=request;return 1 end
  function t:poll()
    if (wait or 0)>0 then wait=wait-1;return {status="pending"} end
    return reply
  end
  function t:release() self.released=self.released+1 end
  function t:cancel() self.canceled=self.canceled+1 end
  return t
end
local function ask(reply,version,wait)
  local t=transport(reply,wait)
  local job=GiftFeed.fetch(version or "heartgold",{transport=t})
  local status,value
  repeat status,value=GiftFeed.poll(job) until status~="pending"
  return status,value,t
end
local function body(text) return {status="ok",code=200,body=text} end

eq(select(2,ask(body(BODY))),"bad_signature","not signed by our server")
GiftFeed.PUBKEY=KEY
local status,gifts,t=ask(body(BODY),nil,3)
same({status,#gifts,gifts[1].item,gifts[1].title},{"ok",1,536,"The Enigma Stone!"},"the gifts that are on")
eq(t.request.url:match("/gifts/ds.*$"),"/gifts/ds?version=heartgold","asks for its game")
eq(t.released,1,"and lets go of the request")
eq(select(2,ask(body(BODY),"black")),"bad_feed","not a feed for another game")
eq(select(2,ask(body(OTHER))),"bad_feed","not another kind of feed")
eq(select(2,ask(body((BODY:gsub("536","535"))))),"bad_signature","nor a changed one")
eq(select(2,ask({status="ok",code=404,body="{}"})),"server","an older server")
eq(select(2,ask({status="ok",code=503,body='{"error":"gifts_unsigned"}'})),"server","one without a key")
eq(select(2,ask({status="error",err="no route"})),"offline","no connection")
local slow=transport(body(BODY),9)
local job=GiftFeed.fetch("heartgold",{transport=slow})
GiftFeed.poll(job)
GiftFeed.cancel(job)
same({slow.canceled,slow.released,(GiftFeed.poll(job))},{1,1,"error"},"can be stopped")
T.finish()
