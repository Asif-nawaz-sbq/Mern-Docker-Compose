# Session 1: Run the MERN app on one EC2 server

**Goal:** open `http://<server-ip>` in a browser and see the app running on AWS.

```
Internet ──► Security Group (80 open, 22 only from my IP) ──► EC2 (Ubuntu + Docker)
                                                              ├─ frontend (nginx :80)
                                                              ├─ backend  (node :5050)
                                                              └─ mongodb  (:27017, data on EBS)
```

Run every command from the repo folder: `cd ~/MERN-docker-compose`

---

## Step 1: Log in with the playground keys (separate profile)

```bash
aws configure --profile kk        # paste the playground Access Key, Secret Key, region (e.g. us-east-1), output: json
export AWS_PROFILE=kk             # every aws command in this terminal now uses the playground
aws sts get-caller-identity       # shows the playground account: proves you're logged in to the right place
```

**Why:** a `default` profile already exists on this machine. Using `--profile kk` means the playground keys never overwrite it.
Run `export AWS_PROFILE=kk` again in every new terminal.

## Step 2: Create an SSH key pair

```bash
aws ec2 create-key-pair --key-name mern-key \
  --query KeyMaterial --output text > ~/.ssh/mern-key.pem
chmod 400 ~/.ssh/mern-key.pem
```

**Why:** AWS keeps the public key and you keep the private key. SSH refuses a private key that other users can read, which is why `chmod 400` is needed.

## Step 3: Create a Security Group (the firewall)

```bash
VPC_ID=$(aws ec2 describe-vpcs --filters Name=isDefault,Values=true \
  --query 'Vpcs[0].VpcId' --output text)

SG_ID=$(aws ec2 create-security-group --group-name mern-sg \
  --description "MERN app" --vpc-id $VPC_ID --query GroupId --output text)

MYIP=$(curl -s https://checkip.amazonaws.com)

aws ec2 authorize-security-group-ingress --group-id $SG_ID --protocol tcp --port 22 --cidr $MYIP/32
aws ec2 authorize-security-group-ingress --group-id $SG_ID --protocol tcp --port 80 --cidr 0.0.0.0/0
```

**Why:** port 80 is open to everyone because it's the website. Port 22 (SSH) is open only to your IP (`/32` means exactly one address).
MongoDB (27017) and the backend (5050) are **not** opened: they talk to each other inside Docker's network only.

## Step 4: Launch the server with the setup script

```bash
AMI_ID=$(aws ssm get-parameter \
  --name /aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id \
  --query Parameter.Value --output text)

INSTANCE_ID=$(aws ec2 run-instances \
  --image-id $AMI_ID \
  --instance-type t3.small \
  --key-name mern-key \
  --security-group-ids $SG_ID \
  --user-data file://scripts/ec2-userdata.sh \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=mern-server}]' \
  --query 'Instances[0].InstanceId' --output text)

aws ec2 wait instance-running --instance-ids $INSTANCE_ID

PUBLIC_IP=$(aws ec2 describe-instances --instance-ids $INSTANCE_ID \
  --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
echo "http://$PUBLIC_IP"
```

- The AMI ID is looked up from AWS's public parameter, so it's always the latest Ubuntu 24.04 for your region.
- If the playground blocks `t3.small`, use `t2.micro`. The script adds swap so the build still fits in 1 GB of RAM.
- `scripts/ec2-userdata.sh` installs Docker, clones this repo and runs `docker compose up -d --build`, all automatically.

## Step 5: Check that it works

Wait 3–5 minutes for the setup script to finish, then open `http://$PUBLIC_IP` and add a record.

To see what's happening on the server:

```bash
ssh -i ~/.ssh/mern-key.pem ubuntu@$PUBLIC_IP
sudo tail -f /var/log/cloud-init-output.log   # setup script progress (Ctrl+C to stop)
docker ps                                     # should list 3 containers
docker compose -f /opt/mern/docker-compose.yaml logs backend
```

## Step 6: Look at it in the AWS Console

