# Deploying Antara on AWS

Two `m7g.xlarge` nodes (ARM, 4 vCPUs and 16 GB each) in one VPC run k3s with the same manifests, models and node layout as the local cluster: `antara-server` holds the control plane and the database primaries, `antara-worker` is tainted `antara.dev/workers-only`. The app is public at `https://<elastic-ip>.sslip.io` behind a password login; Let's Encrypt issues the certificate. Telemetry stays in the cluster in SigNoz.

ARM nodes run the same images that are built and tested on Apple Silicon, so nothing is cross-compiled.

## Cost

About $0.33 an hour for both nodes while running, plus about $13 a month for the disks and the Elastic IP even while stopped. Stop the nodes between rehearsals.

## Before you start

1. `aws login --region us-east-2` (the team project lives in us-east-2).
2. Docker running locally (Colima), plus `kubectl`.

## 1. Create the network and nodes

```bash
deploy/aws/create-infra.sh
```

It creates the VPC, a security group (SSH and the Kubernetes API from your IP only; 80 and 443 from anywhere), two nodes and an Elastic IP, and writes everything to `deploy/aws/.state`. The SSH key goes to `deploy/aws/antara-key.pem` (git-ignored).

## 2. Install k3s and KEDA

```bash
deploy/aws/bootstrap.sh
```

Writes `deploy/aws/.kubeconfig`, so `kubectl` on your laptop talks to the AWS cluster:

```bash
export KUBECONFIG=~/273-Antara/deploy/aws/.kubeconfig
kubectl get nodes
```

## 3. Deploy

```bash
deploy/aws/deploy.sh
```

On the first run it makes the demo logins (`deploy/aws/secrets.sh`) and prints the shared password for alice, bob, carol, dave and erin. It builds the images, loads them on both nodes, applies `deploy/aws/overlay`, downloads the models into both Ollama copies, waits for HTTPS and loads the demo documents. Run it again after every code change.

| Page | Who |
| --- | --- |
| `https://<host>/` | Everyone |
| `https://<host>/ops` | erin (operators) |
| `https://<host>/signoz`, `https://<host>/temporal` | erin; everyone else is sent to sign in |

Scripts sign in with the service token: `export ANTARA_SERVICE_TOKEN=$(grep ^SERVICE_TOKEN= deploy/aws/overlay/login.env | cut -d= -f2-)`, then for example `python3 scripts/smoke.py --api https://<host>`.

## 4. Lock egress (optional)

```bash
deploy/aws/egress.sh lock
```

From here the nodes can only reach addresses inside the VPC. Unlock before redeploying or downloading models; the certificate renews only while egress is open (it is valid for 90 days).

## Save credits

```bash
deploy/aws/power.sh stop
deploy/aws/power.sh start
deploy/aws/power.sh status
```

The Elastic IP keeps the link the same across stops.

## Tear down

```bash
deploy/aws/destroy.sh
```

Deletes the nodes, disks, Elastic IP and network. It asks you to type `delete` first.

## GPU

A GPU node is the production upgrade (vLLM behind the same gateway port). It is not part of this deployment: the GPU lane runs on CPU here, exactly as on the laptop, and the GPU-to-CPU fallback is the mechanism being shown.
