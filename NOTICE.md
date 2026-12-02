# Notices — OpenVSCode Server for TerraMaster TOS 7

This repository packages the upstream **OpenVSCode Server** container image for
the TerraMaster TOS 7 App Center. It is an independent community package by
Moechz and is **not affiliated with Gitpod, Microsoft, the Eclipse Foundation
or TerraMaster**.

## 1. Upstream licence

- OpenVSCode Server: <https://github.com/gitpod-io/openvscode-server> —
  **MIT**. The upstream `LICENSE.txt` is the authoritative text.
- The image also contains Ubuntu 22.04 userland packages and Node.js; those
  components keep their own licences (GPL/LGPL/Apache-2.0/MIT/BSD and others).
  They are distributed inside the unmodified upstream image, not relicensed by
  this package.
- Open VSX (the extension registry the editor talks to) is an Eclipse
  Foundation project; the extensions you install keep their own licences.

## 2. Image provenance

| Item | Value |
|---|---|
| Image | `gitpod/openvscode-server:1.105.1` (Docker Hub, used unmodified) |
| Multi-arch index digest | `sha256:5e7b8750749f282940a799ed59ccd02fac698ef6744f9113ac01c0ef8e76485e` |
| `linux/amd64` manifest | `sha256:236821ee7c8f9284b7f94799d4b66bc465926f435ac323af03e50bfb503c1ca1` |
| `linux/arm64` manifest | `sha256:4fe9564498fa324dbdc726a627fe3c378d6498b1ef05365f86c12ebce6291bd2` |
| Base OS | Ubuntu 22.04.5 LTS (Jammy) |
| Bundled Node.js | v22.19.0 |
| OpenVSCode Server | 1.105.1, commit `7d842fb85a0275a4a8e4d7e040d2625abbf7f084` |
| Default user in image | `openvscode-server` (uid/gid 1000) |

The tag is never `:latest`. The image is multi-arch, so both the x86_64 and the
aarch64 package pull a native image; no amd64 image is forced onto arm64.

## 3. What this repository adds

Only the packaging is original work, under the MIT licence in `LICENSE`:

- `src/config.ini`, `src/openvscodedocker.lang`, `src/openvscodedocker.svg`
- `src/docker-compose.yml`
- `src/entrypoint.sh` (token handling, authentication proxy, log hygiene)
- `src/webui.bz2` (the TOS front-end redirect bundle required by review item F22)
- `scripts/`, `tools/`, `test/` (build and validation helpers)
- `PRIVACY.md`, `README.md`, `CHANGELOG.md`, this file

No upstream source code is redistributed. `TOSAppSelfTestingTool` is
TerraMaster's official validation utility, redistributed unmodified for local
package checks; it is not part of the installable package.

## 4. Trademarks

- **Visual Studio Code**, **VS Code** and the VS Code logo are trademarks of
  Microsoft Corporation. OpenVSCode Server is an independent open-source build
  of the VS Code source; this package does not claim to be Microsoft VS Code.
- **OpenVSCode Server** and **Gitpod** are trademarks/projects of their
  respective owners.
- **Open VSX** is an Eclipse Foundation project.
- **TerraMaster**, **TOS** and **App Center** are trademarks of TerraMaster.
- All other names are the property of their respective owners. Use of a name
  does not imply endorsement.

## 5. Known CVE status (review item T1)

**T1 is not claimed as fixed.** The pinned upstream image has not been rebuilt
by its publisher since 2025-10-23, and no newer OpenVSCode Server image is
available on Docker Hub. This section records what was checked, what remains
and why it is not exploitable through the network-facing path of this package.

### 5.1 Upstream check

- Upstream source releases: the latest stable GitHub release is
  `openvscode-server-v1.109.5` (2026-02-20). Source tarballs exist, but the
  project does **not** publish a Docker image for it.
