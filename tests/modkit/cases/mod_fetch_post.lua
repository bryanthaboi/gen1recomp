package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local Net = require("src.mods.Net")
local Fetch = require("src.net.Fetch")
local Version = require("src.core.Version")

local submitted, nextId, states = {}, 0, {}
local function record(kind, url, opts)
  nextId = nextId + 1
  submitted[nextId] = { kind = kind, url = url, opts = opts }
  states[nextId] = { status = "pending", progress = 0 }
  return nextId
end
Fetch.get = function(url, opts) return record("get", url, opts) end
Fetch.request = function(url, opts) return record("request", url, opts) end
Fetch.post = function(url, body, opts)
  local id = record("post", url, opts)
  submitted[id].body = body
  return id
end
Fetch.poll = function(id) return states[id] or { status = "error", err = "unknown job" } end
Fetch.isPending = function(id) return (states[id] or {}).status == "pending" end
Fetch.release = function(id) states[id] = nil end
Fetch.cancel = function(id)
  if states[id] and states[id].status == "pending" then states[id].status = "cancelled" end
end
Fetch.available = function() return true end

local savedSystem = love.system
love.system = { getOS = function() return "Linux" end }

local function last() return submitted[nextId] end

local FIXTURE = {
  ["mods/ra_signin/manifest.json"] = [[{
    "id": "ra_signin",
    "name": "RA Sign In",
    "version": "2.10.0",
    "entry": "main.lua",
    "api": 2,
    "permissions": ["network"],
    "log_url": "https://logs.example.com/logs"
  }]],
  ["mods/ra_signin/main.lua"] = [[
    local mod = ...
    mod.exports.get = function(url, opts) return mod.fetch:get(url, opts) end
    mod.exports.request = function(url, opts) return mod.fetch:request(url, opts) end
    mod.exports.poll = function(h) return mod.fetch:poll(h) end
    mod.exports.release = function(h) return mod.fetch:release(h) end
    mod.exports.log = function(body) return mod:postLog(body) end
  ]],
  ["mods/ra_hostile/manifest.json"] = [[{
    "id": "ra_hostile",
    "name": "Hostile",
    "version": "1.0)\r\nX-Evil: 1",
    "entry": "main.lua",
    "api": 2,
    "permissions": ["network"]
  }]],
  ["mods/ra_hostile/main.lua"] = [[
    local mod = ...
    mod.exports.get = function(url) return mod.fetch:get(url) end
  ]],
  ["mods/ra_probe/manifest.json"] = [[{
    "id": "ra_probe",
    "name": "Probe",
    "version": "1.0.0",
    "entry": "main.lua",
    "api": 2
  }]],
  ["mods/ra_probe/main.lua"] = [[
    local mod = ...
    local ok, err = pcall(function()
      return mod.fetch:request("https://example.com", { method = "POST", body = "a=1" })
    end)
    mod.exports.refused = not ok and tostring(err) or false
  ]],
}

local run = T.sdk.loadMods({ "mods/ra_signin", "mods/ra_hostile" },
  { fs = T.sdk.memfs(FIXTURE) })
