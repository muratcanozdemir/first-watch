#!/bin/sh
# Three-node cluster and a registry on 127.0.0.1:5001. The registry wiring
# follows https://kind.sigs.k8s.io/docs/user/local-registry/ (Apache-2.0).
set -eu
cd "$(dirname "$0")/.."
: "${KUBECONFIG:?run this through make up}"
docker inspect first-watch-registry >/dev/null 2>&1 ||
	docker run -d -p 127.0.0.1:5001:5000 --name first-watch-registry registry:3 >/dev/null
docker start first-watch-registry >/dev/null
printf 'kind: Cluster\napiVersion: kind.x-k8s.io/v1alpha4\nnodes:\n- role: control-plane\n- role: worker\n- role: worker\n' |
	kind create cluster --name first-watch --wait 180s --config -
# "localhost" inside a node is the node itself, so point it at the registry.
for node in $(kind get nodes --name first-watch); do
	docker exec "$node" mkdir -p /etc/containerd/certs.d/localhost:5001
	echo '[host."http://first-watch-registry:5000"]' |
		docker exec -i "$node" cp /dev/stdin /etc/containerd/certs.d/localhost:5001/hosts.toml
done
docker network connect kind first-watch-registry
# --wait above covers only the control plane. Spreading needs every node.
kubectl wait --for=condition=Ready nodes --all --timeout=180s
docker build -q -t localhost:5001/first-watch-app:1 app >/dev/null
docker push -q localhost:5001/first-watch-app:1 >/dev/null
kubectl create namespace first-watch
kubectl -n first-watch apply -f ship/app.yaml
kubectl -n first-watch rollout status deploy/app --timeout=180s
