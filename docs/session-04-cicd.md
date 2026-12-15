# Session 4: CI/CD with GitHub Actions (simple version)

```
git push ─► build (on GitHub): build images ─► test them ─► store them in GHCR
                                                              │
            deploy: the EC2 server downloads the images and restarts the app
```

## Step 1: Create a key for GitHub (on the server)

```bash
ssh-keygen -t ed25519 -f ~/.ssh/github -N ""
cat ~/.ssh/github.pub >> ~/.ssh/authorized_keys
cat ~/.ssh/github
```
**Why:** GitHub needs a way to log in to the server. The public key stays on the server; GitHub gets the private key.

## Step 2: Add two secrets in GitHub

**Repo → Settings → Secrets and variables → Actions → New repository secret**
- `SERVER_IP`: the server's public IP
- `SERVER_SSH_KEY`: everything the last command printed, including the BEGIN and END lines

The Security Group must allow port 22, because GitHub connects from changing IPs.

## Step 3: Push, then watch the Actions tab

Every push to `main` now builds, tests and deploys. The server never builds anything.

Images are stored in **GHCR** (GitHub Container Registry) as `ghcr.io/asif-nawaz-sbq/mern-backend:<commit SHA>`
and `mern-frontend:<commit SHA>`. The server logs in with a temporary token that expires when the job ends.

## New server?

Launch it with `scripts/ec2-userdata.sh`, repeat Step 1, update both secrets, then run the workflow. It starts the app.

## Interview questions

| Question | Answer | Logic |
|---|---|---|
| What is CI? | Every push is built and tested automatically. | Catch bugs before users do. |
| What is CD? | Code that passes is released automatically. | No manual, error-prone deploys. |
| What happens if the test fails? | `needs: test` stops the deploy; the live site keeps running. | Broken code never reaches users. |
| Why use GitHub Secrets? | They are encrypted and hidden in logs. | Keys must never be in the code. |
| How do you roll back here? | `git revert <commit>` and push. | The pipeline deploys the old code again. |
| Why not build on the production server? | Building uses CPU, memory and disk that the live app needs. | Build once in CI; the server only runs. |
| What is a container registry? | Storage for Docker images: GHCR, ECR, Docker Hub. | CI pushes images there and servers pull them. |
| Why tag images with the commit SHA? | Each image maps to exactly one version of the code. | You know what is running. |
| What would a bigger company improve? | Avoid open SSH and deploy with no downtime. | This version has a few seconds of downtime. |
