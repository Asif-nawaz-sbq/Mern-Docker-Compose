# Session 2: IAM role, ECR, SSM Parameter Store, VPC

**Goal:**
- The server gets AWS permissions without any access keys (IAM role).
- Your images are stored in AWS's registry (ECR).
- The DB connection string lives in SSM Parameter Store, not in code.
- You build a production-style network (VPC).

If the playground was reset, redo Session 1 first (about 10 minutes): launch Ubuntu, connect with Instance Connect, then `git clone` and `docker compose up -d --build`.

---

## Part A: Give the server an IAM role (no keys on the server)

1. **IAM → Roles → Create role** → Trusted entity: **AWS service → EC2**.
2. Attach these policies:
   - `AmazonEC2ContainerRegistryPowerUser` (push and pull images)
   - `AmazonSSMReadOnlyAccess` (read parameters)
   - `AmazonSSMManagedInstanceCore` (lets you use Session Manager later)
3. Name it `mern-ec2-role` and click **Create**.
4. **EC2 → select your server → Actions → Security → Modify IAM role** → `mern-ec2-role` → **Update**.

On the server:
```bash
sudo snap install aws-cli --classic       # skip if `aws --version` already works

# Ask the instance metadata service (IMDSv2) which region we're in
TOKEN=$(curl -sX PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
export AWS_REGION=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/placement/region)

aws sts get-caller-identity               # shows ...assumed-role/mern-ec2-role/... : the role works
```
**Why:** the server gets temporary credentials from the role that rotate automatically. There are no keys to leak, and `aws configure` is never needed on a server.

## Part B: Push your images to ECR

1. **ECR → Create repository** → name `mern-backend` (Private) → Create. Do the same for `mern-frontend`.

2. On the server:
```bash
cd ~/Mern-Docker-Compose
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGISTRY=$ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com

# Log Docker in to ECR (the token is valid for 12 hours)
aws ecr get-login-password | docker login --username AWS --password-stdin $REGISTRY

# Tag the local images with the ECR address + a version, then push
docker tag mern-docker-compose-backend:latest  $REGISTRY/mern-backend:v1
docker tag mern-docker-compose-frontend:latest $REGISTRY/mern-frontend:v1
docker push $REGISTRY/mern-backend:v1
docker push $REGISTRY/mern-frontend:v1
```
3. Open both repositories in the console. You'll see the `v1` image, its size and its digest (`sha256:...`).

**Why:** ECS (Session 3) and CI/CD (Session 4) pull images from a registry, not from your laptop. The tag `v1`, and later the git commit SHA, tells you exactly which code is running.

## Part C: Store MONGO_URI in SSM Parameter Store

> **Note:** since Session 3 the app uses PostgreSQL, and the variable is `DATABASE_URL` (parameter `/mern/DATABASE_URL`).
> The steps below are what was done in Session 2 with MongoDB. The idea is the same.

1. **Systems Manager → Parameter Store → Create parameter**:
   - Name: `/mern/MONGO_URI`
   - Type: **SecureString** (encrypted with KMS)
   - Value: `mongodb://mongodb:27017`
2. On the server, pull the latest code. `docker-compose.yaml` now reads `MONGO_URI` from the environment:
```bash
git pull
export MONGO_URI=$(aws ssm get-parameter --name /mern/MONGO_URI --with-decryption \
  --query Parameter.Value --output text)
echo $MONGO_URI
docker compose up -d                       # backend is recreated with the value from SSM
docker compose exec backend printenv MONGO_URI
```

**Why:** connection strings and passwords never go into git. You change the value in one place, and access to it is controlled by IAM.
In Session 3 the value becomes a MongoDB Atlas URL with a password, and that's when this really matters.

## Part D: Build a production-style VPC

1. **VPC → Create VPC → "VPC and more"**:
   - Name: `mern`, IPv4 CIDR: `10.0.0.0/16`
   - Availability Zones: **2**
   - Public subnets: **2**, Private subnets: **2**
   - NAT gateways: **None** (we add one in Session 3 if needed). VPC endpoints: **None**
   - Click **Create VPC**.
2. Look at what was made. **Resource map** shows it as a picture:
   - **Route tables:** the public one has `0.0.0.0/0 → igw-...`. The private ones have **no** internet route.
   - **Subnets:** for example `10.0.0.0/20` (public) and `10.0.128.0/20` (private), in 2 different AZs.
3. Test it. **Launch** a t2.micro **without a key**, in the `mern` VPC, in a **private** subnet, with auto-assign public IP **Disabled**.
   Try **Connect → EC2 Instance Connect**. It fails: there's no public IP and no route to the internet. That's what "private" means.
   Terminate it after the test.

**Why:** in production, only the load balancer sits in public subnets. Apps and databases go in private subnets, where the internet can't reach them.
Using 2 AZs means one data-centre outage doesn't take you down.

## Part E: Save your work

On your laptop:
```bash
git add docs && git commit -m "Session 2 notes" && git push
```

---

## Interview questions: Session 2

| # | Question | Answer | Logic |
|---|---|---|---|
| 1 | How does an app on EC2 get AWS permissions? | Through an **IAM role** attached as an *instance profile*. The SDK/CLI reads temporary credentials from the metadata service. | No keys stored on disk, and they rotate automatically. Never run `aws configure` on a server. |
| 2 | What is IMDSv2, and why use it? | The metadata service at `169.254.169.254`. v2 requires a session token from a PUT request first. | It blocks SSRF attacks that trick an app into leaking the role's credentials (the Capital One breach). |
| 3 | What makes a subnet public or private? | Only its **route table**. Public has `0.0.0.0/0 → Internet Gateway`, private doesn't. | The name means nothing; the route decides. |
| 4 | Internet Gateway vs NAT Gateway? | IGW: two-way internet for public subnets. NAT: **outbound only** for private subnets, for example to download updates. | Private servers can reach out, but nobody can reach in. |
| 5 | Why 2+ Availability Zones? | An AZ is a separate data centre. Spreading across AZs survives one going down. | High availability is a basic production rule. |
| 6 | What does `10.0.0.0/16` mean? | The first 16 bits are fixed, which gives 65,536 addresses. A `/20` subnet has 4,096 (AWS reserves 5 per subnet). | Plan CIDRs so VPCs don't overlap if you ever connect them (peering, VPN). |
| 7 | What is ECR? How does Docker log in? | AWS's private image registry. `aws ecr get-login-password` gives a 12-hour token for `docker login`. | IAM controls who can push and pull, with no separate registry passwords. |
| 8 | Why not deploy the `latest` tag? | `latest` moves, so you can't tell what's running or roll back. Use versions or the git SHA. Enable **tag immutability**. | Every deploy should be traceable and reversible. |
| 9 | Parameter Store vs Secrets Manager? | Parameter Store: free (standard tier), stores config and SecureStrings. Secrets Manager: paid, adds **automatic rotation** and cross-account sharing. | Parameter Store for config and simple secrets, Secrets Manager for DB passwords that need rotation. |
| 10 | What is a SecureString? | A parameter encrypted with KMS. Reading it needs `--with-decryption` and KMS permission. | Two locks: IAM on the parameter *and* on the key. |
| 11 | Private servers have no internet. How do they pull from ECR without a NAT? | **VPC endpoints** (PrivateLink) for ECR/S3/SSM keep the traffic inside AWS. | Cheaper and more secure than NAT, a common production design. |
