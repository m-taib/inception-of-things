
#!/usr/bin/env bash

set -Eeuo pipefail

# ============================================================
# Configuration
# ============================================================

CLUSTER_NAME="inception-of-things"

GITEA_NAMESPACE="gitlab"
ARGOCD_NAMESPACE="argocd"

APP_NAME="inception-of-things"

LOCAL_BIN="$HOME/.local/bin"

# ============================================================
# Project paths
# ============================================================

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BONUS_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"

GITEA_DIR="$BONUS_DIR/gitea"
ARGOCD_APP_FILE="$BONUS_DIR/confs/argocdapp.yaml"

mkdir -p "$LOCAL_BIN"
export PATH="$LOCAL_BIN:$PATH"

# ============================================================
# Helpers
# ============================================================

section() {
    echo
    echo "=========================================="
    echo " $1"
    echo "=========================================="
}

fail() {
    echo
    echo "ERROR: $1"
    exit 1
}

command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# ============================================================
# Check required commands
# ============================================================

section "Checking required commands"

for cmd in curl grep sed base64; do
    command_exists "$cmd" || fail "$cmd is required."
done

# ============================================================
# Docker
# ============================================================

section "Checking Docker"

if ! command_exists docker; then
    echo "Docker is not installed."

    command_exists sudo || fail "sudo is required to install Docker."

    sudo apt-get update
    sudo apt-get install -y docker.io
fi

if ! docker info >/dev/null 2>&1; then
    echo "Docker daemon is not accessible. Trying to start it..."

    if command_exists systemctl; then
        if command_exists sudo; then
            sudo systemctl enable --now docker || true
        else
            systemctl start docker || true
        fi
    fi
fi

docker info >/dev/null 2>&1 ||
    fail "Docker is not running or your user cannot access Docker."

echo "Docker is ready."
docker --version

# ============================================================
# Architecture
# ============================================================

ARCH="$(uname -m)"

case "$ARCH" in
    x86_64)
        ARCH="amd64"
        ;;
    aarch64|arm64)
        ARCH="arm64"
        ;;
    *)
        fail "Unsupported architecture: $ARCH"
        ;;
esac

# ============================================================
# Install k3d
# ============================================================

section "Checking k3d"

if ! command_exists k3d; then
    echo "Installing k3d..."

    curl -fsSL \
        "https://github.com/k3d-io/k3d/releases/latest/download/k3d-linux-${ARCH}" \
        -o "$LOCAL_BIN/k3d"

    chmod +x "$LOCAL_BIN/k3d"
fi

echo "k3d is ready."
k3d version

# ============================================================
# Install kubectl
# ============================================================

section "Checking kubectl"

if ! command_exists kubectl; then
    echo "Installing kubectl..."

    KUBECTL_VERSION="$(curl -fsSL https://dl.k8s.io/release/stable.txt)"

    curl -fsSL \
        "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${ARCH}/kubectl" \
        -o "$LOCAL_BIN/kubectl"

    chmod +x "$LOCAL_BIN/kubectl"
fi

echo "kubectl is ready."
kubectl version --client

# ============================================================
# Check project files
# ============================================================

section "Checking project files"

[[ -d "$GITEA_DIR" ]] ||
    fail "Gitea directory not found: $GITEA_DIR"

[[ -f "$GITEA_DIR/namespace.yaml" ]] ||
    fail "Missing gitea/namespace.yaml"

[[ -f "$GITEA_DIR/deployment.yaml" ]] ||
    fail "Missing gitea/deployment.yaml"

[[ -f "$GITEA_DIR/service.yaml" ]] ||
    fail "Missing gitea/service.yaml"

[[ -f "$GITEA_DIR/pvc.yaml" ]] ||
    fail "Missing gitea/pvc.yaml"

[[ -f "$ARGOCD_APP_FILE" ]] ||
    fail "Argo CD application file not found: $ARGOCD_APP_FILE"

echo "All required project files exist."

# ============================================================
# Create k3d cluster
# ============================================================

section "Checking k3d cluster"

if k3d cluster list | grep -qw "$CLUSTER_NAME"; then
    echo "Cluster '$CLUSTER_NAME' already exists."
else
    echo "Creating cluster '$CLUSTER_NAME'..."

    k3d cluster create "$CLUSTER_NAME" \
        --servers 1 \
        --agents 0 \
        -p "8888:80@loadbalancer" ||
        fail "Could not create k3d cluster."
fi

# ============================================================
# Configure kubectl
# ============================================================

section "Configuring kubectl"

kubectl config use-context "k3d-$CLUSTER_NAME"

echo "Waiting for Kubernetes node..."

kubectl wait \
    --for=condition=Ready \
    nodes \
    --all \
    --timeout=180s ||
    fail "Kubernetes node did not become Ready."

kubectl get nodes

# ============================================================
# Deploy Gitea
# ============================================================

