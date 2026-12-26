#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PORT="${PORT:-3000}"
STATIC_DIR="$PROJECT_DIR/dist"
OPENCODE_WEB_DIR="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}"

[[ "$PORT" =~ ^[0-9]+$ ]] || { echo "PORT must be a number: $PORT" >&2; exit 1; }
/usr/bin/time -p mkdir -p "$STATIC_DIR" "$OPENCODE_WEB_DIR"

if [[ -f "$PROJECT_DIR/package.json" ]]; then
  if [[ ! -d "$PROJECT_DIR/node_modules" ]]; then
    if [[ -f "$PROJECT_DIR/package-lock.json" ]]; then
      /usr/bin/time -p npm --prefix "$PROJECT_DIR" ci
    else
      /usr/bin/time -p npm --prefix "$PROJECT_DIR" install
    fi
  fi
  if /usr/bin/time -p node -e 'const p=require(process.argv[1]); process.exit(p.scripts?.build ? 0 : 1)' "$PROJECT_DIR/package.json"; then
    /usr/bin/time -p npm --prefix "$PROJECT_DIR" run build
  fi
fi

if [[ ! -f "$STATIC_DIR/index.html" ]]; then
  if [[ -f "$PROJECT_DIR/index.html" ]]; then
    /usr/bin/time -p tar -C "$PROJECT_DIR" \
      --exclude='./dist' --exclude='./node_modules' --exclude='./.git' \
      --exclude='./.agents' --exclude='./.omgithub' --exclude='./.github' \
      -cf - . | /usr/bin/time -p tar -C "$STATIC_DIR" -xf -
  elif [[ -f "$PROJECT_DIR/build/index.html" ]]; then
    /usr/bin/time -p cp -a "$PROJECT_DIR/build/." "$STATIC_DIR/"
  elif [[ -f "$PROJECT_DIR/out/index.html" ]]; then
    /usr/bin/time -p cp -a "$PROJECT_DIR/out/." "$STATIC_DIR/"
  else
    /usr/bin/time -p node -e 'const fs=require("node:fs"); fs.mkdirSync(process.argv[1],{recursive:true}); fs.writeFileSync(process.argv[1]+"/index.html", "<!doctype html><html lang=\"en\"><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><title>PlayGround</title><body style=\"margin:0;min-height:100vh;display:grid;place-items:center;background:#101827;color:#eef5ff;font:16px system-ui,sans-serif\"><main style=\"max-width:38rem;padding:2rem;text-align:center\"><div style=\"font-size:3rem\">🎮</div><h1>PlayGround</h1><p>The project server is running, but no application entry point was found.</p><p>Add an <code>index.html</code> or a package build script to publish the app here.</p></main></body></html>")' "$STATIC_DIR"
  fi
fi

[[ -s "$STATIC_DIR/index.html" ]] || { echo "No built index.html found in $STATIC_DIR" >&2; exit 1; }
/usr/bin/time -p node -e 'const fs=require("node:fs"); const path=require("node:path"); fs.writeFileSync(process.argv[1], JSON.stringify({project:process.argv[2],directory:process.argv[3]}))' \
  "$OPENCODE_WEB_DIR/deployment-output.json" "$PROJECT_DIR" "$STATIC_DIR"

export STATIC_DIR PORT
/usr/bin/time -p node --input-type=module - "$STATIC_DIR" "$PORT" <<'NODE'
import { createServer } from 'node:http'
import { readFile, stat } from 'node:fs/promises'
import { resolve, extname, sep } from 'node:path'

const root = resolve(process.argv[2])
const port = Number(process.argv[3])
const types = {
  '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8', '.svg': 'image/svg+xml',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg',
  '.webp': 'image/webp', '.ico': 'image/x-icon', '.woff': 'font/woff',
  '.woff2': 'font/woff2', '.mp3': 'audio/mpeg', '.ogg': 'audio/ogg'
}

const server = createServer(async (request, response) => {
  try {
    const pathname = decodeURIComponent(new URL(request.url, 'http://localhost').pathname)
    let file = resolve(root, `.${pathname}`)
    if (file !== root && !file.startsWith(root + sep)) {
      response.writeHead(403).end('Forbidden')
      return
    }
    try {
      if ((await stat(file)).isDirectory()) file = resolve(file, 'index.html')
      await stat(file)
    } catch {
      file = resolve(root, 'index.html')
    }
    const body = await readFile(file)
    response.writeHead(200, { 'content-type': types[extname(file).toLowerCase()] || 'application/octet-stream', 'content-length': body.length, 'cache-control': 'no-cache' })
    if (request.method === 'HEAD') response.end()
    else response.end(body)
  } catch (error) {
    console.error(error)
    response.writeHead(500).end('Internal server error')
  }
})

server.listen(port, '0.0.0.0', () => console.log(`Serving ${root} on http://0.0.0.0:${port}`))
for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => server.close(() => process.exit(0)))
NODE
