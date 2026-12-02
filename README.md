# OpenVSCode Server for TerraMaster TOS 7

TOS 7 App Center package for [OpenVSCode Server](https://github.com/gitpod-io/openvscode-server):
VS Code in your browser, running on your own NAS.

- **App ID:** `openvscodedocker`
- **Version:** `1.105.1-4`
- **Upstream image:** `gitpod/openvscode-server:1.105.1` (Docker Hub, multi-arch, used unmodified)
- **URL:** `http://<NAS-IP>:8124/`
- **Architectures:** x86_64 and aarch64 (native image per architecture)
- **Data:** `/Volume1/DockerAppData/openvscodedocker/workspace`

## What it does

OpenVSCode Server serves the VS Code workbench from a Node.js process inside the
container. In the browser you can:

- open and edit files in the persistent workspace (`/home/workspace`);
- use the integrated terminal as uid 1000 on the NAS;
- run git and other command-line tools available in the image;
- install extensions from the **Open VSX** registry (the default gallery of
  OpenVSCode Server — not the Microsoft marketplace);
- keep settings, keybindings and installed extensions across restarts and
  updates.

This package does not change the editor's code. It adds a non-root runtime, a
persistent workspace, a sign-in gate and the TOS packaging metadata.

## Install and first start

1. Install **DockerEngine** from the App Center if it is not present (the app
   declares it as a dependency).
2. Install **OpenVSCode Server** and open `http://<NAS-IP>:8124/`.
3. The first start creates a random 24-character token in
   `DockerAppData/openvscodedocker/workspace/.connection-token` (mode `0600`).
   Read it with the TOS File Manager or over SSH, enter it on the sign-in page,
   and the editor opens.
4. Optional: in the editor use **File → Open Folder → `/home/workspace`** to
   open the persistent workspace. VS Code remembers it for the next session.

The token is **not** printed in the container log. To rotate it, delete
`.connection-token` and restart the container; all browser sessions are
invalidated. To sign out of the current browser, open
`http://<NAS-IP>:8124/__logout`.

The terminal runs as uid 1000 on the NAS. Keep the app on the LAN; for access
from outside, put a TLS reverse proxy in front of port 8124 and do not expose
the plain-HTTP port directly.

## Architecture support

Both packages are built and submitted:

| Architecture | Image manifest | Status |
|---|---|---|
| x86_64 | `linux/amd64` → `sha256:236821ee7c8f…` | native |
| aarch64 | `linux/arm64` → `sha256:4fe9564498fa…` | native |

The upstream tag is a multi-arch OCI index
(`sha256:5e7b8750749f282940a799ed59ccd02fac698ef6744f9113ac01c0ef8e76485e`),
so the same pinned tag resolves to the native image on each NAS. The aarch64
package is not an amd64 image in disguise (that would fail with `exec format
error`).

## Repository layout

```text
.
├── PRIVACY.md                 # data inventory, retention, rights, third-party endpoints
├── NOTICE.md                  # licences, image provenance/digests, trademark, T1 status
├── README.md                  # this file
├── CHANGELOG.md               # version history, mapped to review codes
├── LICENSE                    # MIT for the packaging + third-party notes
├── tosapp.json                # build metadata (version, image, volumes, port, help URL)
├── src/
│   ├── config.ini             # TOS application metadata (version/platform placeholders)
│   ├── openvscodedocker.lang  # 23-language metadata (TOS requires 14)
│   ├── openvscodedocker.svg   # application icon
│   ├── docker-compose.yml     # one service, non-root, cap_drop ALL, healthcheck
│   ├── entrypoint.sh          # token + authentication proxy, embedded into the compose file
│   └── webui.bz2              # TOS front-end redirect bundle (review item F22)
├── scripts/
│   ├── build.sh               # build one architecture + verify.py gate
│   └── build-dual.sh          # build both architectures + official -c check
├── tools/verify.py            # package self-check (layout, metadata, compose, icon, webui)
├── test/
│   ├── smoke.sh               # functional smoke: sign-in page, health, token flow, editor, /version
│   └── install-and-verify.sh  # on-device E2E helper (requires root, not run by the build)
└── TOSAppSelfTestingTool      # TerraMaster's official package checker (unmodified)
```

The installable archive contains exactly `config.ini`,
`openvscodedocker.lang`, `openvscodedocker.svg`, `docker-compose.yml` and
`webui.bz2`; everything else is repository/build material and is not installed.

## Build

Requirements: Python 3, GNU tar/gzip/bzip2, and (for the official check) the
TerraMaster `TOSAppSelfTestingTool` binary. No Docker daemon is needed to build.

```bash
bash scripts/build-dual.sh 1.105.1-4     # both architectures + official -c on each
# or one architecture:
bash scripts/build.sh 1.105.1-4 x86_64
bash scripts/build.sh 1.105.1-4 aarch64
```

`build.sh` stages the five files, substitutes `@@VERSION@@`/`@@PLATFORM@@`,
embeds `src/entrypoint.sh` into the compose file (escaping every `$` as `$$`),
removes CRLF/BOM/AppleDouble, runs `tools/verify.py` and writes
`out/openvscodedocker.tar.gz` plus its `.sha256`. `build-dual.sh` keeps both
architecture assets in `out/` as `openvscodedocker_x86_64.tar.gz` and
`openvscodedocker_aarch64.tar.gz`.

The build is deterministic: tar entries use uid/gid 0, zero timestamps and mode
0644, and gzip is written without a timestamp.

## Verification

```bash
# official TOS package check (must print "check passed")
./TOSAppSelfTestingTool -c out/openvscodedocker.tar.gz

# isolated runtime: temporary port, temporary data dir, no production data
python3 /Volume1/projects/docker/issue-watch/stage.py . --timeout 300

# availability gate: no restart, non-empty page, no fatal logs, then test/smoke.sh
python3 /Volume1/projects/docker/issue-watch/smoke.py . --timeout 300

# test/smoke.sh can also be run by hand:
bash test/smoke.sh http://127.0.0.1:8124
```

`test/smoke.sh` checks the sign-in page, `/__health`, rejection of a wrong
token, the token → session flow, the editor HTML after sign-in and `/version`.
It reads the token from the running container (`docker exec`), so it never
prints the token.

## Data and uninstall

Everything persistent lives in:

```text
/Volume1/DockerAppData/openvscodedocker/workspace/
├── <your projects and files>
├── .connection-token                 # sign-in token (0600)
└── .openvscode-server/               # settings, extensions, user data, logs
```

Uninstalling the application stops and removes the container. The data folder
is **kept** unless you choose data removal in the App Center (or delete
`/Volume1/DockerAppData/openvscodedocker` yourself after stopping the
container). Back up the workspace before uninstalling if you need the files.
The container's `/tmp` and its image filesystem are disposable.

## Privacy

The short version: no telemetry, no analytics, no account, no update check, no
upload of workspace files. The editor talks to the **Open VSX** extension
registry when you search/install/update extensions; the NAS Docker daemon talks
to **Docker Hub** when the image is pulled; the browser may load static webview
assets from the VS Code CDN. Extensions you install and commands you run may
contact their own services. The complete inventory, retention, third-party
endpoint table (endpoint → data → destination/region), security measures, user
rights (access/correct/delete/export) and the deletion channel are in
[PRIVACY.md](PRIVACY.md).

## Notices and licences

- Packaging: **MIT** (see `LICENSE`).
- Upstream OpenVSCode Server: **MIT**; the image is used unmodified.
- Image provenance, per-architecture manifest digests, Ubuntu/Node versions,
  trademark attribution and the **T1 CVE status with the OSV reachability
  analysis** are in [NOTICE.md](NOTICE.md).

The package is an independent community submission and is not affiliated with
Gitpod, Microsoft, the Eclipse Foundation or TerraMaster.

## Known issues and limitations

- **T1 / upstream image frozen.** `gitpod/openvscode-server` has not been
  rebuilt since 2025-10-23; no newer Docker Hub tag exists (upstream source
  releases up to 1.109.5 exist only as tarballs). OSV reports no critical
  findings and four high OS CVEs in `apt`, `sudo` and system OpenSSL, all
  outside the network-facing path; see `NOTICE.md` §5 for the full analysis,
  compensating controls and follow-up. This is **not** claimed as fixed.
- The editor is plain HTTP. Use a TLS reverse proxy for remote access.
- A signed-in session is equivalent to SSH access for uid 1000; protect the
  token file and NAS accounts.
- Extensions come from Open VSX, not the Microsoft marketplace; some
  Microsoft-only extensions are unavailable.
- The first paint of the full editor depends on the NAS CPU and the browser;
  the sign-in page itself is static and loads immediately.

## License

MIT for this packaging. Upstream components keep their own licences. See
`LICENSE` and `NOTICE.md`.
