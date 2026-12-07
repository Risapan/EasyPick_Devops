#!/bin/sh
# Runs code checks in a Node container; only Docker is needed on the host.
# Usage: ci-code-checks.sh backend|frontend
set -eu
cd "$(dirname "$0")/.."

case "$1" in
    backend)  dir=Backend;  checks='find . -name "*.js" -not -path "./node_modules/*" -print0 | xargs -0 -n1 node --check' ;;
    frontend) dir=Frontend; checks='npm run lint; npm run build' ;;
    *) echo "Usage: $0 backend|frontend"; exit 2 ;;
esac

# Source goes in over stdin instead of a bind mount: no file-sharing or ownership issues.
# The named volume caches npm downloads, so later builds survive a slow network.
tar -C "$dir" --exclude node_modules --exclude dist --exclude .env -cf - . |
    docker run --rm -i -v easypick-npm-cache:/root/.npm node:22-alpine sh -euc "
        mkdir /app && cd /app && tar xf -
        npm ci --no-fund --no-audit --prefer-offline --fetch-retries=5
        $checks
        npm audit --omit=dev --audit-level=critical
    "
