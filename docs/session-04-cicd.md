# Session 4: CI/CD with GitHub Actions

**Goal:** `git push` tests the code, builds the images, pushes them to ECR and updates the server, with no SSH and no AWS keys stored in GitHub.

```
git push ─► test ─────────► build ───────────► deploy ─────────────► smoke test
            API + Postgres   images tagged      SSM runs deploy.sh     curl the
            frontend build   with commit SHA,   on the server          live site
                             pushed to ECR
```

| File | Job |
|---|---|
| `.github/workflows/deploy.yml` | The pipeline |
| `scripts/deploy.sh` | Runs on the server: pulls the new images and restarts the app |
| `docker-compose.yaml` | `image:` lines let the same file use local or ECR images |

RDS is optional today. If `/mern/DATABASE_URL` exists in SSM, the deploy uses RDS. If not, it uses the local `postgres` container.

## Step 1: ECR repositories

**ECR → Create repository** (Private, tags **Mutable**): `mern-backend` and `mern-frontend`.

## Step 2: Role for the server

**IAM → Roles → Create role → AWS service → EC2**, name `mern-ec2-role`, with:
- `AmazonSSMManagedInstanceCore` (lets SSM run commands on it)
- `AmazonSSMReadOnlyAccess` (reads the database URL)
- `AmazonEC2ContainerRegistryReadOnly` (pulls images)

## Step 3: Let GitHub log in to AWS (OIDC)

1. **IAM → Identity providers → Add provider → OpenID Connect**
   - Provider URL: `https://token.actions.githubusercontent.com`
   - Audience: `sts.amazonaws.com`
2. **IAM → Roles → Create role → Web identity**
   - Choose that provider and audience
   - Organization `Asif-nawaz-sbq`, repository `Mern-Docker-Compose`, branch `main`
   - Policies: `AmazonEC2ContainerRegistryPowerUser`, `AmazonSSMFullAccess`, `AmazonEC2ReadOnlyAccess`
   - Name: `github-actions-mern`
3. Copy the role's **ARN**.

**Why:** GitHub proves which repo and branch is running, and AWS returns credentials that expire. There is no long-lived key to leak.
In production, replace `AmazonSSMFullAccess` with a policy that allows `ssm:SendCommand` on this one server only.

## Step 4: GitHub settings

**Repo → Settings → Secrets and variables → Actions**
- **Secrets** tab: `AWS_ROLE_ARN` = the ARN from Step 3
- **Variables** tab: `AWS_REGION` = your playground region

## Step 5: Push

```bash
cd ~/MERN-docker-compose
git add .
git commit -m "PostgreSQL backend, CI/CD pipeline and session notes"
git push
```
Open the repo's **Actions** tab. `test` and `build` should turn green. `deploy` fails with "No running instance named mern-server" because there is no server yet.

## Step 6: Launch the server

**EC2 → Launch instance**
- Name: **`mern-server`** (the pipeline finds it by this name)
- Ubuntu 24.04, `t3.small`, no key pair, public IP **enabled**
- Security group: HTTP 80 from anywhere
- Advanced → IAM instance profile: `mern-ec2-role`
- Advanced → User data: paste `scripts/ec2-userdata.sh`

Launch it **after** Step 5, because it clones the code from GitHub. Wait about 5 minutes until `http://<public-ip>` opens.

## Step 7: Deploy

**Actions → the failed run → Re-run failed jobs.** When `deploy` is green, its log ends with `Live: http://...`.

## Step 8: See it work

1. Change some visible text in `mern/frontend/src`, then commit and push. The site updates by itself.
2. **Break it:** put a syntax error in `mern/backend/server.js` and push. `test` fails, nothing is deployed, and the live site stays up. Fix it and push again.
3. **Roll back:** Actions → CI/CD → **Run workflow** → paste the full 40-character SHA of an older successful build. It skips the build and deploys the old image.

## Common errors

| Error | Cause |
|---|---|
| Push rejected, mentions `workflow` scope | Your GitHub token needs the `workflow` permission |
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | Wrong org, repo or branch in the role's trust policy (it is case-sensitive) |
| `repository ... does not exist` | ECR repo missing, or `AWS_REGION` is wrong |
| `InvalidInstanceId` from SSM | Role not attached, or the server is still booting. Wait, then re-run |

## New playground session

Repeat Steps 1–3 and 6, update `AWS_ROLE_ARN` if the account changed, then run the workflow. Terraform will automate this later.

---

## Interview questions: Session 4

| # | Question | Answer | Logic |
|---|---|---|---|
| 1 | CI vs CD? | CI tests and builds every change. Continuous delivery keeps it ready to release; continuous deployment releases it automatically. | Small, frequent releases are easier to debug. |
| 2 | Why OIDC instead of access keys in GitHub? | GitHub gets short-lived credentials, limited to one repo and branch. | There is no permanent key to steal. |
| 3 | Why tag images with the commit SHA? | Each image maps to exactly one version of the code. | You know what is running and can roll back to it. |
| 4 | Why build once and deploy that same image? | What you tested is what you run. | Rebuilding on the server can give a different result. |
| 5 | How do you deploy without SSH? | SSM Run Command: the agent on the server connects out to AWS. | No open port 22, access through IAM, and every command is logged. |
| 6 | How do you roll back? | Deploy the previous image tag. Nothing is rebuilt. | Restore service first, investigate after. |
| 7 | What is a smoke test? | A quick check of the live site right after a deploy. | "Containers started" doesn't mean "the app works". |
| 8 | What does `concurrency` do? | Allows only one deploy at a time. | Two overlapping deploys could leave mixed versions. |
| 9 | Does this pipeline have downtime? | Yes, a few seconds while containers are replaced. | Rolling deploys on ECS behind a load balancer fix this. |
| 10 | A rollback doesn't fix the problem. Why? | A database change may not match the old code. | Make schema changes backward-compatible. |
