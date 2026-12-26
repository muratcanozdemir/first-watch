#!/bin/sh
# Run one experiment against the lab cluster. Usage: k8s/run.sh NAME
set -eu
cd "$(dirname "$0")"
: "${KUBECONFIG:?point KUBECONFIG at the lab cluster}"
[ "$(kubectl config current-context)" = kind-first-watch ] ||
	{ echo "refusing: the current context is not kind-first-watch" >&2; exit 1; }
k() { kubectl -n first-watch "$@"; }
node() { docker exec first-watch-control-plane "$@"; }
apply() { k apply -f - >/dev/null; }
# Every experiment starts from two ready replicas.
k scale deploy/app --replicas=2 >/dev/null
k rollout status deploy/app --timeout=180s >/dev/null
# A Pod being deleted is still listed, so wait until it has gone.
tries=0
while [ "$(k get pods -l app=app -o name | wc -l)" != 2 ]; do
	tries=$((tries + 1)); [ "$tries" -lt 90 ] || { echo 'the extra Pods did not go away' >&2; exit 1; }
	sleep 1
done
. "./$1.sh"
