#!/bin/sh
# ===========================================================================
# OpenVSCode Server entrypoint for a non-root container (TOS 7).
#
# Upstream starts the editor with --without-connection-token, which exposes a
# terminal on the NAS to anyone who can reach the port. This wrapper keeps the
# editor bound to 127.0.0.1 (no network access) and puts a small authentication
# proxy in front of it:
#
#   - the first start generates a random 24-character token and stores it in
#     workspace/.connection-token (mode 0600);
#   - a sign-in page is served on the published port and only a correct token
#     creates a 12-hour HttpOnly session cookie;
#   - HTTP and WebSocket traffic is forwarded to the editor only after that
#     check, so the editor itself is never exposed without authentication;
#   - neither the token nor a URL containing it is written to the log.
#
# The proxy source is embedded below so the package still consists of the four
# TOS files plus the webui.bz2 entry point.
# ===========================================================================
set -e
set -u
umask 077

WS=/home/workspace
TOKEN_FILE="$WS/.connection-token"
SERVER_ROOT="${OPENVSCODE_SERVER_ROOT:-/home/.openvscode-server}"
SERVER="$SERVER_ROOT/bin/openvscode-server"
NODE="$SERVER_ROOT/node"
RUNTIME="${TMPDIR:-/tmp}"

mkdir -p "$WS" 2>/dev/null || true
chmod 700 "$WS" 2>/dev/null || true

# Reuse the token on restart so existing browser sessions survive; otherwise
# create a new one. The file is never printed.
if [ -s "$TOKEN_FILE" ]; then
  TOKEN=$(cat "$TOKEN_FILE")
else
  TOKEN=$(head -c 32 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 24)
  if [ -z "$TOKEN" ]; then
    echo "FATAL: could not generate a connection token" >&2
    exit 1
  fi
  printf '%s' "$TOKEN" > "$TOKEN_FILE"
fi
chmod 600 "$TOKEN_FILE" 2>/dev/null || true

if [ ! -s "$TOKEN_FILE" ] || [ ! -r "$TOKEN_FILE" ]; then
  echo "FATAL: cannot write $TOKEN_FILE; check ownership of the workspace volume" >&2
  exit 1
fi

cat > "$RUNTIME/proxy.js" <<'PROXY_JS'
'use strict';

// Authentication front door for OpenVSCode Server.
//
// The upstream server is started with --without-connection-token and bound to
// 127.0.0.1 only, so it is not reachable from the network. This process is the
// only listener: it serves a small sign-in page, checks the random token stored
// in the workspace and forwards authenticated HTTP and WebSocket traffic to the
// editor. The token is never written to the log and never placed in a URL.

const http = require('http');
const crypto = require('crypto');
const fs = require('fs');
const { spawn } = require('child_process');

const TOKEN_FILE = process.env.OVS_TOKEN_FILE || '/home/workspace/.connection-token';
const SERVER = process.argv[2] || '/home/.openvscode-server/bin/openvscode-server';
const LISTEN_PORT = 3000;
const UPSTREAM_PORT = 3001;
const COOKIE = 'ovs_session';
const COOKIE_MAX_AGE_MS = 12 * 60 * 60 * 1000;

const token = fs.readFileSync(TOKEN_FILE, 'utf8').trim();
if (!token) {
  console.error('OpenVSCode: the connection token is empty');
  process.exit(1);
}
const secret = crypto.randomBytes(32);
const expected = Buffer.from(token, 'utf8');

function sign(value) {
  return crypto.createHmac('sha256', secret).update(value).digest('hex');
}

function sameToken(candidate) {
  if (typeof candidate !== 'string' || candidate.length === 0) {
    return false;
  }
  const buf = Buffer.from(candidate, 'utf8');
  return buf.length === expected.length && crypto.timingSafeEqual(buf, expected);
}

function cookieFor() {
  const expires = String(Date.now() + COOKIE_MAX_AGE_MS);
  return COOKIE + '=' + expires + '.' + sign(expires) + '; Path=/; HttpOnly; SameSite=Lax; Max-Age=' + String(Math.floor(COOKIE_MAX_AGE_MS / 1000));
}

function cookies(header) {
  const out = {};
  String(header || '').split(';').forEach(function (part) {
    const idx = part.indexOf('=');
    if (idx > 0) {
      out[part.slice(0, idx).trim()] = part.slice(idx + 1).trim();
    }
  });
  return out;
}

function authenticated(req) {
  const raw = cookies(req.headers.cookie)[COOKIE];
  if (!raw) {
    return false;
  }
  const dot = raw.indexOf('.');
  if (dot <= 0) {
    return false;
  }
  const expires = raw.slice(0, dot);
  const mac = raw.slice(dot + 1);
  const now = Date.now();
  const exp = Number(expires);
  if (!Number.isFinite(exp) || exp < now || mac.length !== 64) {
    return false;
  }
  const want = Buffer.from(sign(expires), 'utf8');
  const got = Buffer.from(mac, 'utf8');
  return want.length === got.length && crypto.timingSafeEqual(want, got);
}

