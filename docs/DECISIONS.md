# Design decisions

Short records of the choices that shape Antara, what we gave up, and when we would choose differently.

## 1. Temporal for messaging, not Kafka or RabbitMQ

**Decision.** Services talk through Temporal task queues and durable workflows.

**Why.** Antara's hard problems are long-running, stateful steps: wait up to 24 hours for a manager's approval, escalate after 2 minutes, revoke access when a lease ends, retry embedding for 30 minutes, resume a half-finished question on another pod. With Kafka or RabbitMQ we would still need to build durable timers, workflow state, retries with backoff, deduplication and a store for in-progress work. Temporal gives these as one tested mechanism, and its task queues still give us the messaging properties from module 5: asynchronous hand-off, competing consumers (pull-based load balancing), at-least-once delivery and a visible backlog that KEDA scales on.

**Trade-off.** Temporal is not an event log: there is no replay of a topic for new consumers, and throughput is lower than Kafka's. Antara has no high-volume event stream, so we do not need either.

**We would add Kafka** if many independent consumers needed the same event stream (for example analytics on every question), alongside Temporal rather than instead of it.

## 2. One Postgres with pgvector, not a separate vector database

**Decision.** Documents, permissions, chunks, vectors, approvals and audit live in one Postgres with pgvector.

**Why.** The permission filter and the vector search run in **one SQL query**, so a restricted chunk can never be a candidate (OWASP LLM08). Deleting a document hides it, removes its chunks and drops every cached answer that cited it in one transaction. One database to back up and operate.

**Trade-off.** A dedicated vector database scales further and offers approximate-search tuning. At thousands of chunks, Postgres is fast enough.

## 3. Small local models (Ollama, `qwen2.5:1.5b`), no fine-tuning

**Decision.** Chat and embeddings run inside the cluster; answers come only from retrieved documents (RAG).

**Why.** "Nothing leaves the network" rules out hosted models. A 1.5B model runs on a laptop CPU. Because it hallucinates more, the safety comes from the harness in code: permission-filtered retrieval, a relevance cutoff, injection stripping, secret redaction and approval-gated tools. Fine-tuning would bake documents into weights we cannot permission-filter or delete.

**Trade-off.** Answers take 6–13 s on CPU and are short. A larger model on a GPU node (the AWS path, vLLM) is a configuration change, not a code change: the model sits behind the gateway port.

## 4. Durable workflows instead of two-phase commit

