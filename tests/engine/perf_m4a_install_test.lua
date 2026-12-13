_G.love = require("tests.love_stub")
local prefix, channels = "a/", {}
package.loaded["src.core.WorkerFs"] = {prefix=function() return prefix end}
local Mix = require("src.core.game3.m4a_mix")
local A = require("src.core.game3.audio")
local function noop() end
love.thread = {
  newThread=function() return {start=noop,wait=noop} end,
  getChannel=function(name)
    channels[name] = channels[name] or {
      clear=function(c) c.items={} end,
      push=function(c,m) table.insert(c.items,m) end,
      pop=function(c) return table.remove(c.items,1) end,
    }
    return channels[name]
  end,
}
local cache = {read=function() return "return {songs={}}" end}
local function install(root,n)
  assert(A.install(cache,{root=root}))
  if not n then assert(A._worker == false) return end
  local items = A._cmdCh.items
  assert(#items == n, "commands " .. #items)
  local m = items[n]
  assert(m.cmd == "install" and m.prefix == prefix and m.root == root and m.sampleRate == Mix.SAMPLE_RATE)
end
install("one",1)
assert(A.playSong(10))
local cmd = A._cmdCh
assert(cmd.items[2].cmd == "play" and cmd.items[3].cmd == "volume")
prefix, Mix.SAMPLE_RATE = "b/", 32000
install("one",4)
install("two",5)
A.shutdown()
install("two",1)
A._statusCh:push({installFailed=true,root="two"})
A.pumpBgm()
assert(A._worker == false and cmd.items[2].cmd == "quit")
A.shutdown()
love.thread.newThread = function() return {start=function() error("start") end} end
install("two")
A.shutdown()
love.thread = nil
install("two")
