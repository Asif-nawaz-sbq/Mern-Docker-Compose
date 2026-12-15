#!/bin/bash
# Deploy one image version on this server. Run as root by GitHub Actions through SSM.
# Usage: scripts/deploy.sh <image-tag>      (the tag is a git commit SHA)
set -euo pipefail
export HOME=/root PATH="$PATH:/snap/bin:/usr/local/bin"
export IMAGE_TAG="${1:?usage: deploy.sh <image-tag>}"
cd "$(dirname "$0")/.."

# Region comes from the instance metadata service (IMDSv2)
TOKEN=$(curl -fsSX PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
AWS_REGION=$(curl -fsS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/placement/region)
export AWS_REGION
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export REGISTRY="$ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com"

aws ecr get-login-password | docker login --username AWS --password-stdin "$REGISTRY"
docker compose pull backend frontend

# RDS if /mern/DATABASE_URL exists, otherwise the local postgres container.
# Any other SSM error stops the deploy, so we never switch databases by accident.
if OUT=$(aws ssm get-parameter --name /mern/DATABASE_URL --with-decryption \
           --query Parameter.Value --output text 2>&1); then
  echo "Database: RDS"
  export DATABASE_URL="$OUT" DB_SSL=true
  docker compose up -d --no-build --no-deps backend frontend
  docker compose stop postgres
elif [[ "$OUT" == *ParameterNotFound* ]]; then
  echo "Database: local postgres container"
  docker compose up -d --no-build
else
  echo "Could not read /mern/DATABASE_URL: $OUT" >&2
  exit 1
fi

docker compose restart frontend   # nginx looks up the new backend container's address
docker image prune -f
echo "Deployed $IMAGE_TAG"
