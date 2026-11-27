# Deploying Antara on Google Cloud

The same two-node layout as [deploy/aws](../aws/README.md), on two `t2a-standard-4` ARM VMs (4 vCPUs, 16 GB each) in `us-central1-a`. `antara-server` holds the control plane and the database primaries; `antara-worker` is tainted `antara.dev/workers-only`. The app is public at `https://<static-ip>.sslip.io` with a Let's Encrypt certificate and no login: as on the laptop, the role picker chooses who you are, so anyone with the link can use the ops console, SigNoz and the Temporal UI. The images built on Apple Silicon run as they are.

## Cost

About $0.31 an hour for both nodes while running, plus about $12 a month for the disks and the static IP while stopped. Two 4-vCPU nodes are exactly the 8-vCPU limit of the free trial.

## Before you start

```bash
brew install --cask google-cloud-sdk
gcloud auth login
gcloud config set project <project-id>
```

The project needs billing (or the free trial) linked, and a **T2A CPUs** quota of at least 8 in `us-central1` (IAM & Admin → Quotas).

## Run it

```bash
deploy/gcp/create-infra.sh
deploy/gcp/bootstrap.sh
deploy/gcp/deploy.sh
export KUBECONFIG=~/273-Antara/deploy/gcp/.kubeconfig
```

`create-infra.sh` makes the network `antara` (10.20.0.0/24, clear of the k3s pod and service ranges), firewall rules (SSH and the Kubernetes API from your IP only, 80 and 443 from anywhere), an SSH key in `deploy/gcp/antara-gcp.pem`, a static IP and the two VMs. Run `deploy.sh` again after every code change.

## Lock egress, save credits, tear down

```bash
deploy/gcp/egress.sh lock      # nodes reach only 10.20.0.0/24; unlock before redeploying
deploy/gcp/power.sh stop       # start | stop | status
deploy/gcp/destroy.sh          # asks you to type 'delete'
```
