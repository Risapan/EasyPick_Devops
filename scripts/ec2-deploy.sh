#!/bin/bash
# Runs ON the AWS EC2 server (as root), sent by Jenkins through AWS SSM.
# Pulls the given image tag from Docker Hub and restarts the app.
# Usage: ec2-deploy.sh <image-tag> <git-commit>
set -euo pipefail
TAG=$1
COMMIT=$2
APP_DIR=/opt/easypick
RAW=https://raw.githubusercontent.com/Risapan/EasyPick_Devops/$COMMIT

# First deploy: wait until user_data has finished installing Docker
cloud-init status --wait >/dev/null || true
# user_data runs only once, so install Docker here if that attempt failed
docker compose version >/dev/null 2>&1 || curl -fsSL https://get.docker.com | sh
docker compose version >/dev/null || { echo 'ERROR: Docker is not installed (check /var/log/cloud-init-output.log)'; exit 1; }

mkdir -p "$APP_DIR"
cd "$APP_DIR"

# Compose file and DB schema from the exact commit Jenkins built
curl -fsSL -o compose.yaml "$RAW/compose.prod.yaml"
curl -fsSL -o schema.sql "$RAW/Backend/schema.sql"

# Secrets: generated once on this server, never in Git or Terraform state
if [ ! -f db.env ]; then
    (umask 077; echo "MYSQL_ROOT_PASSWORD=$(openssl rand -hex 24)" > db.env)
fi
grep -q '^JWT_SECRET=' db.env || echo "JWT_SECRET=$(openssl rand -hex 32)" >> db.env
set -a
. ./db.env
set +a
export IMAGE_TAG=$TAG

docker compose pull
docker compose up -d --remove-orphans

# Read-only checks; a 401 for an unknown user proves the backend can reach MySQL
for _ in $(seq 1 60); do
    web=$(curl -s -m 5 -o /dev/null -w '%{http_code}' http://localhost/ || true)
    api=$(curl -s -m 5 -o /dev/null -w '%{http_code}' -H 'Content-Type: application/json' \
        -d '{"email":"nobody@example.com","password":"x"}' http://localhost/api/auth/login || true)
    echo "frontend=$web login=$api (want 200 and 401)"
    if [ "$web" = 200 ] && [ "$api" = 401 ]; then
        echo "$TAG" > deployed-tag
        docker image prune -af >/dev/null   # free disk: old tags are no longer used
        echo "EasyPick $TAG is running"
        exit 0
    fi
    sleep 5
done
docker compose ps -a
docker compose logs --tail=50 backend
exit 1