function loginPage(error) {
  const notice = error
    ? '<p class="error">That token does not match. Check the file and try again.</p>'
    : '';
  return '<!doctype html>\n' +
    '<html lang="en"><head><meta charset="utf-8">' +
    '<meta name="viewport" content="width=device-width, initial-scale=1">' +
    '<title>OpenVSCode Server - sign in</title><style>' +
    'html,body{height:100%;margin:0}body{background:#1e1e1e;color:#ddd;' +
    'font:15px/1.5 system-ui,-apple-system,Segoe UI,Roboto,sans-serif;' +
    'display:flex;align-items:center;justify-content:center}' +
    'main{width:min(430px,92vw);background:#252526;border:1px solid #3c3c3c;' +
    'border-radius:10px;padding:28px 30px;box-shadow:0 12px 34px rgba(0,0,0,.45)}' +
    'h1{font-size:20px;margin:0 0 4px;font-weight:600}' +
    'p{margin:10px 0;color:#bdbdbd}code{background:#1b1b1b;padding:2px 5px;' +
    'border-radius:3px;color:#9cdcfe;word-break:break-all}' +
    'label{display:block;margin:18px 0 6px;color:#ccc;font-size:13px}' +
    'input{width:100%;box-sizing:border-box;background:#3c3c3c;border:1px solid #555;' +
    'color:#fff;border-radius:4px;padding:10px 12px;font:14px ui-monospace,monospace}' +
    'button{margin-top:14px;width:100%;background:#0e639c;border:0;color:#fff;' +
    'border-radius:4px;padding:11px;font-size:14px;cursor:pointer}' +
    'button:hover{background:#1177bb}.error{color:#f48771}.hint{font-size:12px;color:#8f8f8f}' +
    '</style></head><body><main>' +
    '<h1>OpenVSCode Server</h1>' +
    '<p>This editor is protected by a connection token.</p>' + notice +
    '<form method="post" action="/__login">' +
    '<label for="token">Connection token</label>' +
    '<input id="token" name="token" type="password" autocomplete="current-password" ' +
    'autofocus required spellcheck="false">' +
    '<button type="submit">Open workspace</button></form>' +
    '<p class="hint">The token is stored on the NAS at ' +
    '<code>DockerAppData/openvscodedocker/workspace/.connection-token</code>. ' +
    'It is not written to the container log.</p>' +
    '</main></body></html>\n';
}

function sendHtml(res, status, body, extra) {
  const headers = {
    'Content-Type': 'text/html; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff'
  };
  Object.keys(extra || {}).forEach(function (key) { headers[key] = extra[key]; });
  res.writeHead(status, headers);
  res.end(body);
}

function upstreamReady(callback) {
  const probe = http.get({
    host: '127.0.0.1',
    port: UPSTREAM_PORT,
    path: '/version',
    timeout: 2000,
    headers: { Host: '127.0.0.1:' + String(UPSTREAM_PORT) }
  }, function (res) {
    res.resume();
    callback(res.statusCode === 200);
  });
  probe.on('timeout', function () { probe.destroy(); callback(false); });
  probe.on('error', function () { callback(false); });
}

function forward(req, res) {
  const headers = Object.assign({}, req.headers);
  headers.host = req.headers.host || ('127.0.0.1:' + String(LISTEN_PORT));
  const upstream = http.request({
    host: '127.0.0.1',
    port: UPSTREAM_PORT,
    method: req.method,
    path: req.url,
    headers: headers
  }, function (upRes) {
    res.writeHead(upRes.statusCode || 502, upRes.headers);
    upRes.pipe(res);
  });
  upstream.on('error', function () {
    if (!res.headersSent) {
      sendHtml(res, 502, '<!doctype html><title>Starting</title>' +
        '<p>OpenVSCode Server is starting. Reload this page in a few seconds.</p>');
    } else {
      res.destroy();
    }
  });
  req.pipe(upstream);
}

