#!/bin/bash

set -euo pipefail

CLUSTER_NAME="inception-of-things"
NAMESPACE="argocd"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=================================="
echo " Inception of Things - Cleanup"
echo "=================================="

# Check k3d
if ! command -v k3d &>/dev/null; then
    echo "Error: k3d is not installed."
    exit 1
fi

# Check whether the cluster exists
if ! k3d cluster list | awk 'NR > 1 {print $1}' | grep -qx "$CLUSTER_NAME"; then
    echo "Cluster '$CLUSTER_NAME' does not exist."
    echo "Nothing to clean."
    exit 0
fi

echo ""
echo "WARNING: This will delete:"
echo "- Argo CD application"
echo "- Argo CD namespace"
echo "- K3d cluster: $CLUSTER_NAME"
echo "- All Kubernetes resources inside this cluster"
echo ""

read -r -p "Are you sure? (y/N): " CONFIRM

if [[ "$CONFIRM" != "y" && "$CONFIRM" != "Y" ]]; then
    echo "Cleanup cancelled."
    exit 0
fi

echo ""
echo "=================================="
echo " Checking Kubernetes connection"
echo "=================================="

if command -v kubectl &>/dev/null; then

    # Check whether the current context belongs to this cluster
    CURRENT_CONTEXT=$(kubectl config current-context 2>/dev/null || true)

    if [[ "$CURRENT_CONTEXT" == "k3d-$CLUSTER_NAME" ]]; then

        echo "Connected to $CLUSTER_NAME."

        echo "=================================="
        echo " Deleting Argo CD application"
        echo "=================================="

        kubectl delete -f "$SCRIPT_DIR/../confs/application.yaml" \
            --ignore-not-found=true \
            --wait=true || true

        echo "=================================="
        echo " Deleting Argo CD namespace"
        echo "=================================="

        kubectl delete namespace "$NAMESPACE" \
            --ignore-not-found=true \
            --wait=true \
            --timeout=120s || true

    else
        echo "Current Kubernetes context is not $CLUSTER_NAME."
        echo "Skipping Kubernetes resource deletion."
    fi

else
    echo "kubectl not found. Skipping Kubernetes cleanup."
fi

echo "=================================="
echo " Deleting K3d cluster"
echo "=================================="

k3d cluster delete "$CLUSTER_NAME"

echo ""
echo "=================================="
echo " Cleanup completed!"
echo "=================================="

echo "The following dependencies were preserved:"
echo "- Docker"
echo "- k3d"
echo "- kubectl"

echo ""
echo "Remaining K3d clusters:"
k3d cluster list
