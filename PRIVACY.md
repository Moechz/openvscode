# Privacy Policy — OpenVSCode Server for TerraMaster TOS 7

Applies to the TOS application package `openvscodedocker` version `1.105.1-4`
(and later 1.105.1-x builds that ship this file). The package installs the
upstream OpenVSCode Server container image on your own NAS. This policy
describes what the package and the running editor store, where that data lives,
what leaves the NAS, how long it is kept and how you can access or delete it.

- Packager / data controller for the packaging: Moechz (independent community
  packager, not affiliated with Gitpod or TerraMaster).
- Contact and data-rights channel:
  <https://github.com/Moechz/openvscode/issues>
  (security reports: <https://github.com/Moechz/openvscode/security/advisories/new>).
- Upstream software: <https://github.com/gitpod-io/openvscode-server> (MIT).

## 1. Short version

- The editor, your files, settings and extensions live in one folder on **your
  NAS**: `/Volume1/DockerAppData/openvscodedocker/workspace`.
- The package has **no telemetry, no analytics, no account system, no update
  check and no advertising SDK**. It does not send your workspace to the
  packager or to Gitpod.
- The only outbound traffic initiated by the editor itself is the **Open VSX
  extension marketplace** when you search for, install or update extensions.
  Docker Hub is contacted by the NAS Docker daemon when the image is pulled.
  Your browser may load static webview assets from a Microsoft CDN. Extensions
  you install may contact their own services; that is outside this package's
  control and is described in §4.
- You can read, correct, export and delete everything locally; there is no
  server-side account to delete. See §7.

## 2. Data stored on the NAS

Everything persistent is inside the application data folder. The container's
own filesystem and `/tmp` are discarded when the container is recreated; they
are not a data store.

| Data | Location | Why it exists | Retention |
|---|---|---|---|
| Workspace files and folders (your code, documents, notebooks, data files) | `DockerAppData/openvscodedocker/workspace/` | The files you open and edit | Until you delete them or uninstall with data removal |
| Editor settings, keybindings, snippets, UI state, workspace storage, extension host logs | `workspace/.openvscode-server/` | VS Code user data and settings | Same as above |
| Installed extensions and their data | `workspace/.openvscode-server/extensions/` | Extensions you install from Open VSX | Until you uninstall the extension or delete the folder |
| Integrated-terminal shell history | e.g. `workspace/.bash_history` (HOME is `/home/workspace`) | Convenience of the terminal | Until you delete the file |
| Connection token | `workspace/.connection-token` (mode `0600`) | Authenticates the sign-in page | Until you delete it and restart the container |
| Editor log files | `workspace/.openvscode-server/data/logs/` | Troubleshooting | Until you delete them; no automatic expiry |
| Container stdout/stderr (startup messages, proxy sign-in messages, server log) | Docker's log store on the NAS | Operations and troubleshooting | Controlled by the NAS Docker daemon's log configuration; the package does not create separate log files and never writes the token or a token URL to the log |
| Browser session cookie `ovs_session` | Your browser | Keeps you signed in | 12 hours, or until you sign out at `/__logout`; the cookie contains an expiry and an HMAC, never the token |

The package does not create backups. Any snapshot, Hyper Backup or replication
of the folder is under your control and may store the same data elsewhere.

## 3. Where the data is stored

All of the above stays on the NAS that runs the container, under
`/Volume1/DockerAppData/openvscodedocker/workspace`. The container mounts that
folder at `/home/workspace` and runs as uid 1000. The integrated terminal can
also write to other locations that uid 1000 can reach inside the container; the
package mounts no other host folder.

## 4. What leaves the NAS (third-party endpoints)

This table is the complete list of network destinations the **editor and this
package** use on their own. "User-initiated" traffic (git remotes, package
managers, `curl` in the terminal, extension-specific services) is chosen by you
and is not initiated by the package.

| # | Endpoint / service | When | Data sent | Destination / region | Can you avoid it? |
|---|---|---|---|---|---|
| 1 | `https://open-vsx.org/vscode/gallery`, `https://open-vsx.org/vscode/item`, `https://open-vsx.org/vscode/unpkg/...` — Open VSX extension registry | Searching the Extensions view, installing or updating an extension | Search terms, extension IDs and versions, VS Code version/commit, platform (`linux-x64`/`linux-arm64`), IP address, HTTP user agent. **No workspace files or file contents.** | Open VSX is an Eclipse Foundation project; the service is operated on Eclipse Foundation infrastructure (EU-based foundation) with a global CDN | Yes — do not search or install extensions from the marketplace |
| 2 | `registry-1.docker.io`, `auth.docker.io`, `production.cloudflare.docker.com` — Docker Hub | Installing or updating the application (the NAS Docker daemon pulls the image; the container itself does not pull) | Image name and tag, IP address, user agent. **No workspace data.** | Docker, Inc. (United States) and its Cloudflare CDN | Yes — the image is pulled only when you install or update the app |
| 3 | `https://<random-uuid>.vscode-cdn.net/insider/<commit>/...` — VS Code webview static-asset CDN | Opening a webview that uses the upstream VS Code webview host (some extensions use webviews) | IP address, user agent and the VS Code commit in the URL. **No workspace files or webview content.** | Microsoft Azure CDN (global; Microsoft Corporation, United States) | Yes — do not open webviews; this is upstream VS Code behaviour |
| 4 | Endpoints chosen by an installed extension (for example a language server, a formatter, an AI assistant or a database client) | When that extension runs | Determined by the extension; it may include file contents if you use it on a file | Determined by the extension and its provider | Yes — install only extensions you trust, or none |
| 5 | Git remotes, package registries, APIs you call in the integrated terminal | When you run a command | Determined by the command | Determined by the remote you choose | Yes — you control the terminal |

### 4.1 What the package does **not** do

- **No telemetry or analytics.** The editor is started with `--disable-telemetry`
  (equivalent to `--telemetry-level off`). No Microsoft, Gitpod, PostHog or
  other analytics endpoint is contacted.
- **No update check.** The upstream `product.json` shipped in the pinned image
  has `updateUrl: null`; the editor does not contact Microsoft's or Gitpod's
  update services. Extension updates are handled by Open VSX (row 1).
- **No account, no sign-in to a vendor, no settings sync by default.** The only
  sign-in is the local connection token described in §6. The package does not
  configure GitHub or Microsoft authentication. If you choose to enable
  Settings Sync inside the editor with your own account, that is your action
  and is governed by that provider's policy.
- **No upload of workspace files to the packager.** The packager operates no
  server for this app and receives no data from it.
- **No crash reporting.** No crash dumps are uploaded.

### 4.2 Note on the previous version

Version `1.105.1-4` replaces the previous token-in-URL flow. The old build
printed the connection token in the container log and opened the editor with
`?tkn=…`; this build prints neither and uses a sign-in page. This policy
describes the current build.

## 5. Retention

- Workspace, settings, extensions, shell history and editor logs: kept until
  you delete them. There is no automatic expiry and no server-side copy.
- Connection token: kept until you delete `.connection-token` and restart the
  container (rotation) or delete the application data.
- Browser cookie: 12 hours, or until `/__logout` / clearing cookies.
- Container logs: retained according to the NAS Docker daemon's logging
  configuration (the package does not add log files and does not write the
  token). You can clear them with the NAS Docker tools at any time.

## 6. Security measures

- The editor runs as **uid 1000**, never root. The compose file drops all Linux
  capabilities (`cap_drop: ["ALL"]`) and sets `no-new-privileges:true`.
- The editor process is bound to **127.0.0.1** inside the container. The only
  network listener is a small authentication proxy on the published port.
- On first start a **24-character random token** is generated from
  `/dev/urandom` and stored in `workspace/.connection-token` with mode `0600`;
  the workspace is set to mode `0700`. The token is not printed to the log and
  is not placed in a URL by the package.
- The sign-in page compares tokens in constant time and sets an `HttpOnly`,
  `SameSite=Lax` session cookie that contains an expiry and an HMAC, not the
  token. Sessions expire after 12 hours and are invalidated by a container
  restart (the HMAC key is random per start).
- The token is the only authentication factor. Anyone who can read the token
  file can sign in, so protect NAS accounts and backups accordingly. There is
  no rate limiting on the sign-in form, but a 24-character alphanumeric token
  (about 143 bits) is not feasible to brute force over the network.
- The web UI is **plain HTTP**. Keep it on the LAN. For access from outside,
  put a TLS-terminating reverse proxy in front of port 8124 and do not expose
  the port directly to the Internet.
- The integrated terminal runs as uid 1000 on the NAS. Treat a signed-in
  session like SSH access to the files that uid can read or write.
- Keep TOS, Docker and the NAS firmware updated; install extensions only from
  sources you trust.

## 7. Your rights and how to exercise them

Because all data is local and there is no account, you can exercise these
rights directly on the NAS. The packager holds no copy of your data.

| Right | How |
|---|---|
| **Access** | Open `DockerAppData/openvscodedocker/workspace` in the TOS File Manager or over SSH. Everything the app stores is there. |
| **Correction** | Edit the files or settings in the editor, or in the folder directly. |
| **Deletion** | Delete files/folders in the workspace. To delete everything, uninstall the application **with data removal** (or delete `DockerAppData/openvscodedocker` after stopping the container). To delete only the sign-in credential, delete `workspace/.connection-token` and restart the container. |
| **Export / portability** | Copy the workspace folder; it is ordinary files. |
| **Restrict processing** | Do not use the Open VSX marketplace, do not install extensions, do not use git/terminal network commands, and/or block the endpoints in §4 at your firewall. |
| **Withdraw consent** | Uninstall the application. There is no separate consent record to withdraw. |
| **Complaint / questions** | Open an issue at <https://github.com/Moechz/openvscode/issues>. We aim to respond within 7 days. For security reports, use the private advisory link above. |

If you believe the package itself is mishandling data, contact us through the
issue tracker. If you are in the EU/EEA, you also have the right to complain to
your local data-protection authority; the packager is an individual community
maintainer, not a company.

## 8. Children

The application is a development tool and is not directed at children. The
packager does not knowingly collect data from anyone, including children.

## 9. Changes to this policy

Material changes will be published in this file and noted in `CHANGELOG.md` and
the GitHub release notes for the version that introduces them. The policy is
versioned with the package; the version above is the one you are running.

## 10. Contact

- Issues and data-rights requests: <https://github.com/Moechz/openvscode/issues>
- Security reports: <https://github.com/Moechz/openvscode/security/advisories/new>
- Upstream project: <https://github.com/gitpod-io/openvscode-server>