**Decision.** Multi-step actions are sagas: each step commits locally, with idempotency keys and compensating actions (for example the lease's revoke), not distributed transactions.

**Why.** Two-phase commit across Postgres, the object store and Temporal would block on the slowest participant and needs a coordinator that can fail mid-protocol. Idempotency keys make retries safe (effectively-once), and the reconciler repairs anything left half-done.

## 5. Two nodes, two copies of every service

**Decision.** The local cluster runs two k3s nodes and every one of the 17 services runs exactly one copy on each node (34 pods). How the second copy works depends on whether the service keeps state:

| Kind | Services | Second copy |
| --- | --- | --- |
| Stateless | api, agent, tools, ingest, reconciler, gateway, collectors, monitoring, Temporal UI | Active/active: both serve; a topology spread rule keeps one per node |
| Workflow engine | temporal | Two servers form one cluster; history shards move to the survivor |
| Databases | app-db, temporal-db | Primary on node 1 streams WAL to a hot standby on node 2 through a replication slot |
| Object store | object-store | Primary on node 1; a replica on node 2 follows it with `filer.sync` |
| Model server | ollama | Active/standby: the gateway sends every call to the primary and fails over to the standby after a 2 s connect timeout |
| Observability | otel-collector, signoz | Two collectors (one per node) forward every span to SigNoz, which also scrapes pod metrics; SigNoz itself is a single instance (ClickHouse on node 1) |

**Why not active/active for everything.** A second database pod without replication is a second, different database, so state is replicated by protocol. The model server is active/standby because both nodes share the laptop's 8 CPUs: with both copies serving, four concurrent questions took 265 to 311 s and one failed; with one active copy they took 20 to 40 s.

**What fails.** Losing node 2 costs nothing visible: measured, 91 of 91 page requests succeeded during a cold crash, and questions kept being answered. Losing node 1 is still an outage: it holds the Kubernetes control plane and the database primaries, and promoting a standby is a manual step (`pg_ctl promote`), not an automatic failover.

**Production path.** Managed Postgres with a synchronous standby and automatic failover, a Temporal cluster across zones, model servers on separate GPU nodes so both copies can serve, and nodes across availability zones. Synchronous replication costs a round trip on every write, which is the latency-for-availability trade that CAP and PACELC describe.

## 6. Pull-based workers and per-queue scaling

**Decision.** Workers pull from their own queue and KEDA scales each worker type on its own backlog.

**Why.** A busy pod simply does not pull, so load spreads without a balancer, and one slow lane (embeddings) cannot starve another (questions). The GPU lane is a separate queue, so capability-aware scheduling is just which queue a task goes to, with a 20-second fallback to CPU.

## 7. Three sign-in modes: headers on the laptop, passwords on the public link, OIDC for real use

**Decision.** `AUTH_MODE` picks how the API learns who is asking. `headers` (local) trusts `X-User-Id` and `X-User-Groups`. `password` (the AWS deployment) checks a PBKDF2-hashed password, takes the user's groups from the server, and keeps the user in an HS256-signed, HTTP-only cookie; scripts and the in-cluster flood present a service token instead. `oidc` verifies tokens from an identity provider.

**Why.** Header mode lets one laptop switch between five people in one click, but **it is not authentication**: anyone who reaches the app can claim any identity, so it must never face the internet. Password mode is the smallest real login that a public demo link needs, with no extra service to run. Production uses `oidc` with the company's identity provider. In password mode Traefik also asks the API before serving SigNoz and the Temporal UI, which have no login of their own, so only operators reach them.

## 8. GPU lane simulated on CPU

Neither the laptop nor the AWS deployment has an NVIDIA GPU, so the `ingest-gpu` workers run on CPU. The scheduling mechanism (separate queue, pickup timeout, fallback) is real; the hardware speed-up is not. A GPU node running vLLM behind the same gateway port is the production upgrade.

## 9. SigNoz inside the cluster for monitoring

**Decision.** Traces, metrics and logs go from an OpenTelemetry collector on each node to SigNoz, which runs inside the cluster. No hosted monitoring service (CloudWatch, Datadog, Grafana Cloud) is used, even on AWS.

**Why.** Telemetry is data too. Traces and logs carry user IDs, workflow IDs, document names and error details, so shipping them to a hosted service would break the guarantee that nothing leaves the network, and with egress locked it would not work at all. SigNoz is open source and keeps all three signals in one place, which replaced Jaeger, Prometheus and Grafana and saved memory on a small cluster.

**Trade-off.** SigNoz is a single instance (ClickHouse on node 1, about 4 GB of memory), so monitoring is down while node 1 is. EC2's own per-node CPU and network graphs remain available in the AWS console without sending anything from the cluster.

## 10. Two ARM nodes on AWS for the public demo

**Decision.** The public deployment runs the local manifests unchanged on two `m7g.xlarge` nodes (4 vCPUs, 16 GB, ARM) in us-east-2, on the team's AWS credits. Traefik serves HTTPS with a Let's Encrypt certificate for an `sslip.io` name on an Elastic IP.

**Why.** The rubric asks for a cloud link that works flawlessly, so the cloud runs exactly what was tested: the same model, overlay and node layout. ARM nodes run the images built on Apple Silicon without cross-compiling, and unlike burstable `t3` nodes they do not slow down when Ollama keeps the CPU busy. They cost $0.33 an hour for both, and stop between rehearsals.
