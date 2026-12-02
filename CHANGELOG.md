# Changelog

All notable user-visible changes to the OpenVSCode Server TOS application
package.

## 1.105.1-4 — 2026-12-02

Remediation of the App Center listing review (x86_64 and aarch64).
Covers C4, C6, C7, C8, C9, C10, F7, F10, F22 and S11; T1 is documented, not
fixed (the upstream image is frozen — see `NOTICE.md` §5).

### Added

- `PRIVACY.md`: complete privacy policy — data inventory and host paths,
  retention periods, user rights (access/correct/delete/export) and deletion
  channel, security measures, and a third-party endpoint table
  (Open VSX, Docker Hub, VS Code CDN, extension-specific services).
- `NOTICE.md`: upstream licence verification, image provenance and per-arch
  manifest digests, trademark attribution and the T1 OSV analysis.
- `test/smoke.sh`: functional smoke test (sign-in page, health endpoint, wrong
  token rejection, token → session flow, editor HTML, `/version`).
- `src/webui.bz2`: TOS front-end redirect bundle required when `config.ini`
  declares an access path (F22).

### Changed

- Authentication: replaced the token-in-URL flow with a small sign-in page.
  The editor is now bound to `127.0.0.1`; the published port only forwards
  HTTP/WebSocket traffic after the random token is verified, and creates a
  12-hour `HttpOnly` session cookie. `/__logout` signs out (F7, C9).
- The connection token is **no longer written to the container log**, and
  neither is a URL containing it (F10).
- Defensive permissions: `umask 077`, workspace mode `0700`, token mode
  `0600`, all Linux capabilities dropped, `no-new-privileges:true` (S11).
- Healthcheck now probes `/__health`, which returns 200 only when the editor
  process is ready; start period increased to 90 s and retries to 5.
- `tosapp.json` / `config.ini`: `help` points to `PRIVACY.md`; descriptions,
  release note and `important` rewritten to match the delivered behaviour.
- All 23 language sections regenerated from one source; `zh-cn` and `zh-hk`
  rewritten (no project mix-up, no ASCII `;`).
- `README.md`: repository layout, privacy, notices, build, verification, data
  and uninstall, architecture support and known issues.
- Build: `scripts/build.sh` stages `webui.bz2` and keeps it byte-exact;
  `tools/verify.py` now requires the bundle and allows it in the archive.

### Security

- T1: upstream `gitpod/openvscode-server` has no image newer than 1.105.1
  (`latest` resolves to the same multi-arch digest); no critical OSV finding,
  four high OS CVEs outside the network-facing path. Documented with
  reachability, compensating controls and a follow-up plan in `NOTICE.md` §5.
  Not claimed as fixed.

## 1.105.1-3 — 2026-11-24

Submission iteration; superseded by 1.105.1-4. No repository changelog entry
was kept for this build.

## 1.105.1-1 — 2026-11-14

### Added

- First release. OpenVSCode Server (`gitpod/openvscode-server:1.105.1`, Docker
  Hub official image, unmodified) packaged as a TOS 7 Docker application,
  published on port 8124 and running as a non-root user (1000:1000).
- Persistent data under `/Volume1/DockerAppData/openvscodedocker/`.
