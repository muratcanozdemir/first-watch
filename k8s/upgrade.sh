# Upgrade the two workers one at a time while a client keeps calling. A kubelet
# cannot be downgraded again, so this needs a fresh cluster.
workers='first-watch-worker first-watch-worker2'
versions() { kubectl get nodes --no-headers -o custom-columns='NODE:.metadata.name,KUBELET:.status.nodeInfo.kubeletVersion'; }
pods_on() { k get pods -l app=app --no-headers -o custom-columns=NODE:.spec.nodeName | sort | uniq -c | awk '{print $1 " on " $2}'; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
echo '$ kubectl get nodes'
versions

apply <<'YAML'
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata: {name: app}
spec:
  minAvailable: 2
  selector: {matchLabels: {app: app}}
---
apiVersion: v1
kind: Pod
metadata: {name: caller}
spec:
  terminationGracePeriodSeconds: 0
  # On the control plane, which is not drained.
  nodeSelector: {node-role.kubernetes.io/control-plane: ""}
  tolerations: [{key: node-role.kubernetes.io/control-plane, operator: Exists}]
  containers:
  - name: c
    image: localhost:5001/first-watch-app:1
    command:
    - python3
    - -c
    - |
      import time, urllib.request as u
      while True:
          try:
              u.urlopen("http://app", timeout=2).read(); print("ok", flush=True)
          except OSError:
              print("failed", flush=True)
          time.sleep(0.1)
YAML
k wait pod/caller --for=condition=Ready --timeout=120s >/dev/null

echo
echo '# a budget that allows no disruption: 2 replicas, at least 2 available'
kubectl drain first-watch-worker --ignore-daemonsets --delete-emptydir-data --timeout=20s 2>&1 |
	grep -m1 -o 'Cannot evict pod as it would violate.*budget\.'
kubectl uncordon first-watch-worker >/dev/null

echo
echo '# at least 1 available'
k patch pdb app -p '{"spec":{"minAvailable":1}}' >/dev/null
docker cp first-watch-control-plane:/usr/bin/kubelet "$work/kubelet"
for node in $workers; do
	kubectl drain "$node" --ignore-daemonsets --delete-emptydir-data --timeout=180s >/dev/null 2>&1
	docker cp "$work/kubelet" "$node:/usr/bin/kubelet"
	docker exec "$node" systemctl restart kubelet
	tries=0
	until [ "$(kubectl get node "$node" -o jsonpath='{.status.nodeInfo.kubeletVersion}')" = v1.37.0 ]; do
		tries=$((tries + 1)); [ "$tries" -lt 90 ] || { echo "$node did not come back" >&2; exit 1; }
		sleep 2
	done
	kubectl wait node "$node" --for=condition=Ready --timeout=180s >/dev/null
	kubectl uncordon "$node" >/dev/null
	k rollout status deploy/app --timeout=180s >/dev/null
	echo "upgraded $node"
done
sleep 10
echo
versions
echo
echo '# where the two replicas are now'
pods_on
echo
echo '# requests during all of this'
k logs caller | awk '/^ok/{ok++} /^failed/{bad++} END {print (ok > 100 ? "more than 100 answered" : ok " answered") ", " bad+0 " failed"}'
