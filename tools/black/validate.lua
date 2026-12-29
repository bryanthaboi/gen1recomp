-- From the project root, set BLACK_ROM or WHITE_ROM to a verified English dump
-- and run luajit tools/black/validate.lua [--white] [--all] [--strict]. Reads only.
local Cart = require("src.import.gen5.Cart")
local Coverage = require("tools.black.Coverage")
local Version = require("src.core.GameVersion")
local FsIo = require("tests.fs_io")
local all,strict,version=false,false,"black"
for _,option in ipairs(arg) do
  if option=="--all" then all=true
  elseif option=="--strict" then strict=true
  elseif option=="--white" then version="white"
  else error("unknown option "..option) end
end
local function read(path)
  local f=assert(io.open(path,"rb"))
  local bytes=assert(f:read("*a"))
  f:close()
  return bytes
end
local env=version:upper().."_ROM"
local raw=read(assert(os.getenv(env),"set "..env.." to a verified English cartridge"))
assert(#raw==Version.info(version).romSize,"wrong cartridge size")
Version.set(version)
local cart=Cart.open(raw,version)
local function keys(t)
  local out={}
  for k in pairs(t) do out[#out+1]=k end
  table.sort(out)
  return out
end

-- List literal Lua consumers, including paths kept in local constants. This
-- does not infer a read from a comment or claim every member was exercised.
local uses={}
local function use(path,name)
  uses[path]=uses[path] or {}
  uses[path][name]=true
end
local files=FsIo.luaFilesUnder("src/core/game5")
assert(#files>0,"could not list Lua consumers")
files[#files+1]="src/core/Game5.lua"
for _,name in ipairs(files) do
  if not name:find("/native/",1,true) then
    for line in read(name):gmatch("[^\n]+") do
      line=line:gsub("%-%-.*","")
      for path in line:gmatch([=[["'](a/%d/%d/%d)["']]=]) do use(path,name) end
      if line:find("%.menuTables") or line:find(Cart.menuTables,1,true) then use(Cart.menuTables,name) end
      if line:find(":readSound%(") then use(Cart.sound,name) end
    end
  end
end
local missing=0
for _,path in ipairs(keys(uses)) do
  if not Cart.fileFor(path) then
    print("uncached",path,table.concat(keys(uses[path]),", "))
    missing=missing+1
  end
end
for _,path in ipairs(Cart.importPaths) do
  local bytes=cart.read(path)
  assert(Cart.validHeader(path,bytes,#bytes),"invalid archive "..path)
  print("archive",path,Cart.fileFor(path),uses[path] and table.concat(keys(uses[path]),", ") or "(no literal reference)")
end
local out=Coverage.run(cart)
for _,what in ipairs(keys(out.counts)) do print(what,out.counts[what]) end
local diagnostics=0
for _,reason in ipairs(keys(out.issues)) do
  local list=out.issues[reason]
  diagnostics=diagnostics+#list
  print(reason,#list,list[1])
  if all then for i=2,#list do print(reason,"-",list[i]) end end
end
print(version,"diagnostics",diagnostics,"missing archives",missing)
if missing>0 or strict and next(out.issues) then os.exit(1) end
