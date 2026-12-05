#!/bin/bash

set -e

CLUSTER="inception-of-things"

echo "Checking K3d cluster..."

if k3d cluster list | grep -q "$CLUSTER"; then
    echo "Deleting K3d cluster: $CLUSTER"
    k3d cluster delete "$CLUSTER"
else
    echo "Cluster $CLUSTER does not exist."
fi

echo "Checking remaining clusters..."
k3d cluster list

echo "Cleanup completed!"