# Session 4: CI/CD with GitHub Actions (simple version)

```
git push  ─►  test: does the app start and answer?  ─►  deploy: GitHub logs in to EC2 and updates the app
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

Every push to `main` now tests and deploys.

## New server?

Repeat Step 1 and update both secrets.

## Interview questions

| Question | Answer | Logic |
|---|---|---|
| What is CI? | Every push is built and tested automatically. | Catch bugs before users do. |
| What is CD? | Code that passes is released automatically. | No manual, error-prone deploys. |
| What happens if the test fails? | `needs: test` stops the deploy; the live site keeps running. | Broken code never reaches users. |
| Why use GitHub Secrets? | They are encrypted and hidden in logs. | Keys must never be in the code. |
| How do you roll back here? | `git revert <commit>` and push. | The pipeline deploys the old code again. |
| What would a bigger company improve? | Store built images in a registry, avoid open SSH, deploy with no downtime. | This version builds on the server and has a few seconds of downtime. |
