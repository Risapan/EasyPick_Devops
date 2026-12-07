#!/bin/bash
# First boot of the EasyPick server: swap + Docker only.
# The app itself is deployed by Jenkins (scripts/ec2-deploy.sh via SSM).
set -euxo pipefail

# 2 GB swap: t3.micro has only 1 GB RAM
if [ ! -f /swapfile ]; then
    fallocate -l 2G /swapfile
    chmod 600 /swapfile
    mkswap /swapfile
    swapon /swapfile
    echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

# Docker Engine + compose plugin
curl -fsSL https://get.docker.com | sh
systemctl enable --now docker

mkdir -p /opt/easypick
