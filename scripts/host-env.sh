# Sourced by the pipeline: settings that depend on which machine this is.
# On EC2 it exports the public URLs and the database password; elsewhere the
# localhost defaults in compose.yaml apply.
EC2_DIR=${EC2_DIR:-/var/lib/jenkins/easypick}

if [ -d "$EC2_DIR" ]; then
    # Generated once, kept outside the workspace
    if [ ! -f "$EC2_DIR/db.env" ]; then
        (umask 077; echo "MYSQL_ROOT_PASSWORD=$(openssl rand -hex 24)" > "$EC2_DIR/db.env")
    fi
    MYSQL_ROOT_PASSWORD=$(sed -n 's/^MYSQL_ROOT_PASSWORD=//p' "$EC2_DIR/db.env")

    # Public IP of this instance (IMDSv2)
    IMDS=http://169.254.169.254/latest
    IMDS_TOKEN=$(curl -sf -m 3 -X PUT "$IMDS/api/token" -H 'X-aws-ec2-metadata-token-ttl-seconds: 60' || true)
    PUBLIC_IP=$(curl -sf -m 3 -H "X-aws-ec2-metadata-token: $IMDS_TOKEN" "$IMDS/meta-data/public-ipv4" || true)
    PUBLIC_IP=${PUBLIC_IP:-localhost}

    VITE_API_URL=http://$PUBLIC_IP:8000
    FRONTEND_URL=http://$PUBLIC_IP:5173
    export MYSQL_ROOT_PASSWORD VITE_API_URL FRONTEND_URL
fi
