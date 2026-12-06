#!/bin/bash
# Starts the images this build just tested as the local app on
# http://localhost:5173 (frontend) and http://localhost:8000 (backend).
# Database data is kept between deployments.
# Needs IMAGE_TAG, MYSQL_ROOT_PASSWORD, MYSQL_DATABASE, FRONTEND_URL.
set -euo pipefail

# CI deletes its own tag when the build ends, so deploy under a lasting one
for name in frontend backend; do
    docker tag "risapan07/easypick-$name:$IMAGE_TAG" "risapan07/easypick-$name:local"
done
export IMAGE_TAG=local

docker compose up -d --no-build

# Read-only checks; a 401 for an unknown user proves the database connection works
for _ in $(seq 1 30); do
    web=$(curl -s -m 5 -o /dev/null -w '%{http_code}' http://localhost:5173/ || true)
    api=$(curl -s -m 5 -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' \
        -d '{"email":"nobody@example.com","password":"x"}' http://localhost:8000/api/auth/login || true)
    echo "frontend=$web login=$api (want 200 and 401)"
    if [ "$web" = 200 ] && [ "$api" = 401 ]; then
        echo 'EasyPick is running at http://localhost:5173'
        exit 0
    fi
    sleep 3
done
docker compose ps -a
docker compose logs --tail=50 backend
exit 1
