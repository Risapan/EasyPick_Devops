#!/bin/bash
# Downloads the pushed images from Docker Hub and runs them on x86 and ARM.
# Needs BUILD_NUMBER.
set -euo pipefail

for arch in amd64 arm64; do
    p="linux/$arch"
    # bcrypt is native code, so this fails if it was built for the wrong processor
    docker run --rm --pull always -q --platform "$p" "risapan07/easypick-backend:$BUILD_NUMBER" \
        node -e "require('bcrypt').hashSync('test', 4); console.log('PASS  backend on $p (' + process.arch + ')')"
    docker run --rm --pull always -q --platform "$p" "risapan07/easypick-frontend:$BUILD_NUMBER" \
        sh -c "nginx -t -q && test -s /usr/share/nginx/html/index.html && echo \"PASS  frontend on $p (\$(uname -m))\""
done
docker image rm "risapan07/easypick-backend:$BUILD_NUMBER" "risapan07/easypick-frontend:$BUILD_NUMBER" >/dev/null || true
