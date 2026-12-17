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
name and date checks on. Servers are checked against the console firmware's
built-in list of trusted certificate authorities; nothing is shipped on top.

Measured on a Switch OLED: expired, self-signed, wrong-host and
untrusted-root certificates (badssl.com) are all refused; the sync server,
`api.github.com` and GitHub downloads connect; a few sites whose CA the
firmware does not carry (example.com, www.ssl.com, Let's Encrypt's
root-X2-only test site) do not. Importing the whole curl.se CA bundle into the
ssl service with `sslContextImportServerPki` made no difference to any of
those results, so the engine does not carry one. If a host G1R needs ever
lacks a CA in the firmware list, importing just that CA (one object per
import; libnx documents a limit of 71) is the place to start.

`0002-gen1recomp-http-download-post.patch` adds Android's other two bridges,
`love.system.httpDownload` and `love.system.httpPost`, which turn on
**FIND MODS**, mod downloads and updates, and skin links. The self-updater and
patch notes stay off (`Platform.networkValidated`), and so does
**DOWNLOAD SHADERS** (Switch cannot convert the presets).

## Files

| File | What it is |
| ---- | ---------- |
| `love-nx.pin` | love-nx commit, runtime tag, build image + platform, and the SHA-256 of the `love.nro` / `love.elf` they must produce |
| `0001-*.patch` | `httpRequest` (save sync) |
| `0002-*.patch` | `httpDownload` + `httpPost` (mod catalog, mod zips, log posts) |
| `hosttest/` | manual check: the bridge built for Linux against curl 7.69.1, run against real HTTPS endpoints (needs Docker + network). It covers the request logic, not the console's ssl service |

`scripts/build_switch.sh --fetch` (`scripts/switch/fetch_love_nx.sh`) does the
checkout, patching and build; see [docs/switch-build.md](../../../docs/switch-build.md).

## Changing a patch

Each patch is a diff against the tree the patches before it leave, so patch N
is edited on top of patches 1..N-1. For example, to change `0002`:

```sh
scripts/build_switch.sh --fetch                 # fetches the pinned commit into .bazinga/src/love-nx-11.5-nx1
cd .bazinga/src/love-nx-11.5-nx1
git checkout -q -- . && git clean -fdq repo     # back to the pinned commit
git apply ../../../ports/switch/love-nx/0001-gen1recomp-https-bridge.patch
git add -A repo && git -c user.name=x -c user.email=x@localhost commit -qm base
git apply ../../../ports/switch/love-nx/0002-gen1recomp-http-download-post.patch
# edit repo/love/... , then write the patch back (add -N any new file first):
git diff --binary \
  > ../../../ports/switch/love-nx/0002-gen1recomp-http-download-post.patch
```

`--fetch` rebuilds from a fresh checkout and fails if a later patch no longer
applies on top of an edited earlier one. After editing a patch it also refuses
the new build and prints its checksums: commit them as `LOVE_NRO_SHA256` /
`LOVE_ELF_SHA256` in `love-nx.pin` with the patch.

Bump `RUNTIME_TAG` in `love-nx.pin` when the engine's behaviour changes, so
build-info and Switch diagnostics show which runtime a build carries.
