---
summary: "Deploy OpenClaw Gateway to a Kubernetes cluster with Kustomize"
read_when:
  - You want to run OpenClaw on a Kubernetes cluster
  - You need a persistent, always-on Gateway in Kubernetes
title: "Kubernetes"
---

# OpenClaw on Kubernetes

Deploy an OpenClaw Gateway to any Kubernetes cluster using Kustomize.

## What you need

- A running Kubernetes cluster (EKS, GKE, AKS, kind, k3s, OpenShift, etc.)
- `kubectl` connected to your cluster
- `openssl` (for generating a gateway token)
- An API key for at least one model provider

## Quick start

```bash
# First run: creates secrets.yaml, populates API keys from env if set
export ANTHROPIC_API_KEY="sk-..."
./k8s/setup.sh

# Access the gateway
kubectl port-forward svc/openclaw 18789:18789 -n openclaw
open http://localhost:18789
```

Paste the gateway token (printed at the end of setup) into the Control UI.

## Step by step

### 1) Create secrets

```bash
./k8s/setup.sh
```

On first run, the script:
- Copies `secrets.yaml.example` to `secrets.yaml`
- Generates a random gateway token
- Populates API keys from environment variables (`ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, `GEMINI_API_KEY`, `OPENROUTER_API_KEY`) if set
- If all keys are populated, deploys immediately
- If keys are missing, exits so you can edit `k8s/manifests/secrets.yaml`

### 2) Add API keys (if not set via env)

Edit `k8s/manifests/secrets.yaml` and add at least one provider key:

```yaml
stringData:
  OPENCLAW_GATEWAY_TOKEN: "auto-generated"
  ANTHROPIC_API_KEY: "sk-ant-..."
```

Then re-run:

```bash
./k8s/setup.sh
```

### 3) Access the gateway

```bash
kubectl port-forward svc/openclaw 18789:18789 -n openclaw
open http://localhost:18789
```

## What gets deployed

```
Namespace: openclaw
├── Deployment/openclaw        # Single pod, init container + gateway
├── Service/openclaw           # ClusterIP on port 18789
├── PersistentVolumeClaim      # 10Gi for agent state and config
├── ConfigMap/openclaw-config  # openclaw.json + AGENTS.md
└── Secret/openclaw-secrets    # Gateway token + API keys
```

## Customization

### Agent instructions

Edit the `AGENTS.md` in `k8s/manifests/configmap.yaml` and redeploy:

```bash
./k8s/setup.sh
```

### Gateway config

Edit `openclaw.json` in `k8s/manifests/configmap.yaml`. See [Gateway configuration](/gateway/configuration) for the full reference.

### Add providers

Add keys to `k8s/manifests/secrets.yaml` and add matching `env` entries in `k8s/manifests/deployment.yaml`:

```yaml
- name: OPENAI_API_KEY
  valueFrom:
    secretKeyRef:
      name: openclaw-secrets
      key: OPENAI_API_KEY
      optional: true
```

### Custom namespace

The default namespace is `openclaw`. To use a different one, edit `k8s/manifests/kustomization.yaml`:

```yaml
namespace: my-namespace
```

And update `k8s/manifests/namespace.yaml` to match.

### Custom image

Edit the `image` field in `k8s/manifests/deployment.yaml`:

```yaml
image: ghcr.io/openclaw/openclaw:2026.3.1
```

## Re-deploy

```bash
./k8s/setup.sh
```

This applies all manifests and restarts the pod to pick up any config or secret changes.

## Teardown

```bash
./k8s/setup.sh --delete
```

This deletes the `openclaw` namespace and all resources in it, including the PVC.

## Architecture notes

- The gateway binds to loopback inside the pod — access it via `kubectl port-forward`
- No cluster-scoped resources — everything lives in a single namespace
- Security: `readOnlyRootFilesystem`, `drop: ALL` capabilities, non-root user (UID 1000)
- `dangerouslyDisableDeviceAuth` is enabled because the Control UI is accessed via HTTP through port-forward. Device auth requires HTTPS (SubtleCrypto). If you expose the gateway via Ingress with TLS, remove this flag
- `secrets.yaml` is gitignored — do not commit it

## File structure

```
k8s/
├── setup.sh                    # Setup and deploy script
└── manifests/
    ├── kustomization.yaml      # Kustomize base (namespace: openclaw)
    ├── namespace.yaml
    ├── configmap.yaml          # openclaw.json + AGENTS.md
    ├── deployment.yaml         # Pod spec with security hardening
    ├── pvc.yaml                # 10Gi persistent storage
    ├── service.yaml            # ClusterIP on 18789
    └── secrets.yaml.example    # Template — copy to secrets.yaml
```
