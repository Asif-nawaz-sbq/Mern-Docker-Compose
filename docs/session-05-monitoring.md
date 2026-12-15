# Session 5: Monitoring with CloudWatch

**Goal:** get an email when the server is under heavy load.

```
EC2 ──CPU %──► CloudWatch ──above 60%──► Alarm ──► SNS ──► your email
```

## Part A: Email alert for high CPU

1. **SNS → Topics → Create topic**: type **Standard**, name `mern-alerts`.
2. In the topic, **Create subscription**: protocol **Email**, your address. Click the confirmation link in the email.
3. **EC2 → your server → Monitoring tab → Manage detailed monitoring → Enable** (a reading every minute instead of every 5).
4. **CloudWatch → Alarms → Create alarm → Select metric → EC2 → Per-Instance Metrics → CPUUtilization** for your server.
   - Statistic **Average**, period **1 minute**, **Greater than 60**
   - In alarm: send to `mern-alerts`. Add a second notification for **OK**.
   - Name: `mern-high-cpu`
5. Test it on the server. This keeps every CPU core busy for 5 minutes, then stops by itself:
   ```bash
   for i in $(seq $(nproc)); do timeout 300 yes > /dev/null & done
   ```

Use the same region as the server for everything.

## Part B: Memory and disk (CloudWatch agent)

1. Attach an EC2 role with the policy `CloudWatchAgentServerPolicy` to the server.
2. On the server:
   ```bash
   cd /tmp
   curl -fLO https://amazoncloudwatch-agent.s3.amazonaws.com/ubuntu/amd64/latest/amazon-cloudwatch-agent.deb
   sudo dpkg -i amazon-cloudwatch-agent.deb
   cd /opt/mern
   sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl -a fetch-config -m ec2 -s -c file:monitoring/cloudwatch-agent.json
   ```
3. **CloudWatch → Metrics → All metrics → MERN → InstanceId**: `mem_used_percent` and `disk_used_percent`.
4. Create an alarm on `disk_used_percent` greater than 80.

**Lesson learned:** the first alarm email never came because the SNS subscription was still "Pending confirmation".

## Interview questions

| Question | Answer | Logic |
|---|---|---|
| What is CloudWatch? | AWS's monitoring service: metrics, logs, alarms, dashboards. | You can't fix what you can't see. |
| Metric vs log? | A metric is a number over time (CPU 80%). A log is a text record of an event. | Metrics show that something is wrong; logs show why. |
| What is SNS? | A service that sends one message to many subscribers (email, SMS, Lambda). | The alarm doesn't need to know who is listening. |
| Which EC2 metrics are missing by default? | **Memory and disk space.** They need the CloudWatch agent. | AWS sees the machine from outside, not inside the operating system. |
| What are the alarm states? | OK, ALARM, INSUFFICIENT_DATA. | The last one means not enough readings yet. |
| How do you avoid false alarms? | Require several readings in a row above the limit. | Short spikes are normal; too many alerts get ignored. |
| CPU is at 100%. What do you do? | Run `top` and `docker stats`, check logs and recent deploys, then fix, roll back or scale. | Find the cause before adding servers. |
