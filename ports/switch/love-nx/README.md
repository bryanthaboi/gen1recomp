# love-nx runtime for the Switch build

The Switch build runs on [love-nx](https://github.com/retronx-team/love-nx)
`11.5-nx1`, built from pinned source with the patches in this folder instead of
the stock release binaries.

## Why

Stock love-nx has no HTTPS transport, and the Switch cannot spawn `curl` the
way desktop builds do. Save sync needs requests with a method, auth headers and
a body (`HostShell.httpRequest`), so without a native bridge the sync screen
can only say it cannot run on this build.

`0001-gen1recomp-https-bridge.patch` adds `love.system.httpRequest(url,
method, headers, body, userAgent)` on Switch, with the same contract as the
Android build's bridge (`mobile/android/.../GameActivity.httpRequest`):

- https only; at most 5 redirects, keeping the method and body on each hop;
  15 s connect timeout and a 60 s stall timeout; 4 MB reply ceiling
- headers arrive as a flat name, value list; a field carrying CR, LF or NUL
  (or a name carrying `:`) is refused, not sent
- the reply is an envelope: `STATUS <code>\n<body>` (4xx and 5xx included,
  since a sync conflict answers 409 with the save that won) or
  `ERROR <text>\n`
- blocking: the game calls it from `love.thread` workers (`src/net/Fetch.lua`)

It is devkitPro's libcurl, whose TLS runs in the console's own ssl service
(curl's "libnx" backend, the same one the OTA launcher uses), with peer, host
name and date checks on. The trusted roots are the Mozilla bundle pinned in
`love-nx.pin`, compiled into the engine and imported into each TLS context
(what `CURLOPT_CAINFO` does with a file), so loose and fused installs need no
certificate file on the SD card.

Only `httpRequest` is exported. `httpDownload` is not, so **FIND MODS**,
**DOWNLOAD SHADERS** and patch notes stay off on Switch as before.

## Files

| File | What it is |
| ---- | ---------- |
| `love-nx.pin` | love-nx commit, runtime tag and CA bundle pins |
| `*.patch` | applied in name order to the pinned love-nx checkout |
| `hosttest/` | manual check: the bridge built for Linux against curl 7.69.1, run against real HTTPS endpoints (needs Docker + network). It covers the request logic and the CA bundle, not the console's ssl service |

`scripts/build_switch.sh --fetch` (`scripts/switch/fetch_love_nx.sh`) does the
checkout, patching and build; see [docs/switch-build.md](../../../docs/switch-build.md).

## Changing the patch

```sh
scripts/build_switch.sh --fetch                 # checkout + patch in .bazinga/src/love-nx-11.5-nx1
cd .bazinga/src/love-nx-11.5-nx1                # edit repo/love/... there
git add -N repo/love/src/modules/system/nx/Http.cpp repo/love/src/modules/system/nx/Http.h
git diff --binary -- . ':!repo/love/src/modules/system/nx/ca_bundle.inc' \
  > ../../../ports/switch/love-nx/0001-gen1recomp-https-bridge.patch
```

Bump `RUNTIME_TAG` in `love-nx.pin` when the engine's behaviour changes, so
build-info and Switch diagnostics show which runtime a build carries.
