#!/bin/bash

set -e

CLUSTER_NAME="inception-of-things"
NAMESPACE="argocd"

echo "=================================="
echo " Creating K3d cluster"
echo "=================================="

if ! k3d cluster list | grep -q "$CLUSTER_NAME"; then
    k3d cluster create "$CLUSTER_NAME" \
        --servers 1 \
        --agents 0 \
        -p "8888:80@loadbalancer"
else
    echo "Cluster already exists"
fi

echo "=================================="
echo " Checking Kubernetes connection"
echo "=================================="

kubectl config use-context "k3d-$CLUSTER_NAME"
kubectl cluster-info
kubectl get nodes

echo "=================================="
echo " Creating Argo CD namespace"
echo "=================================="

kubectl create namespace "$NAMESPACE" \
    --dry-run=client -o yaml | kubectl apply -f -

echo "=================================="
echo " Installing Argo CD"
echo "=================================="

kubectl apply -n "$NAMESPACE" \
    --server-side --force-conflicts \
    -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

echo "=================================="
echo " Waiting for Argo CD"
echo "=================================="

kubectl wait \
    --for=condition=Ready pods \
    --all \
    -n "$NAMESPACE" \
    --timeout=300s

echo "=================================="
echo " Argo CD installation completed"
echo "=================================="

kubectl get pods -n "$NAMESPACE"
kubectl get services -n "$NAMESPACE"

echo ""
echo "To access Argo CD, run:"
echo "kubectl port-forward svc/argocd-server -n argocd 8080:443"
echo ""
echo "Then open https://localhost:8080"
