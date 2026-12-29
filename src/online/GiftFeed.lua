local GiftFeed = {}

GiftFeed.PUBKEY = "2cecc61cc4d4ea70fc6802a66643e659a0f2c344eec6391ccf20b434ab280ffd"
GiftFeed.PATH = "/gifts/ds"
GiftFeed.VERSION = 1
GiftFeed.SECONDS = 10

function GiftFeed.verify(feed, version)
  if type(feed) ~= "table" or type(feed.payload) ~= "string" or type(feed.sig) ~= "string" then
    return nil, "bad_feed"
  end
  if not require("src.core.crypto.ed25519").verify(GiftFeed.PUBKEY, feed.payload, feed.sig) then
    return nil, "bad_signature"
  end
  local ok, data = pcall(require("src.link.Json").decode, feed.payload)
  if not ok or type(data) ~= "table" or data.v ~= GiftFeed.VERSION or data.kind ~= "ds"
    or data.version ~= version or type(data.gifts) ~= "table" then
    return nil, "bad_feed"
  end
  local gifts = {}
  for _, gift in ipairs(data.gifts) do
    if type(gift) == "table" then gifts[#gifts + 1] = gift end
  end
  return gifts
end

function GiftFeed.fetch(version, opts)
  local job = { status = "error", reason = "offline", version = version }
  local made, client = pcall(function()
    return require("src.sync.SyncClient").new({ transport = opts and opts.transport })
  end)
  if not made then return job end
  local sent, handle = pcall(client.send, client, "GET", GiftFeed.PATH, nil,
    { noAuth = true, maxSeconds = GiftFeed.SECONDS, params = { version = version } })
  if sent and handle ~= nil then job.status, job.reason, job.client, job.handle = "pending", nil, client, handle end
  return job
end

function GiftFeed.poll(job)
  if job.status ~= "pending" then return job.status, job.gifts or job.reason end
  local ok, res = pcall(job.client.poll, job.client, job.handle)
  if ok and type(res) == "table" and res.status == "pending" then return "pending" end
  pcall(job.client.release, job.client, job.handle)
  job.handle = nil
  if not ok or type(res) ~= "table" or res.status ~= "ok" then
    job.status, job.reason = "error", ok and type(res) == "table" and res.code and "server" or "offline"
  else
    job.gifts, job.reason = GiftFeed.verify(res.data, job.version)
    job.status = job.gifts and "ok" or "error"
  end
  return job.status, job.gifts or job.reason
end

function GiftFeed.cancel(job)
  if job.status ~= "pending" then return end
  local transport = job.client.transport
  if transport and transport.cancel then pcall(transport.cancel, transport, job.handle) end
  pcall(job.client.release, job.client, job.handle)
  job.handle, job.status, job.reason = nil, "error", "canceled"
end

return GiftFeed
