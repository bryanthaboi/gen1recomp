local T=require("tests.harness").suite("Black reference validation")
local Coverage=require("tools.black.Coverage")
local Commands=require("src.core.game5.script.Commands")
local function words(...)
  local b={}
  for i,n in ipairs({...}) do b[i]=string.char(n%256,math.floor(n/256)%256) end
  return table.concat(b)
end
local function zeros(n) return string.rep("\0",n) end
local function script(...) return words(2,0,0xfd13,...) end
local function fixture()
  local data={
    ["a/0/1/0"]={words(65535,0,0,0,0,0,0,0)},
    ["a/0/1/2"]={words(0,0,0,0,1,0,0,0,0,0,0,0)..zeros(24)},
    ["a/0/4/8"]={zeros(4)},
    ["a/0/0/9"]={words(0,0,1,1,0,0)},
    ["a/2/2/9"]={""}, ["a/0/0/3"]={""},
    ["a/1/2/5"]={words(4,0,0,0)},
    ["a/0/5/7"]={script(0x85,1,0,0,2),words(1,2,0,0,0x4000,1,1,0)},
    ["a/0/9/2"]={"",words(0,256)..zeros(16)},
    ["a/0/9/3"]={"",words(0,10,1,0)},
    ["a/1/2/6"]={zeros(232)}, ["a/0/1/6"]={"",""},
  }
  data["a/0/5/7"][867]=words(8,0,0,0,0,0,0xfd13,0x04,2,0,0x02,0x23,565,0x05)
  local cart={maxSpecies=1}
  function cart:archive(path) return {count=#assert(data[path],path)} end
  function cart:member(path,id) return assert(data[path][id+1],"missing member") end
  return cart,data
end
local cart,data=fixture()
local out=Coverage.run(cart)
T.same(out.issues,{},"valid script, conditional hook and trainer")
T.eq(out.counts["trainer teams"],1,"referenced team")
T.eq(out.counts["encounter tables"],1,"referenced area")
data["a/0/5/7"][1]=script(0x85,2,0,0,0x04,2,0,0x02,0xf00d,0xc2,2,0,0,0)
data["a/0/5/7"][2]=words(4,2,0,0)
data["a/1/2/5"][1]=words(24,0,0,1,4,0,0,0,0,0,0,1,1,0)
data["a/1/2/6"][1]=zeros(231)
local issues=Coverage.run(cart).issues
for _,reason in ipairs({"missing trainer","missing local event","unsupported opcode 0xF00D",
    "Missing Black warp destination","unknown encounter format"}) do
  T.check(issues[reason] and #issues[reason]==1,reason)
end
T.check(not issues["missing zone"],"unknown operands are never treated as another command")
data["a/0/5/7"][1]=script(0x1e,0xfffa,0xffff)
data["a/0/5/7"][2]=words(8,0,0,0)
data["a/1/2/6"][1]=string.char(1)..zeros(231)
issues=Coverage.run(cart).issues
T.check(not issues["invalid script target"],"self-loop terminates safely")
T.check(issues["unknown hook format"],"invalid hook")
T.eq(#issues["invalid encounter species"],12,"all enabled encounter slots")
data["a/0/5/7"][1]=script(0x04,0)
T.check(Coverage.run(cart).issues["truncated operands"],"short relative target")
data["a/0/5/7"][1]=script(0x1c,2000,0xbe,3,7,5,0,0x1d)
data["a/1/2/5"][1]=words(24,0,0,1,65535,65535,0,0,0,0,0,1,1,0)
out=Coverage.run(cart)
issues=out.issues
T.eq(out.counts["scripted anchors"],1,"dynamic warp sentinel")
T.check(not issues["Missing Black warp destination"],"a sentinel is not a door")
T.check(issues["unknown script format"][1]:find("common=2000 script=854"),"follow the common member")
T.check(issues["missing zone"],"invalid script warp after common call")
data["a/0/5/7"][1]=script(0x13f,0x143,0,0,0,0,0,0,0,0,0,0,0,0x6d,0,0,0,0,0,0x25f,0x1234)
T.check(Coverage.run(cart).issues["unsupported opcode 0x1234"],"camera and actor operands are skipped")
for op in pairs(Commands) do
  T.check(Coverage.width[op],("operand width of 0x%04X"):format(op))
end
for op in pairs(Coverage.width) do
  T.check(Commands[op],("handler for 0x%04X"):format(op))
end
data["a/0/5/7"][1]=script(0x18f,0,0,0,0,0,0,0,0,2)
issues=Coverage.run(cart).issues
T.check(issues["unsupported owner of 0x018F"],"a command outside the zone its handler accepts")
data["a/0/5/7"][1]=script(0x1c,2108,2)
data["a/0/5/7"][856]=words(34,0,30,0,26,0,22,0,18,0,14,0,10,0,6,0,2,0,0xfd13,0x1234)
issues=Coverage.run(cart).issues
T.check(issues["unsupported opcode 0x1234"][1]:find("common=2108 script=855"),"scan inside a common event")
data["a/0/5/7"][1]=script(0x1c,1999,2)
T.check(Coverage.run(cart).issues["unsupported common event 1999"],"unknown common event")
data["a/0/5/7"][1]=script(0x85,0x8021,0,0,2)
T.check(Coverage.run(cart).issues["dynamic trainer"],"unknown trainer variable is still reported")
data["a/0/5/7"][1]=script(0x85,0x8022,0,0,2)
T.check(Coverage.run(cart).issues["missing roster"],"missing city resident data fails the scan")
data["a/0/5/7"][1]=script(0x64,0xff,2,0,2)..words(1,1):rep(33)..words(0xf1,1,254,0)
T.check(Coverage.run(cart).issues["unsupported movement 0xF1"],"check movements beyond record 32")
data["a/0/5/7"][1]=script(0x64,0xff,2,0,2,1,1)
T.check(Coverage.run(cart).issues["unterminated movement"],"missing movement end marker")

-- A Musical performance calls the backstage scripts directly. The scanner
-- must follow their operands, even in an entry reached from a native desk.
cart,data=fixture()
data["a/0/1/2"][1]=words(0,0,0,156,1)..zeros(38)
data["a/0/5/7"][157]=script(0x16b,20,0,0,0x8010,0x169)..string.char(0x27)..words(0,0x8021,0xf00d)
out=Coverage.run(cart)
T.check(not out.counts["native entries"],"the stage uses the script runner")
T.check(not out.issues["unsupported owner of 0x016B"] and not out.issues["unsupported owner of 0x0169"],
  "backstage commands belong to member 156")
T.check(out.issues["unsupported opcode 0xF00D"][1]:find("script=156 entry=1"),"follow the backstage script")
T.finish()
