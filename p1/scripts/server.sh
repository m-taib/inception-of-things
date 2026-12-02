
#!/bin/bash

set -euo pipefail

SERVER_IP="192.168.56.110"
NODE_NAME="bel-kdios"
TOKEN_FILE="/vagrant/confs/.k3s-node-token"

echo "=================================="
echo " Installing K3s SERVER"
echo "=================================="

# Install required packages
apt-get update
apt-get install -y curl ca-certificates

# Install K3s in server mode
if ! command -v k3s >/dev/null 2>&1; then

    curl -sfL https://get.k3s.io | \
      K3S_NODE_NAME="$NODE_NAME" \
      sh -s - server \
      --node-ip "$SERVER_IP" \
      --advertise-address "$SERVER_IP" \
      --write-kubeconfig-mode 644

fi

# Enable and start K3s
systemctl enable --now k3s

# Wait for the cluster token
echo "Waiting for K3s server token..."

for i in $(seq 1 60); do
    if [ -s /var/lib/rancher/k3s/server/node-token ]; then
        break
    fi
    sleep 2
done

if [ ! -s /var/lib/rancher/k3s/server/node-token ]; then
    echo "ERROR: K3s server token was not generated."
    exit 1
fi

# Share the token with the worker through Vagrant's synced folder
mkdir -p /vagrant/confs

install -m 600 \
    /var/lib/rancher/k3s/server/node-token \
    "$TOKEN_FILE"

echo "K3s SERVER installation completed."
