#!/usr/bin/env bash
set -euo pipefail

: "${CAPTURE_URL:?Set CAPTURE_URL to the exact preview URL to capture.}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR to the evidence output directory.}"
: "${RUNTIME_DIR:?RUNTIME_DIR must point to the installed OMGithub runtime.}"

case "$CAPTURE_URL" in
  http://*|https://*) ;;
  *) echo "CAPTURE_URL must be an absolute HTTP(S) URL: $CAPTURE_URL" >&2; exit 1 ;;
esac
/usr/bin/time -p mkdir -p "$CAPTURE_DIR"

# The runtime capture opens the URL in its own Chromium instance, waits for
# the page/fonts to render, writes both viewport screenshots, then closes it.
export CAPTURE_STRICT=1
/usr/bin/time -p node "$RUNTIME_DIR/scripts/default-capture.mjs"

/usr/bin/time -p node -e '
const fs = require("node:fs");
const path = require("node:path");
const dir = process.argv[1];
for (const name of ["final-desktop.png", "final-mobile.png"]) {
  const file = path.join(dir, name);
  const bytes = fs.readFileSync(file);
  if (bytes.length < 100 || bytes.subarray(0, 8).toString("hex") !== "89504e470d0a1a0a") {
    throw new Error(`Missing or invalid screenshot: ${file}`);
  }
  console.log(`Verified ${file} (${bytes.length} bytes)`);
}
' "$CAPTURE_DIR"