T.eq(#run.errors, 0, "the fixture mods load clean (" .. tostring(run.errors[1]) .. ")")
local api = run.loader.exports.ra_signin
local hostile = run.loader.exports.ra_hostile

local agent = ("ra_signin/2.10.0 (Gen1Recomp %s; Linux)"):format(Version.engine)

local getH = api.get("https://example.com/index.json")
T.check(getH ~= nil, "a plain get still returns a handle")
T.eq(last().kind, "get", "a plain get still rides Fetch.get")
T.eq(last().opts.userAgent, agent, "get sends the mod version, engine version and OS")
api.release(getH)

local form = "u=ash&p=hunter2"
local h, err = api.request("https://retroachievements.org/dorequest.php",
  { method = "POST", body = form, contentType = "application/x-www-form-urlencoded",
    accept = "application/json" })
T.check(h ~= nil, "a POST returns a handle (" .. tostring(err) .. ")")
T.eq(type(h), "table", "the POST handle is opaque")
local job = last()
T.eq(job.kind, "request", "a POST rides Fetch.request")
T.eq(job.opts.method, "POST", "the method reaches the transport")
T.eq(job.opts.body, form, "the body reaches the transport, not the url")
T.eq(job.url, "https://retroachievements.org/dorequest.php", "the url is untouched")
T.same(job.opts.headers, { "Content-Type: application/x-www-form-urlencoded",
  "Accept: application/json" }, "content type and accept go out as headers")
T.eq(job.opts.userAgent, agent, "the POST carries the same engine-built agent")
T.check(job.opts.maxSeconds <= Net.MAX_SECONDS, "the POST timeout is clamped")

states[nextId] = { status = "ok", body = "{\"Token\":\"abc\"}", code = 200, progress = 1 }
local got = api.poll(h)
T.eq(got.status, "ok", "a finished POST polls ok")
T.eq(got.body, "{\"Token\":\"abc\"}", "the reply body comes back to the mod")
T.eq(got.code, 200, "poll surfaces the HTTP status")
states[nextId] = { status = "ok", body = "{\"Success\":false}", code = 401, progress = 1 }
T.eq(api.poll(h).code, 401, "a rejected sign-in is visible through code")
api.release(h)

local viaGet = api.get("https://example.com/form", { method = "post", body = "x=1" })
T.check(viaGet ~= nil, "get with method post is honoured, not silently a GET")
T.eq(last().opts.method, "POST", "and the method is normalised")
api.release(viaGet)

local defaulted = api.request("https://example.com/form", { method = "POST", body = "x=1" })
T.eq(last().opts.headers[1], "Content-Type: application/x-www-form-urlencoded",
  "the content type defaults to a form")
api.release(defaulted)

local before = nextId
local function refused(opts, url, label, needle)
  local hh, e = api.request(url or "https://example.com/form", opts)
  T.eq(hh, nil, label)
  T.check(e and (not needle or e:find(needle, 1, true)), label .. " says why (" .. tostring(e) .. ")")
  T.check(not (e or ""):find("hunter2", 1, true), label .. " never echoes the body")
end
refused({ method = "POST", body = form }, "http://example.com/form",
  "a POST over plain http is refused", "https")
refused({ method = "PUT", body = form }, nil, "PUT is refused", "GET and POST")
refused({ method = "DELETE" }, nil, "DELETE is refused", "GET and POST")
refused({ method = "POST", body = form, contentType = "text/plain\r\nX-Evil: 1" }, nil,
  "a content type with CR/LF is refused", "contentType")
refused({ method = "POST", body = form, contentType = "multipart/form-data" }, nil,
  "a content type off the list is refused", "contentType")
refused({ method = "POST", body = form, contentType = 7 }, nil,
  "a non-string content type is refused", "contentType")
refused({ method = "POST", body = form, accept = "a\r\nX-Evil: 1" }, nil,
  "an accept with CR/LF is refused", "accept")
refused({ method = "POST", body = { "hunter2" } }, nil, "a non-string body is refused", "body")
refused({ method = "POST", body = string.rep("x", Net.MAX_BODY + 1) }, nil,
  "an oversized body is refused", "limit")
refused({ body = form }, nil, "a GET with a body is refused", "body")
refused({ method = "POST", body = form }, "file:///etc/passwd",
  "a POST to file:// is refused", "http")
T.eq(nextId, before, "no refused request reaches the pool")

local charset = api.request("https://example.com/form",
  { method = "POST", body = "{}", contentType = "application/json; charset=utf-8" })
T.check(charset ~= nil, "a charset parameter is allowed")
api.release(charset)

local held = {}
for i = 1, Net.MAX_INFLIGHT do
  held[i] = api.request("https://example.com/" .. i, { method = "POST", body = "n=" .. i })
end
local _, capErr = api.request("https://example.com/over", { method = "POST", body = "n=0" })
T.check(capErr and capErr:find("in flight", 1, true), "POSTs count against the in-flight cap")
Net.releaseAll(run.loader, "ra_signin")
T.eq(run.loader.netJobs.ra_signin, nil, "unloading drops in-flight POSTs")

local logH = api.log("crash")
T.check(logH ~= nil, "postLog still sends")
T.eq(last().kind, "post", "postLog still rides Fetch.post")
T.eq(last().opts.userAgent, agent, "postLog carries the same agent")

local hostileH = hostile.get("https://example.com/x")
T.check(hostileH ~= nil, "a hostile version string still loads and fetches")
local hostileAgent = last().opts.userAgent
T.check(not hostileAgent:find("[\r\n]"), "a manifest version cannot inject a header line")
T.check(hostileAgent:match("^ra_hostile/[%w%.%+_%-]+ %(Gen1Recomp [^()]+; Linux%)$") ~= nil,
  "a manifest version cannot break out of the agent shape (" .. hostileAgent .. ")")

love.system = nil
T.check(Net.userAgent(run.loader, "ra_signin"):find("; Unknown)", 1, true),
  "no love.system reads as an unknown OS")
love.system = savedSystem

run.release()

local probe = T.sdk.loadMods({ "mods/ra_probe" }, { fs = T.sdk.memfs(FIXTURE) })
T.eq(#probe.errors, 0, "the unpermissioned mod loads clean (" .. tostring(probe.errors[1]) .. ")")
T.check(probe.loader.exports.ra_probe.refused
  and probe.loader.exports.ra_probe.refused:find('"network" permission', 1, true),
  "request() without the permission names it")
probe.release()

T.finish("mod_fetch_post")