Open the playground's console and find what you made: **EC2 → Instances** (mern-server), **Security Groups** (mern-sg), **Key Pairs** (mern-key), **Volumes** (the EBS disk).
Clicking through what you built with the CLI is how you connect the two.

## Step 7: Break it and fix it (best learning)

1. Remove the port 80 rule, then reload the site. It times out. Add the rule back.
2. SSH in, `cd /opt/mern` and run `docker compose stop backend`. The page loads, but the records don't. Run `docker compose start backend`.
3. Run `sudo reboot`, wait, and reload. The app comes back because of `restart: unless-stopped`.

## Step 8: Save your work

```bash
git add scripts docs
git commit -m "Session 1: EC2 setup script and notes"
git push
```

---

## Interview questions: Session 1

**1. What's the difference between an IAM user and an IAM role?**
A user has permanent credentials (password or access keys) for a person or app. A role has no keys of its own: something *assumes* it and gets temporary credentials.
*Logic:* permanent keys can leak, but temporary ones expire. That's why servers and CI use roles, not stored keys.

**2. Why not use the root account day to day?**
Root can do everything, including closing the account, and its permissions can't be limited. Lock it with MFA and use IAM users or roles instead.
*Logic:* least privilege. If root's credentials leak, it's game over.

**3. How does SSH key-pair login work?**
The server holds the public key and you hold the private key. The server sends a challenge that only the private key can sign. The private key never leaves your machine.
*Logic:* that's why losing the `.pem` locks you out, and why `chmod 400` is required.

**4. Security Group vs Network ACL?**
A Security Group is attached to an instance or network interface. It's **stateful** (reply traffic is allowed automatically) and has allow rules only.
A NACL is attached to a subnet. It's **stateless** (you must allow both directions), has allow *and* deny rules, and its rules are evaluated in number order.
*Logic:* Security Groups are the everyday firewall. NACLs are an extra subnet-wide layer, for example to block one bad IP range.

**5. Why open port 22 only to your IP, and not 0.0.0.0/0?**
Bots scan the whole internet for open SSH within minutes. Narrowing the source cuts the attack surface to near zero.
*Logic:* better still is no port 22 at all, using **SSM Session Manager** (covered in a later session).

**6. What is user-data? When does it run?**
It's a script passed at launch that cloud-init runs **once, as root, on first boot**. Its log is in `/var/log/cloud-init-output.log`.
*Logic:* it makes servers reproducible. You get the same setup every time with no manual SSH steps (the "cattle, not pets" idea).

**7. What is an AMI?**
An Amazon Machine Image is a template containing the OS disk snapshot plus launch settings. AMI IDs are **different in every region**.
*Logic:* that's why we look up the ID through the SSM parameter instead of hard-coding it.

**8. What does "t3.small" mean? What are burstable instances?**
`t` = burstable family, `3` = generation, `small` = size (2 vCPU, 2 GB RAM). T instances earn CPU credits while idle and spend them in bursts.
*Logic:* they're cheap for spiky workloads like web apps, but slow down when out of credits under steady heavy load. In that case use `m`/`c` families.

**9. Your instance's public IP changed after stop/start. Why, and how do you fix it?**
Auto-assigned public IPs are released on stop. Use an **Elastic IP**, or better, put a load balancer or DNS name in front.
*Logic:* never let users depend on a server's IP. Servers should be replaceable.

**10. Where does MongoDB's data live here, and what happens on terminate?**
It's in a Docker volume on the instance's root **EBS** disk. The disk survives stop/start but is **deleted on terminate** by default.
*Logic:* the server is disposable, but the data isn't. Production keeps data off the server (managed DB, separate EBS with snapshots).

**11. Is one EC2 with docker-compose production-ready? What's wrong with it?**
No:
- It's a single point of failure (one server, one AZ).
- It can't scale.
- The DB runs in a container with no backups.
- Deploys are manual, and you SSH in to see logs.

*Logic:* each of these is fixed in a later session: VPC, managed DB, ALB, ECS, CI/CD, CloudWatch.
