#!/usr/bin/env bash
set -euo pipefail

ENV_ID="${1:-pr-142}"
NS="ephemeral-${ENV_ID}"

echo "1. Listing ephemeral namespaces..."
kubectl get ns -l env-type=ephemeral || true

echo "2. Checking ingress in ${NS}..."
kubectl get ingress -n "${NS}" || true

echo "3. Simulating TTL expiry on ${NS}..."
kubectl annotate ns "${NS}" expires-at="2025-01-01T00:00:00Z" --overwrite || true

echo "4. Running TTL reaper check..."
NOW_EPOCH=$(date -u +%s)
for ns in $(kubectl get ns -l env-type=ephemeral -o jsonpath='{.items[*].metadata.name}' 2>/dev/null || true); do
  EXP=$(kubectl get ns "$ns" -o jsonpath='{.metadata.annotations.expires-at}')
  [ -z "$EXP" ] && continue
  EXP_EPOCH=$(date -u -d "$EXP" +%s 2>/dev/null || echo 0)
  if [ "$NOW_EPOCH" -ge "$EXP_EPOCH" ]; then
    echo "Expired: $ns (expires-at=$EXP)"
  fi
done
