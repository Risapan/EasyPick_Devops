#!/bin/bash
# Lets this machine build and run both x86 (amd64) and ARM (arm64) images.
# Skips anything that is already set up.
set -euo pipefail

# QEMU emulates the other processor type. Docker Desktop includes it; Linux needs it
# installed, which takes a privileged container.
has_both() {
    local platforms
    platforms=$(docker buildx inspect --bootstrap 2>/dev/null | grep -i '^Platforms:' || true)
    [[ $platforms == *linux/amd64* && $platforms == *linux/arm64* ]]
}
if has_both; then
    echo 'QEMU is already enabled'
else
    docker run --privileged --rm tonistiigi/binfmt:qemu-v9.2.2 --install amd64,arm64
fi

# Docker's classic image store can't hold multi-platform images, so it needs a separate builder
if docker info --format '{{.DriverStatus}}' | grep -q containerd.snapshotter; then
    echo 'Multi-platform builds: built in'
elif docker buildx inspect easypick-multiarch >/dev/null 2>&1; then
    echo 'Multi-platform builds: builder already exists'
else
    docker buildx create --name easypick-multiarch --driver docker-container
fi

# Prove that both really run
for arch in amd64 arm64; do
    echo "linux/$arch runs as: $(docker run --rm --platform "linux/$arch" "$(
        # Pulled by digest per platform, so the two don't overwrite each other's tag
        docker buildx imagetools inspect alpine:3 --format \
            "{{range .Manifest.Manifests}}{{if .Platform}}{{if eq .Platform.Architecture \"$arch\"}}alpine@{{.Digest}}{{end}}{{end}}{{end}}"
    )" uname -m)"
done
