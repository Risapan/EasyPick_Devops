#!/bin/bash
# Starts the images this build made (IMAGE_TAG) as the real app on ports 5173
# and 8000. Database data is kept between deployments.
set -euo pipefail
cd "$(dirname "$0")/.."
{ set +x; } 2>/dev/null
. ./scripts/host-env.sh

# Project names decide which database volume is used, so they must not change
if [ -d "$EC2_DIR" ]; then
    export COMPOSE_PROJECT_NAME=easypick
else
    # Same as a manual `docker compose up` in the EasyPick_Devops folder
    export COMPOSE_PROJECT_NAME=easypick_devops
fi

# The pipeline deletes its own tag when the build ends, so deploy under a lasting one
for name in frontend backend; do
    docker tag "risapan07/easypick-$name:$IMAGE_TAG" "risapan07/easypick-$name:local"
done
export IMAGE_TAG=local

docker compose up -d --no-build

# Read-only checks; a 401 for an unknown user proves the database connection works
for _ in $(seq 1 40); do
    web=$(curl -s -m 5 -o /dev/null -w '%{http_code}' http://localhost:5173/ || true)
    api=$(curl -s -m 5 -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' \
        -d '{"email":"nobody@example.com","password":"x"}' http://localhost:8000/api/auth/login || true)
    echo "frontend=$web login=$api (want 200 and 401)"
    if [ "$web" = 200 ] && [ "$api" = 401 ]; then
        echo "EasyPick is running at ${FRONTEND_URL:-http://localhost:5173}"
        # Free disk space on the small EC2 VM
        if [ -d "$EC2_DIR" ]; then docker image prune -f; fi
        exit 0
    fi
    sleep 3
done
docker compose ps -a
docker compose logs --tail=50 backend
exit 1
