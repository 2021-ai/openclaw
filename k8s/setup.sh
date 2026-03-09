#!/usr/bin/env bash
# Quick setup for OpenClaw on Kubernetes.
# Creates secrets.yaml from the example and deploys via kustomize.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MANIFESTS="$SCRIPT_DIR/manifests"
SECRETS_FILE="$MANIFESTS/secrets.yaml"
SECRETS_EXAMPLE="$MANIFESTS/secrets.yaml.example"

# Check prerequisites
for cmd in kubectl openssl; do
  command -v "$cmd" &>/dev/null || { echo "Missing: $cmd" >&2; exit 1; }
done

kubectl cluster-info &>/dev/null || { echo "Cannot connect to cluster. Check kubeconfig." >&2; exit 1; }

# Delete mode
if [[ "${1:-}" == "--delete" ]]; then
  echo "Deleting openclaw namespace and all resources..."
  kubectl delete namespace openclaw --ignore-not-found
  echo "Done."
  exit 0
fi

# Create secrets.yaml if it doesn't exist
if [[ ! -f "$SECRETS_FILE" ]]; then
  echo "Creating secrets.yaml from example..."
  cp "$SECRETS_EXAMPLE" "$SECRETS_FILE"

  # Generate a random gateway token (hex to avoid sed metacharacters)
  TOKEN=$(openssl rand -hex 32)
  if [[ "$(uname)" == "Darwin" ]]; then
    sed -i '' "s/CHANGE_ME/$TOKEN/" "$SECRETS_FILE"
  else
    sed -i "s/CHANGE_ME/$TOKEN/" "$SECRETS_FILE"
  fi

  # Populate API keys from environment if set
  for key in ANTHROPIC_API_KEY OPENAI_API_KEY GEMINI_API_KEY OPENROUTER_API_KEY; do
    val="${!key:-}"
    if [[ -n "$val" ]]; then
      if [[ "$(uname)" == "Darwin" ]]; then
        sed -i '' "s|$key: \"\".*|$key: \"$val\"|" "$SECRETS_FILE"
      else
        sed -i "s|$key: \"\".*|$key: \"$val\"|" "$SECRETS_FILE"
      fi
      echo "  Found $key in environment"
    fi
  done

  echo ""
  echo "Gateway token: $TOKEN"
  if grep -q 'API_KEY: ""' "$SECRETS_FILE"; then
    echo ""
    echo "Edit k8s/manifests/secrets.yaml to add your API key(s), then re-run this script."
    exit 0
  fi
  echo ""
fi

# Deploy
echo "Deploying to Kubernetes..."
kubectl apply -k "$MANIFESTS"
kubectl rollout restart deployment/openclaw -n openclaw 2>/dev/null || true
echo ""
echo "Waiting for rollout..."
kubectl rollout status deployment/openclaw -n openclaw --timeout=300s || true
echo ""
echo "Done. Access the gateway:"
echo "  kubectl port-forward svc/openclaw 18789:18789 -n openclaw"
echo "  open http://localhost:18789"
echo ""
echo "Gateway token (paste into Control UI):"
grep OPENCLAW_GATEWAY_TOKEN "$SECRETS_FILE" | head -1 | sed 's/.*: *"\(.*\)"/  \1/'
