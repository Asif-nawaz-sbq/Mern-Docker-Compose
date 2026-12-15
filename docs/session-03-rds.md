# Session 3: Move the database to Amazon RDS PostgreSQL

**Goal:** the app server runs in a public subnet, and the database runs on **RDS in private subnets**, reachable only from the app server.

```
Internet ──► app-sg (80) ──► EC2 app server  (public subnet, mern VPC)
                                   │  port 5432, allowed only from app-sg
                                   ▼
                             rds-sg ──► RDS PostgreSQL  (private subnets, 2 AZs)
                                          • automated backups (7 days)
                                          • password stored in SSM, not in code
```

**What changed in the code:** the backend now uses PostgreSQL (`pg`) instead of MongoDB.
- `DATABASE_URL` selects the database.
- `DB_SSL=true` turns on SSL using the RDS certificate bundle baked into the image.
- The frontend didn't change.
- Locally, `docker compose up` runs a `postgres` container instead of `mongodb`.

The playground resets everything, so this session rebuilds the network first. That takes about 10 minutes.

---

## Step 1: VPC (rebuild from Session 2)

**VPC → Create VPC → "VPC and more"**: name `mern`, `10.0.0.0/16`, **2 AZs**, **2 public + 2 private** subnets, NAT **None**, endpoints **None**.

## Step 2: Security Groups (the most important part of this session)

**EC2 → Security Groups → Create**, both in the **mern** VPC:

| Name | Inbound rules |
|---|---|
| `app-sg` | HTTP 80 from `0.0.0.0/0`; SSH 22 from `0.0.0.0/0` (for Instance Connect) |
| `rds-sg` | PostgreSQL **5432**, source: **`app-sg`** (pick the security group, **not** an IP range) |

**Why use a security group as the source?** It means "anything wearing the `app-sg` badge can connect." Servers can come and go and their IPs can change, and the rule still works. Nothing else on the internet, or even elsewhere in the VPC, can reach the database.

## Step 3: IAM role (rebuild from Session 2)

Create `mern-ec2-role` (trusted entity: EC2) with these policies:
- `AmazonSSMReadOnlyAccess`
- `AmazonS3FullAccess`
- `AmazonEC2ContainerRegistryPowerUser`
- `AmazonSSMManagedInstanceCore`

## Step 4: DB subnet group

**RDS → Subnet groups → Create**: name `mern-db-subnets`, VPC `mern`, choose both AZs, and select **only the 2 private subnets** (`10.0.128.0/20` and `10.0.144.0/20`).

**Why:** this decides where RDS puts the database. If you let the wizard choose, it may include public subnets.

## Step 5: Create the RDS database

**RDS → Create database → Standard create**:
- Engine: **PostgreSQL** (default version)
- Templates: **Free tier** or **Sandbox** (whichever the playground allows)
- DB instance identifier: `mern-db`
- Master username: `mernadmin`
- Credentials management: **Self managed**. Use a password of **letters and numbers only**, because symbols break the URL in Step 6.
- Instance class: `db.t3.micro` or `db.t4g.micro`
- Storage: gp3, 20 GiB, autoscaling **off**
- Connectivity:
  - **Don't connect to an EC2 compute resource**
  - VPC: `mern`
  - DB subnet group: `mern-db-subnets`
  - **Public access: No**
  - Security group: **choose existing → `rds-sg`** (remove `default`)
- **Additional configuration → Initial database name: `mern`**. Don't skip this: without it, the `mern` database doesn't exist.
- Backup retention: **7 days**
- Click **Create**. It takes 5–10 minutes, so do Steps 6 and 7 meanwhile.

## Step 6: Store the connection string in SSM

When the database shows **Available**, copy its **Endpoint** (for example `mern-db.abc123.us-east-1.rds.amazonaws.com`).

**Systems Manager → Parameter Store → Create**:
- Name: `/mern/DATABASE_URL`
- Type: **SecureString**
- Value: `postgres://mernadmin:YOURPASSWORD@YOUR-ENDPOINT:5432/mern`

## Step 7: Launch the app server

**EC2 → Launch instance**:
- Name `mern-server`, **Ubuntu 24.04**, `t3.small` (or `t2.micro`)
- Key pair: proceed without one (we use Instance Connect)
- Network: VPC `mern`, a **public** subnet, **Auto-assign public IP: Enable**
- Security group: **`app-sg`**
- Advanced → IAM instance profile: **`mern-ec2-role`**
- Advanced → User data: paste the contents of `scripts/ec2-userdata.sh`
- Launch, wait about 5 minutes, then connect with **EC2 Instance Connect**.

At this point the app runs with the local `postgres` container. Check it with `cd /opt/mern && docker ps`.

## Step 8: Switch the app to RDS

