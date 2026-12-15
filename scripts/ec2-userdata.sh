#!/bin/bash
# EC2 user-data: runs ONCE, as root, on the server's first boot.
# Log of this script on the server: /var/log/cloud-init-output.log
set -euxo pipefail

# 1. Add 2 GB swap so small instances don't run out of memory while building images
fallocate -l 2G /swapfile
chmod 600 /swapfile
mkswap /swapfile
swapon /swapfile
echo '/swapfile none swap sw 0 0' >> /etc/fstab

# 2. Install Docker Engine + the compose and buildx plugins (Docker's official install script)
curl -fsSL https://get.docker.com | sh
usermod -aG docker ubuntu   # lets the "ubuntu" user run docker without sudo

# 3. Get the app code
git clone https://github.com/Asif-nawaz-sbq/Mern-Docker-Compose.git /opt/mern
cd /opt/mern

# 4. Build the images and start the database, backend and frontend
docker compose up -d --build

# 5. Needed by the CI/CD deploy (scripts/deploy.sh)
snap install aws-cli --classic
chown -R ubuntu:ubuntu /opt/mern
