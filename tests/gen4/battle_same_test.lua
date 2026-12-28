-- 300 battles played from fixed seeds, compared with what the same seeds
-- showed before: every message, and the HP, status, stat stages and PP of
-- everyone on the field when it was printed. Only a digest is kept here, no
-- text from the game.
-- A change that is meant to alter battles alters these. Look at the ones that
-- changed (HEARTGOLD_BATTLE="wild 12" prints one), and when they are right,
-- HEARTGOLD_BATTLES=record prints the new table.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/battle_same_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold battles from fixed seeds")
local Run=require("tests.gen4.support.battle_run")

local expected={
  wild=[[
    dc789 e55a0 e3788 daed8 e7f9f 5c0c8 436b0 f794f f218e 08e2b 42082 5c8fe 42141 1d8b6 d7127
    bc2ac ea61b b05ba ae45c 42807 c9cab 63309 0001c 26a48 500bf d6186 03993 6a955 f0904 cd9ed
    360ea 064f8 95944 f1fe8 26564 be888 98445 5cec8 61c1f b7cb0 bc4a4 36269 e1ea5 7a2b8 a00da
    58be6 5b428 6a022 6dbdd d59ac b7920 3af80 0bbba aecf9 db571 3cd9e 3eae4 8924a d4ad2 50543
    c2651 c200c 667c4 f05b4 dde71 7f247 efe33 074e1 ad564 1edf2 46354 47e2a 6f98c 4e200 588d3
    37abb 62d6d 29311 2aeb0 24bea fb5a3 e91ac 1c28f 21f97 58645 2820c 915d6 32e61 4a2a1 ca0b2
    03919 f305f 29534 7817d 320d3 2296b 10017 cdf69 5050e 950b7
  ]],
  trainer=[[
    bc809 2e60e 46435 4e398 127fd e95ab 85ec4 8c2d7 8a81a 3fc12 c75bc 1ac1c e79b1 0f8b5 7bfda
    21f46 d01e0 4993c 43503 669dc 03e48 a1c6c 48b1f a21f8 a9cb9 4136a ad78a 5b02b 8f157 e449f
    d0ded 7a22f 54ecc 7a85a fa956 5a6d3 64389 4dda8 0efb9 4dd5c 1650d 7fa91 c54ce 56785 cdf4a
    343be 2516f b8ce6 9fca6 68b9f b92cf 67085 9ae85 38d70 2f4c8 50dba 00113 59a20 95f28 e3856
    2bdca 50de5 f730c e79e3 fa15a 2cd54 d9263 c1e3f 626f8 54563 e0a7b b1a13 eab9b 6d92c 3e771
    73544 c18bd 40c75 76e82 4f3aa 11a3c aeaa6 4e5a5 55b7d f424a aca61 c40ea ac37f 38c97 8f5c7
  ]],
  double=[[
    b9391 3aa46 71d74 9e340 6b7a5 62fca f3f14 1ed3f c4d4e 6d16f 99deb ead8e 75ed1 c57e4 aae7f
    4633b a1abd 7584f 9ed5f c4409 c5f0e 31c02 d399e ec009 06505 bda50 1461c 60b7f 17f47 3ccd5
    10c38 8883b d89ed 4856c 4756b 5a411 9d7fd 7844c 19e19 338da bfa4d ba79a 0aede 95482 9219b
    be77c 856e2 dea42 f0e9b fa578 de1c1 5b108 2576f f9775 0a402 d65ac 2af20 c0d39 ec24c d9f2b
    61f6f bdbb9 36349 e356e f54ab b4480 828fe 9ab83 1a10d 09196 64416 4d170 3568f f8300 3e36d
    5631f b06af c1b6c b8489 ad29c
  ]],
  roamer=[[
    9ba50 5224b 8dc24 ef7ef 0dd39 82a6d 8b76b d12b3 4831c e28b5 4e69f e5bc3 02efe df1f4 d5945
    78713 096e5 a6c08 e7cc2 8fd45 08aa4 3ca0d 23b03 04675 c1b45 675ff 2efca 742f5 ab83e 8dd13
  ]],
}

local path=os.getenv("HEARTGOLD_ROM")
if path and path~="" then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen4.Cart").open(file:read("*a"))
  file:close()
  local kind,seed=(os.getenv("HEARTGOLD_BATTLE") or ""):match("^(%a+) (%d+)$")
  if kind then
    print(table.concat(Run.play(cart,kind,tonumber(seed)),"\n"))
    return
  end
  local record=os.getenv("HEARTGOLD_BATTLES")=="record"
  for _,row in ipairs({{"wild",100},{"trainer",90},{"double",80},{"roamer",30}}) do
    local name,count=row[1],row[2]
    local known,seen={},{}
    for code in (expected[name] or ""):gmatch("%x+") do known[#known+1]=code end
    for i=1,count do
      local lines=Run.play(cart,name,i)
      T.check(not lines.failed,name.." battle "..i.." plays to its end: "..tostring(lines.failed))
      seen[i]=("%05x"):format(Run.digest(lines)%2^20)
      if not record then T.eq(seen[i],known[i],name.." battle "..i.." is the same as before") end
    end
    if record then
      print("  "..name.."=[[")
      for i=1,count,15 do print("    "..table.concat(seen," ",i,math.min(count,i+14))) end
      print("  ]],")
    end
  end
end
T.finish()
