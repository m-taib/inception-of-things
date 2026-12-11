#!/bin/bash

set -e

CLUSTER_NAME="inception-of-things"
NAMESPACE="argocd"

echo "=================================="
echo " Checking dependencies"
echo "=================================="

# Install k3d if missing
if ! command -v k3d &> /dev/null; then
    echo "Installing k3d..."
    curl -s https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | bash
else
    echo "k3d already installed"
fi

# Install kubectl if missing
if ! command -v kubectl &> /dev/null; then
    echo "Installing kubectl..."

    sudo apt-get update
    sudo apt-get install -y ca-certificates curl

    sudo install -m 0755 -d /etc/apt/keyrings

    curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.35/deb/Release.key \
        | sudo gpg --dearmor --yes -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg

    sudo chmod 644 /etc/apt/keyrings/kubernetes-apt-keyring.gpg

    echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.35/deb/ /' \
        | sudo tee /etc/apt/sources.list.d/kubernetes.list

    sudo apt-get update
    sudo apt-get install -y kubectl
else
    echo "kubectl already installed"
fi

echo "=================================="
echo " Creating k3d cluster"
echo "=================================="

# Create cluster only if it doesn't exist
if ! k3d cluster list | grep -q "$CLUSTER_NAME"; then
    k3d cluster create "$CLUSTER_NAME" -p "8888:80@loadbalancer"
else
    echo "Cluster already exists"
fi

echo "=================================="
echo " Checking Kubernetes connection"
echo "=================================="

kubectl cluster-info

echo "=================================="
echo " Installing Argo CD"
echo "=================================="

# Create namespace if it doesn't exist
kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -

# Install Argo CD
kubectl apply -n "$NAMESPACE" --server-side --force-conflicts \
    -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

echo "=================================="
echo " Waiting for Argo CD"
echo "=================================="

kubectl wait --for=condition=ready pods \
    --all \
    -n "$NAMESPACE" \
    --timeout=60s

echo "=================================="
echo " Applying application.yaml"
echo "=================================="

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

kubectl apply -f "$SCRIPT_DIR/../confs/application.yaml"

echo "=================================="
echo " Argo CD credentials"
echo "=================================="

PASSWORD=$(kubectl get secret argocd-initial-admin-secret \
    -n "$NAMESPACE" \
    -o jsonpath="{.data.password}" | base64 --decode)

echo "Username: admin"
echo "Password: $PASSWORD"

echo "=================================="
echo " Installation completed!"
echo "=================================="

echo "Argo CD URL: http://localhost:8888"
echo "kubectl port-forward svc/argocd-server -n argocd 8080:443"