- Docker Hub: `gitpod/openvscode-server:latest` and
  `gitpod/openvscode-server:1.105.1` resolve to the **same per-architecture
  manifests** (`linux/amd64` `sha256:236821ee…`, `linux/arm64`
  `sha256:4fe95644…`), so `latest` is still 1.105.1. Tags `1.106.3`, `1.108.2`
  and `1.109.5` do not exist in the repository. The official image is therefore
  frozen at 1.105.1.
- A replacement image cannot be built and published from this environment:
  there is no `docker buildx`/QEMU arm64 emulation, and the Docker Hub push
  channel is not reachable from the build host. The store accepts Docker Hub
  images only, so publishing an unsigned self-built image would also change the
  provenance the reviewer is checking.

### 5.2 OSV scan of the pinned image (2026-12-02)

Method: `dpkg-query -W` inside the image → OSV `querybatch` against
`Ubuntu:22.04`; npm packages under `/home/.openvscode-server/node_modules` →
OSV `querybatch` against the `npm` ecosystem. Severities are the Ubuntu/npm
advisory ratings returned by OSV.

| Scope | Packages | CVE/advisory records | critical | high | medium | low/negligible |
|---|---|---|---|---|---|---|
| Ubuntu 22.04 userland | 145 | 139 CVEs (+ USN records) | 0 | 4 | 80 | 55 |
| npm (top-level server deps) | 112 | 38 advisories | 0 | 11 | 20 | 7 |

The four **high** OS CVEs:

| CVE | Package | Why it is not reachable through this package |
|---|---|---|
| `CVE-2026-109518` | `apt` | `apt` is only usable by root; the container runs as uid 1000 with no sudo, and the package has no auto-update. It is not invoked by the editor or the proxy. |
| `CVE-2026-35535` | `sudo` | `sudo` is present in the upstream image but uid 1000 has no sudoers entry and no password; the app never invokes it. |
| `CVE-2026-45447` | `openssl` (PKCS#7/S-MIME verify) | Node.js uses its **bundled** OpenSSL, not the system library. The editor is plain HTTP and never parses PKCS#7/S-MIME. System OpenSSL is only reached by CLI tools the signed-in user runs. |
| `CVE-2026-84782` | `openssl` (DTLS retransmission) | The package has no DTLS listener; the only listener is the plain-HTTP sign-in proxy. |

The npm **high** advisories are concentrated in `undici@7.9.0` (TLS option
handling, WebSocket parser/DoS, cache/redirect issues) plus one `picomatch`
ReDoS and one `ip-address` SSRF advisory. `undici` is the HTTP/WebSocket client
inside the extension host: the advisories require a malicious or compromised
server (or an on-path attacker who can already break TLS), and the configured
gallery is `open-vsx.org` over HTTPS. `picomatch`/`ip-address` are reached only
when an extension or user supplies untrusted patterns/addresses. The sign-in
proxy does not use these packages.

### 5.3 Compensating controls

- The editor is bound to `127.0.0.1`; the only published listener is the
  authentication proxy. No unauthenticated network path reaches the editor.
- The container runs as uid 1000, drops **all** capabilities and sets
  `no-new-privileges:true`; there is no root shell, no sudo password and no
  setuid escalation path for the application user.
- No telemetry, no update check, no auto-update and no package manager runs in
  the background.
- The image is pinned by a fixed tag; the multi-arch index digest is recorded
  above for verification. The package is LAN-oriented and documented as such;
  a TLS reverse proxy is required for any remote exposure.

### 5.4 Follow-up

This project will keep watching the upstream Docker Hub repository. When the
publisher rebuilds the image (or when a build/publish path for a verified
multi-arch replacement exists), the image tag will be bumped and a new package
submitted with the new digest. Until then the honest status is **upstream image
frozen, no critical findings, high findings confined to components outside the
network-facing path, compensating controls in place** — not "fixed".

## 6. Privacy

See `PRIVACY.md` for the data inventory, retention, third-party endpoint table
(Open VSX, Docker Hub, VS Code CDN), user rights and the deletion channel.
