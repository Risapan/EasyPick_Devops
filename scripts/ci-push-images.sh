#!/bin/bash
# Builds the images for Intel (EC2) and ARM (Mac) and pushes them to Docker Hub
# as :<build number> and :latest.
# Needs BUILD_NUMBER, DOCKERHUB_USER and DOCKERHUB_TOKEN.
# DRY_RUN=1 builds both platforms without logging in or pushing.
set -euo pipefail

# Use the builder from ci-enable-qemu.sh if this machine needed one. Its settings must
# be found even after the config directory changes below.
if docker buildx inspect easypick-multiarch >/dev/null 2>&1; then
    export BUILDX_CONFIG=${BUILDX_CONFIG:-${DOCKER_CONFIG:-$HOME/.docker}/buildx}
    export BUILDX_BUILDER=easypick-multiarch
fi

if [ -z "${DRY_RUN:-}" ]; then
    OUTPUT=--push
    # Pin the current Docker endpoint, then use a private config directory so the
    # login never reaches the Mac keychain and disappears when the script ends.
    DOCKER_HOST=$(docker context inspect --format '{{.Endpoints.docker.Host}}')
    export DOCKER_HOST
    PLUGINS=$(docker info --format '{{range .ClientInfo.Plugins}}{{if eq .Name "buildx"}}{{.Path}}{{end}}{{end}}')
    DOCKER_CONFIG=$(mktemp -d)
    export DOCKER_CONFIG
    trap 'rm -rf "$DOCKER_CONFIG"' EXIT
    # The auths entry stops docker login from choosing the keychain by default
    printf '{"auths":{"https://index.docker.io/v1/":{}},"cliPluginsExtraDirs":["%s"]}' "$(dirname "$PLUGINS")" > "$DOCKER_CONFIG/config.json"
    printf '%s' "$DOCKERHUB_TOKEN" | docker login -u "$DOCKERHUB_USER" --password-stdin
else
    OUTPUT=--output=type=cacheonly
fi

push() {
    local image=risapan07/easypick-$1 context=$2
    docker buildx build \
        --platform linux/amd64,linux/arm64 $OUTPUT \
        -t "$image:$BUILD_NUMBER" -t "$image:latest" "$context"
    echo "Done: $image:$BUILD_NUMBER and $image:latest"
}

push backend  ./Backend
push frontend ./Frontend
