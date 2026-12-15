#!/bin/bash
# Back up the RDS PostgreSQL database to S3 with pg_dump.
# Usage:  ./scripts/backup-db.sh        (on the EC2 app server)
# Needs:  an IAM role on the EC2 with ssm:GetParameter on /mern/DATABASE_URL
#         and s3:PutObject on the backup bucket
set -euo pipefail
export PATH="$PATH:/snap/bin:/usr/local/bin"   # cron has a minimal PATH; aws may be a snap

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
BUCKET="mern-backups-$ACCOUNT_ID"               # bucket names are global, so add the account ID
FILE="pg-$(date +%F-%H%M).sql.gz"

# Read the connection string from SSM (never stored on disk)
DATABASE_URL=$(aws ssm get-parameter --name /mern/DATABASE_URL --with-decryption \
  --query Parameter.Value --output text)

# Run pg_dump from the official postgres image (no need to install it on the server),
# compress, and stream straight to S3
docker run --rm -e PGSSLMODE=require postgres:17 pg_dump --no-owner "$DATABASE_URL" \
  | gzip \
  | aws s3 cp - "s3://$BUCKET/postgres/$FILE"

echo "Backup uploaded: s3://$BUCKET/postgres/$FILE"
