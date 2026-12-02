
#!/usr/bin/env bash

set -e

# ==========================================
# Configuration
# ==========================================

BIN_DIR="$HOME/goinfre/bin"
CLUSTER_NAME="inception-of-things"
NAMESPACE="argocd"

mkdir -p "$BIN_DIR"
export PATH="$BIN_DIR:$PATH"

echo "[INFO] Starting Inception of Things setup..."

# ==========================================
# Install K3d
# ==========================================

if command -v k3d &> /dev/null; then
    echo "[INFO] K3d is already installed: $(k3d version)"
else
    echo "[INFO] Installing K3d into $BIN_DIR..."

    curl -s https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh \
        | K3D_INSTALL_DIR="$BIN_DIR" USE_SUDO=false bash
fi

# ==========================================
# Install kubectl
# ==========================================

if command -v kubectl &> /dev/null; then
    echo "[INFO] kubectl is already installed."
else
    echo "[INFO] Installing kubectl..."

    KUBECTL_VERSION=$(curl -Ls https://dl.k8s.io/release/stable.txt)

    curl -fL -o "$BIN_DIR/kubectl" \
        "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl"

    chmod +x "$BIN_DIR/kubectl"
fi

# ==========================================
# Create K3d cluster
# ==========================================

if k3d cluster list | grep -q "$CLUSTER_NAME"; then
    echo "[INFO] Cluster $CLUSTER_NAME already exists."
else
    echo "[INFO] Creating K3d cluster..."

    k3d cluster create "$CLUSTER_NAME" \
        -p "8888:80@loadbalancer"
fi

# ==========================================
# Configure kubectl
# ==========================================

echo "[INFO] Configuring kubectl context..."

k3d kubeconfig merge "$CLUSTER_NAME" --kubeconfig-switch-context

# ==========================================
# Wait for Kubernetes
# ==========================================

echo "[INFO] Waiting for Kubernetes API..."

kubectl wait --for=condition=Ready nodes --all --timeout=180s

echo "[INFO] Kubernetes is ready!"

kubectl get nodes

# ==========================================
# Install ArgoCD
# ==========================================

echo "[INFO] Creating ArgoCD namespace..."

kubectl create namespace "$NAMESPACE" \
    --dry-run=client -o yaml | kubectl apply -f -

echo "[INFO] Installing ArgoCD..."

kubectl apply -n "$NAMESPACE" \
    --server-side \
    --force-conflicts \
    -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

# ==========================================
# Wait for ArgoCD
# ==========================================

echo "[INFO] Waiting for ArgoCD pods..."

kubectl wait \
    --for=condition=Ready \
    pods \
    --all \
    -n "$NAMESPACE" \
    --timeout=300s

echo "[INFO] ArgoCD is ready!"

kubectl get pods -n "$NAMESPACE"

# ==========================================
# Apply Application
# ==========================================

echo "[INFO] Applying ArgoCD application..."

kubectl apply -f ../confs/application.yaml

# ==========================================
# Display ArgoCD credentials
# ==========================================

echo ""
echo "=========================================="
echo "          ArgoCD Credentials"
echo "=========================================="

echo "[INFO] Initial admin password:"

kubectl get secret argocd-initial-admin-secret \
    -n "$NAMESPACE" \
    -o jsonpath='{.data.password}' | base64 -d

echo ""
echo ""
echo "[INFO] ArgoCD setup completed!"
echo "=========================================="
echo "Access ArgoCD through:"
echo "https://localhost:8080"
echo "=========================================="