On the server:
```bash
sudo su - ubuntu
cd /opt/mern
sudo chown -R ubuntu:ubuntu /opt/mern
sudo snap install aws-cli --classic          # skip if `aws --version` works

TOKEN=$(curl -sX PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
export AWS_REGION=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/placement/region)

export DATABASE_URL=$(aws ssm get-parameter --name /mern/DATABASE_URL --with-decryption --query Parameter.Value --output text)
export DB_SSL=true

docker compose up -d --no-deps backend      # recreate only the backend, now pointing at RDS
docker compose restart frontend             # nginx looks up the new backend container's address
docker compose stop postgres                # the local DB isn't needed any more
docker compose logs backend
```
The logs should end with `Connected to PostgreSQL, table 'records' is ready`. Open `http://<public-ip>` and add records.

## Step 9: Prove the data is really in RDS

```bash
docker run --rm -e PGSSLMODE=require postgres:17 psql "$DATABASE_URL" -c 'SELECT * FROM records;'
```

Then confirm the database is private. From **your laptop**, try `nc -zv YOUR-ENDPOINT 5432`. It times out because the database has no public access.

## Step 10: Backups

**RDS automated backups are already on** (7 days). Try both of these:
1. **RDS → mern-db → Actions → Take snapshot** → name it `mern-manual-1`.
2. **Point-in-time restore:** **Actions → Restore to point in time** shows that you can restore to any second in the last 7 days. Just look at the page; don't run it, because it creates a second database.

**Logical backup to S3** (a portable `.sql` file you could load anywhere):
```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
aws s3 mb s3://mern-backups-$ACCOUNT_ID
./scripts/backup-db.sh
aws s3 ls s3://mern-backups-$ACCOUNT_ID/postgres/
```

## Step 11: Explore (if time is left)

- **Monitoring tab:** CPU, connections, free storage. These are what you'd set alarms on.
- **Configuration tab:** engine version, parameter group, encryption.
- **Modify → Multi-AZ: Yes** to see the option. It creates a standby copy in another AZ. Don't apply it; it takes about 15 minutes.

## Step 12: Save your work

```bash
git add . && git commit -m "Session 3: RDS PostgreSQL notes" && git push
```

---

## Interview questions: Session 3

| # | Question | Answer | Logic |
|---|---|---|---|
| 1 | Why put RDS in a private subnet with "Public access: No"? | Only the app needs the database. The internet never does. | The smaller the attack surface, the better. DBs are the #1 target. |
| 2 | How do you allow only the app server to reach the DB? | In `rds-sg`, allow 5432 with **source = `app-sg`** (a security group reference). | It works even when app IPs change or scale. Never open 5432 to `0.0.0.0/0`. |
| 3 | What is a DB subnet group? | The list of subnets (at least 2 AZs) where RDS may place the DB and its standby. | It controls placement, and should list private subnets only. |
| 4 | Multi-AZ vs Read Replica? | **Multi-AZ:** a synchronous standby in another AZ with automatic failover. It's for **availability** and doesn't serve reads. **Read replica:** an asynchronous copy that serves **reads**, for **scaling**. | High availability vs scaling: a very common interview question. |
| 5 | Automated backups vs manual snapshots? | Automated: daily backups plus logs, kept 1–35 days, with **point-in-time restore**, deleted with the DB. Manual: kept until you delete them. | Take a manual snapshot before risky changes or deleting a database. |
| 6 | What does point-in-time restore do? | It creates a **new** DB instance as of any second in the retention window. | Recovery from "someone ran `DELETE` without `WHERE`". |
| 7 | How is the DB password kept out of code? | In an SSM SecureString (or Secrets Manager with rotation), loaded into an env var at startup. | Secrets are never in git, images or logs. |
| 8 | Why SSL to RDS, and why the CA bundle? | It encrypts traffic, and verifying the certificate proves you're talking to the real RDS. | It defends against snooping and man-in-the-middle attacks. Newer RDS Postgres versions require SSL by default. |
| 9 | Your app can't connect to RDS. How do you debug it? | Check in this order: (1) SG rule 5432 from the app's SG, (2) same VPC and route, (3) endpoint, port and DB name, (4) username and password, (5) SSL setting. Test with `nc -zv host 5432`, then `psql`. | Go from the network up to the app. A timeout means network or SG; an auth error means credentials. |
| 10 | Why use a connection pool? | Opening a DB connection is slow, and RDS has a max connection limit. A pool reuses a few connections. | With many app containers, use **RDS Proxy** to pool across all of them. |
| 11 | RDS vs running Postgres yourself on EC2? | RDS handles patching, backups, failover and monitoring. On EC2 you do all of that. | You pay more for RDS but save engineering time and risk, so companies choose RDS. |
| 12 | `pg_dump` vs RDS snapshot? | A snapshot is a block-level copy that only restores into RDS. `pg_dump` is a portable SQL file. | Snapshots for fast recovery. Dumps for migrations, copies to other accounts, and long-term archives. |
