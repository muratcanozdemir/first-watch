# A cloud takes a node back: a short notice, and then the machine is gone,
# whatever is still running on it. Here the notice starts a drain, and a frozen
# container is the machine going.
work=$(mktemp -d)
frozen=
clean() {
	for n in $frozen; do docker unpause "$n" >/dev/null 2>&1 || true; done
	kubectl uncordon first-watch-worker first-watch-worker2 >/dev/null
	k delete deploy job --ignore-not-found >/dev/null
	k delete pdb job --ignore-not-found >/dev/null
	k delete pod -l app=job --ignore-not-found --force --grace-period=0 >/dev/null 2>&1
}
trap 'clean; rm -rf "$work"' EXIT
trap 'exit 1' INT TERM
clean
freeze() { frozen=$1; docker pause "$1" >/dev/null; }
thaw() {
	docker unpause "$frozen" >/dev/null
	kubectl wait node "$frozen" --for=condition=Ready --timeout=180s >/dev/null
	kubectl uncordon "$frozen" >/dev/null
	frozen=
}
node_of_a_job() { k get pods -l app=job --field-selector status.phase=Running -o jsonpath='{.items[0].spec.nodeName}'; }
budget() { k get pdb job -o jsonpath='healthy: {.status.currentHealthy} of the {.status.desiredHealthy} wanted{"\n"}'; }

# Two replicas. Told to stop, each needs WORK seconds to finish what it is doing.
apply <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: job}
spec:
  replicas: 2
  selector: {matchLabels: {app: job}}
  template:
    metadata: {labels: {app: job}}
    spec:
      terminationGracePeriodSeconds: 60
      topologySpreadConstraints:
      - {maxSkew: 1, topologyKey: kubernetes.io/hostname, whenUnsatisfiable: DoNotSchedule, nodeTaintsPolicy: Honor, labelSelector: {matchLabels: {app: job}}}
      containers:
      - name: c
        image: localhost:5001/first-watch-app:1
        env: [{name: WORK, value: "5"}]
        command:
        - python3
        - -c
        - |
          import os, signal, sys, time
          def stop(*_):
              print("told to stop", flush=True)
              time.sleep(int(os.environ["WORK"]))
              print("finished its work", flush=True)
              sys.exit(0)
          signal.signal(signal.SIGTERM, stop)
          print("working", flush=True)
          while True:
              time.sleep(1)
---
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata: {name: job}
spec:
  minAvailable: 2
  selector: {matchLabels: {app: job}}
YAML
k rollout status deploy/job --timeout=180s >/dev/null
tries=0
until [ "$(k get pdb job -o jsonpath='{.status.currentHealthy}')" = 2 ]; do
	tries=$((tries + 1)); [ "$tries" -lt 60 ] || exit 1
	sleep 1
done

echo '# a budget that wants both replicas'
budget
node=$(node_of_a_job)
kubectl drain "$node" --ignore-daemonsets --delete-emptydir-data --timeout=10s 2>&1 |
	grep -m1 -o 'Cannot evict pod as it would violate.*budget\.'
echo 'the notice runs out, and the node is gone'
freeze "$node"
kubectl wait node "$node" --for=condition=Ready=Unknown --timeout=180s >/dev/null
sleep 10
budget
thaw
k delete pdb job >/dev/null

# notice SECONDS_OF_WORK: drain, and take the node ten seconds later.
notice() {
	k set env deploy/job WORK="$1" >/dev/null
	k rollout status deploy/job --timeout=180s >/dev/null
	# Let the Pods of the previous round go.
	tries=0
	while [ "$(k get pods -l app=job -o name | wc -l)" != 2 ]; do
		tries=$((tries + 1)); [ "$tries" -lt 90 ] || exit 1
		sleep 1
	done
	node=$(node_of_a_job)
	pod=$(k get pods -l app=job --field-selector "spec.nodeName=$node" -o jsonpath='{.items[0].metadata.name}')
	k logs -f "$pod" >"$work/log" 2>/dev/null &
	follow=$!
	sleep 2
	echo
	echo "# ten seconds of notice, $1 seconds of work"
	kubectl drain "$node" --ignore-daemonsets --delete-emptydir-data --timeout=10s >/dev/null 2>&1 &
	drain=$!
	sleep 10
	freeze "$node"
	cat "$work/log"
	kill "$follow" 2>/dev/null || true
	wait "$drain" || true
	thaw
}
notice 5
notice 30
