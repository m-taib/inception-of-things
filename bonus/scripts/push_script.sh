#!/usr/bin/env bash

set -euo pipefail

# ==========================================
# Configuration
# ==========================================

GITHUB_REPO="https://github.com/m-taib/iot-app.git"
GITEA_REPO="http://localhost:3000/mtaib/iot-app.git"

PROJECT_NAME="iot-app"
PROJECT_DIR="$HOME/Desktop/$PROJECT_NAME"

# ==========================================
# Helper functions
# ==========================================

print_section() {
    echo ""
    echo "=========================================="
    echo " $1"
    echo "=========================================="
}

# ==========================================
# Check dependencies
# ==========================================

print_section "Checking dependencies"

for cmd in git curl; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "ERROR: $cmd is not installed."
        exit 1
    fi
done

echo "Git is ready."
git --version

# ==========================================
# Check Gitea connection
# ==========================================

print_section "Checking Gitea"

if ! curl -fsS http://localhost:3000/api/healthz >/dev/null; then
    echo "ERROR: Cannot reach Gitea."
    echo "Start port forwarding with:"
    echo "kubectl port-forward -n gitlab svc/gitea 3000:3000"
    exit 1
fi

echo "Gitea is reachable."

# ==========================================
# Clone GitHub repository
# ==========================================

print_section "Checking local repository"

if [[ ! -d "$PROJECT_DIR/.git" ]]; then

    if [[ -e "$PROJECT_DIR" ]]; then
        echo "ERROR: $PROJECT_DIR exists but is not a Git repository."
        exit 1
    fi

    echo "Cloning GitHub repository..."

    mkdir -p "$(dirname "$PROJECT_DIR")"
    git clone "$GITHUB_REPO" "$PROJECT_DIR"

else
    echo "Repository already exists."
fi

cd "$PROJECT_DIR"

# ==========================================
# Check GitHub remote
# ==========================================

print_section "Checking GitHub remote"

if git remote get-url origin >/dev/null 2>&1; then
    git remote set-url origin "$GITHUB_REPO"
else
    git remote add origin "$GITHUB_REPO"
fi

echo "GitHub remote configured."

# ==========================================
# Configure Gitea remote
# ==========================================

print_section "Configuring Gitea remote"

if git remote get-url gitea >/dev/null 2>&1; then
    git remote set-url gitea "$GITEA_REPO"
else
    git remote add gitea "$GITEA_REPO"
fi

git remote -v

# ==========================================
# Determine current branch
# ==========================================

print_section "Checking Git branch"

BRANCH=$(git branch --show-current)

if [[ -z "$BRANCH" ]]; then
    echo "ERROR: No current branch found."
    exit 1
fi

echo "Current branch: $BRANCH"

# ==========================================
# Check working tree
# ==========================================

print_section "Checking working tree"

if [[ -n "$(git status --porcelain)" ]]; then
    echo "ERROR: You have uncommitted changes."
    echo "Commit or stash your changes before continuing."
    exit 1
fi

echo "Working tree is clean."

# ==========================================
# Push to Gitea
# ==========================================

print_section "Pushing repository to Gitea"

git push -u gitea "$BRANCH"

# ==========================================
# Verification
# ==========================================

print_section "Verifying Gitea repository"

git ls-remote --heads gitea "$BRANCH"

echo ""
echo "=========================================="
echo " Successfully pushed to Gitea!"
echo "=========================================="

echo "GitHub: $GITHUB_REPO"
echo "Gitea:  $GITEA_REPO"
echo "Branch: $BRANCH"
echo "Local:  $PROJECT_DIR"