function readBody(req, limit) {
  return new Promise(function (resolve, reject) {
    let size = 0;
    const chunks = [];
    req.on('data', function (chunk) {
      size += chunk.length;
      if (size > limit) {
        reject(new Error('body too large'));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', function () { resolve(Buffer.concat(chunks).toString('utf8')); });
    req.on('error', reject);
  });
}

const server = http.createServer(function (req, res) {
  let url;
  try {
    url = new URL(req.url, 'http://localhost');
  } catch (err) {
    res.writeHead(400);
    res.end();
    return;
  }

  if (url.pathname === '/__health') {
    upstreamReady(function (ok) {
      const body = JSON.stringify({ status: ok ? 'ok' : 'starting', upstream: ok ? 'ready' : 'starting' });
      res.writeHead(ok ? 200 : 503, {
        'Content-Type': 'application/json',
        'Cache-Control': 'no-store'
      });
      res.end(body + '\n');
    });
    return;
  }

  if (url.pathname === '/__logout') {
    res.writeHead(303, {
      'Set-Cookie': COOKIE + '=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0',
      Location: '/'
    });
    res.end();
    return;
  }

  if (url.pathname === '/__login') {
    if (req.method !== 'POST') {
      res.writeHead(405, { Allow: 'POST' });
      res.end();
      return;
    }
    readBody(req, 4096).then(function (body) {
      const params = new URLSearchParams(body);
      if (sameToken(params.get('token') || '')) {
        res.writeHead(303, { 'Set-Cookie': cookieFor(), Location: '/' });
        res.end();
      } else {
        sendHtml(res, 401, loginPage(true));
      }
    }).catch(function () {
      sendHtml(res, 413, loginPage(true));
    });
    return;
  }

  if (url.searchParams.has('tkn')) {
    if (sameToken(url.searchParams.get('tkn') || '')) {
      url.searchParams.delete('tkn');
      const target = url.pathname + (url.search || '');
      res.writeHead(303, { 'Set-Cookie': cookieFor(), Location: target || '/' });
      res.end();
    } else {
      sendHtml(res, 401, loginPage(true));
    }
    return;
  }

  if (!authenticated(req)) {
    if (req.method === 'GET' && (url.pathname === '/' || url.pathname === '/index.html')) {
      sendHtml(res, 200, loginPage(false));
    } else {
      res.writeHead(303, { Location: '/' });
      res.end();
    }
    return;
  }

  forward(req, res);
});

server.on('upgrade', function (req, socket, head) {
  let ok = authenticated(req);
  if (!ok) {
    try {
      ok = sameToken(new URL(req.url, 'http://localhost').searchParams.get('tkn') || '');
    } catch (err) {
      ok = false;
    }
  }
  if (!ok) {
    socket.destroy();
    return;
  }
  const upstream = http.request({
    host: '127.0.0.1',
    port: UPSTREAM_PORT,
    method: req.method,
    path: req.url,
    headers: req.headers
  });
  upstream.on('upgrade', function (upRes, upSocket, upHead) {
    const lines = ['HTTP/1.1 101 Switching Protocols'];
    for (let i = 0; i < upRes.rawHeaders.length; i += 2) {
      lines.push(upRes.rawHeaders[i] + ': ' + upRes.rawHeaders[i + 1]);
    }
    socket.write(lines.join('\r\n') + '\r\n\r\n');
    if (upHead && upHead.length) {
      socket.write(upHead);
    }
    upSocket.pipe(socket);
    socket.pipe(upSocket);
  });
  upstream.on('error', function () { socket.destroy(); });
  upstream.end();
});

function redact(text) {
  let out = String(text);
  if (token.length > 0) {
    out = out.split(token).join('[redacted]');
  }
  return out.replace(/tkn=[A-Za-z0-9_-]+/g, 'tkn=[redacted]');
}

const child = spawn(SERVER, [
  '--host', '127.0.0.1',
  '--port', String(UPSTREAM_PORT),
  '--without-connection-token',
  '--disable-telemetry'
], { stdio: ['ignore', 'pipe', 'pipe'] });

child.stdout.on('data', function (chunk) { process.stdout.write(redact(chunk)); });
child.stderr.on('data', function (chunk) { process.stderr.write(redact(chunk)); });
child.on('error', function (err) {
  console.error('OpenVSCode: cannot start the server: ' + err.message);
  process.exit(1);
});
child.on('exit', function (code, signal) {
  if (signal) {
    process.exit(0);
  }
  process.exit(code === null ? 1 : code);
});

function shutdown() {
  try { child.kill('SIGTERM'); } catch (err) { /* already gone */ }
  setTimeout(function () { process.exit(0); }, 5000).unref();
}
process.on('SIGTERM', shutdown);
process.on('SIGINT', shutdown);

server.listen(LISTEN_PORT, '0.0.0.0', function () {
  console.log('OpenVSCode Server: sign in at http://<NAS-IP>:<host-port>/');
  console.log('OpenVSCode Server: the connection token is in workspace/.connection-token');
});
PROXY_JS
chmod 600 "$RUNTIME/proxy.js" 2>/dev/null || true

echo "OpenVSCode Server: open http://<NAS-IP>:<host-port>/ and sign in with the token"
echo "OpenVSCode Server: token file: workspace/.connection-token (not printed to the log)"

export OVS_TOKEN_FILE="$TOKEN_FILE"
exec "$NODE" "$RUNTIME/proxy.js" "$SERVER"
