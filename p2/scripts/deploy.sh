#!/bin/bash
set -e

echo "Applying application deployments..."

kubectl apply -f /vagrant/confs/app1/deployment.yaml
kubectl apply -f /vagrant/confs/app2/deployment.yaml
kubectl apply -f /vagrant/confs/app3/deployment.yaml

echo "Applying application services..."

kubectl apply -f /vagrant/confs/app1/service.yaml
kubectl apply -f /vagrant/confs/app2/service.yaml
kubectl apply -f /vagrant/confs/app3/service.yaml

echo "Applying Ingress..."

kubectl apply -f /vagrant/confs/ingress.yaml

echo "All resources applied!"
kubectl get deployments
kubectl get services
kubectl get ingress