section "Deploying Gitea"

echo "Creating Gitea namespace..."

kubectl apply -f "$GITEA_DIR/namespace.yaml"

echo "Applying Gitea PVC..."

kubectl apply -n "$GITEA_NAMESPACE" -f "$GITEA_DIR/pvc.yaml"

echo "Applying Gitea deployment..."

kubectl apply -n "$GITEA_NAMESPACE" -f "$GITEA_DIR/deployment.yaml"

echo "Applying Gitea service..."

kubectl apply -n "$GITEA_NAMESPACE" -f "$GITEA_DIR/service.yaml"

echo "Waiting for Gitea deployment..."

kubectl rollout status \
    deployment/gitea \
    -n "$GITEA_NAMESPACE" \
    --timeout=300s ||
    fail "Gitea deployment did not become ready."

echo
echo "Gitea resources:"
kubectl get all -n "$GITEA_NAMESPACE"
kubectl get pvc -n "$GITEA_NAMESPACE"

# ============================================================
# Create Argo CD namespace
# ============================================================

section "Creating Argo CD namespace"

kubectl create namespace "$ARGOCD_NAMESPACE" \
    --dry-run=client -o yaml | kubectl apply -f -

# ============================================================
# Install Argo CD
# ============================================================

section "Installing Argo CD"

kubectl apply \
    --server-side \
    --force-conflicts \
    -n "$ARGOCD_NAMESPACE" \
    -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

# ============================================================
# Wait for Argo CD components
# ============================================================

section "Waiting for Argo CD"

echo "Waiting for argocd-server..."

kubectl rollout status \
    deployment/argocd-server \
    -n "$ARGOCD_NAMESPACE" \
    --timeout=300s ||
    fail "Argo CD server did not become ready."

echo "Waiting for argocd-repo-server..."

kubectl rollout status \
    deployment/argocd-repo-server \
    -n "$ARGOCD_NAMESPACE" \
    --timeout=300s ||
    fail "Argo CD repo server did not become ready."

echo "Waiting for application controller..."

kubectl rollout status \
    statefulset/argocd-application-controller \
    -n "$ARGOCD_NAMESPACE" \
    --timeout=300s ||
    fail "Argo CD application controller did not become ready."

# ============================================================
# Wait for Application CRD
# ============================================================

section "Checking Argo CD Application CRD"

kubectl wait \
    --for=condition=Established \
    crd/applications.argoproj.io \
    --timeout=120s ||
    fail "Argo CD Application CRD is not ready."

# ============================================================
# Create Argo CD application
# IMPORTANT: Do NOT wait for Git synchronization here.
# ============================================================

section "Creating Argo CD application"

kubectl apply -f "$ARGOCD_APP_FILE" ||
    fail "Could not create Argo CD application."

kubectl get application "$APP_NAME" \
    -n "$ARGOCD_NAMESPACE" ||
    fail "Argo CD application was not created."

echo
echo "Argo CD application has been created."
echo "Git synchronization will happen after the repository is available."

# ============================================================
# Initial admin password
# ============================================================

section "Argo CD initial admin password"

if kubectl get secret argocd-initial-admin-secret \
    -n "$ARGOCD_NAMESPACE" >/dev/null 2>&1; then

    ARGOCD_PASSWORD="$(
        kubectl get secret argocd-initial-admin-secret \
            -n "$ARGOCD_NAMESPACE" \
            -o jsonpath='{.data.password}' |
        base64 -d
    )"

    echo "Username: admin"
    echo "Password: $ARGOCD_PASSWORD"
else
    echo "Initial admin secret is not available yet."
fi

# ============================================================
# Final status
# ============================================================

section "Deployment completed"

echo
echo "--- Kubernetes nodes ---"
kubectl get nodes

echo
echo "--- Gitea ---"
kubectl get pods,svc,pvc -n "$GITEA_NAMESPACE"

echo
echo "--- Argo CD ---"
kubectl get pods,svc -n "$ARGOCD_NAMESPACE"

echo
echo "--- Argo CD application ---"
kubectl get applications -n "$ARGOCD_NAMESPACE"

echo
echo "=================================================="
echo " Initial deployment completed successfully!"
echo "=================================================="

echo
echo "NEXT STEPS:"
echo
echo "1. Access Gitea:"
echo "   kubectl port-forward svc/gitea -n gitlab 3000:3000"
echo
echo "   Open: http://localhost:3000"
echo
echo "2. Log in to Gitea and create:"
echo "   Owner: bel-kdio"
echo "   Repository: iot-app"
echo
echo "3. Push your project to Gitea."
echo
echo "4. Check Argo CD synchronization:"
echo "   kubectl get application inception-of-things -n argocd -w"
echo
echo "5. Access Argo CD:"
echo "   kubectl port-forward svc/argocd-server -n argocd 8080:443"
echo
echo "   Open: https://localhost:8080"
