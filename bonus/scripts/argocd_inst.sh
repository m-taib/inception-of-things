#!/bin/bash

set -e

NAMESPACE="argocd"

echo "=================================="
echo " Checking Kubernetes connection"
echo "=================================="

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

echo "Pods:"
kubectl get pods -n "$NAMESPACE"

echo "=================================="
echo " Initial admin password"
echo "=================================="

kubectl get secret argocd-initial-admin-secret \
    -n "$NAMESPACE" \
    -o jsonpath="{.data.password}" | base64 --decode

echo
echo "=================================="
echo " Installation completed!"
echo "=================================="