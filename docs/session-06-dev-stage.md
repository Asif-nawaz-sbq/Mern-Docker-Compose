# Session 6: A dev stage with its own CI/CD

```
dev branch  ── push ──► build + test ──► DEV server          (try things here)
     │ pull request
     ▼
main branch ── merge ─► build + test ──► PRODUCTION server   (real users)
```

| | Dev | Production |
|---|---|---|
| Branch | `dev` | `main` |
| Server | `mern-dev` | `mern-prod` |
| GitHub secrets | `DEV_SERVER_IP`, `DEV_SERVER_SSH_KEY` | `SERVER_IP`, `SERVER_SSH_KEY` |
| Database | its own postgres container | its own postgres container |

## Setup

1. **EC2 → Key Pairs → Actions → Import key pair**: name `mern-laptop`, paste the output of `cat ~/.ssh/mern.pub`.
2. **Launch** `mern-dev`: Ubuntu, t3.micro, key pair `mern-laptop`, ports 22 and 80 open, user data = `scripts/ec2-userdata.sh`.
3. Create GitHub's key on the dev server, then save it as `DEV_SERVER_SSH_KEY`, and the IP as `DEV_SERVER_IP`.
4. Push the `dev` branch. Only the dev server is updated.
5. Open a pull request from `dev` to `main`. Merging it deploys to production.

## Daily workflow

```bash
git switch dev
# edit, then:
git commit -am "My change" && git push     # goes to the dev server
# check the dev site, then open a pull request dev -> main
```

## Interview questions

| Question | Answer | Logic |
|---|---|---|
| Why have a dev stage? | To find problems before users do. | Breaking dev costs nothing. |
| How does code reach production? | Push to `dev`, test, pull request, review, merge to `main`. | Nobody pushes straight to production. |
| Why separate servers, databases and secrets? | A mistake in dev can't damage production. | Isolation. |
| What are dev, staging and production? | Dev: daily work. Staging: a copy of production for final checks. Production: real users. | Confidence grows at each stage. |
| Why should the stages be similar? | Otherwise a bug can appear only in production. | Avoids "it worked in dev". |
| What is a protected branch? | GitHub blocks direct pushes to `main` and requires a pull request and passing checks. | Rules are enforced, not just agreed. |
