# A small node: how much of it Pods get, how many it takes, and what happens
# when one Pod, and then the node, runs out of memory.
node=first-watch-worker2
clean() { k delete pod -l lab=reserve --ignore-not-found --force --grace-period=0 >/dev/null 2>&1; }
# A failed tidy-up at the end does not fail the experiment.
trap 'clean || true' EXIT
trap 'exit 1' INT TERM
clean
# Pressure from an earlier run keeps new Pods away for a while.
kubectl wait --for=condition=MemoryPressure=false "node/$node" --timeout=180s >/dev/null
# hog NAME MIB [RESOURCES]: a Pod that takes MIB of memory, a little at a time.
hog() {
	apply <<YAML
apiVersion: v1
kind: Pod
metadata: {name: $1, labels: {lab: reserve}}
spec:
  restartPolicy: Never
  terminationGracePeriodSeconds: 0
  nodeSelector: {lab: small}
  tolerations: [{key: lab, operator: Exists}]
  containers:
  - name: c
    image: localhost:5001/first-watch-app:1
    resources: ${3:-"{}"}
    command: [python3, -c, "import time\nheld = []\nwhile len(held) < $2 // 5:\n    held.append(b'x' * (5 << 20))\n    time.sleep(0.5)\ntime.sleep(3600)"]
YAML
}
phase() { k get pod "$1" -o jsonpath='{.status.phase}'; }
# why POD: Running, or the reason it is not.
why() {
	reason=$(k get pod "$1" -o jsonpath='{.status.reason}')
	[ -n "$reason" ] || reason=$(k get pod "$1" -o jsonpath='{.status.containerStatuses[0].state.terminated.reason}')
	echo "$1: ${reason:-$(phase "$1")}"
}
count() { k get pods -l lab=reserve --field-selector "status.phase=$1" -o name | wc -l; }

memory=$(kubectl get node $node -o jsonpath='{.status.allocatable.memory}')
echo "# the node gives Pods $memory, and takes $(kubectl get node $node -o jsonpath='{.status.allocatable.pods}') Pods"
echo
echo '# 12 tiny Pods, beside the two that every node runs'
for n in 1 2 3 4 5 6 7 8 9 10 11 12; do hog "tiny-$n" 0; done
tries=0
until [ "$(count Running) $(count Pending)" = '10 2' ]; do
	tries=$((tries + 1)); [ "$tries" -lt 60 ] || break
	sleep 2
done
echo "running: $(count Running), pending: $(count Pending)"
k get events --field-selector reason=FailedScheduling -o jsonpath='{.items[0].message}{"\n"}' | grep -o 'Too many pods'
clean

echo
echo '# a Pod that takes 100Mi with a limit of 64Mi'
hog limited 100 '{limits: {memory: 64Mi}}'
k wait pod/limited --for=jsonpath='{.status.phase}'=Failed --timeout=120s >/dev/null
# The reason is usually OOMKilled, now and then only Error. The code does not vary.
echo "limited: exit code $(k get pod limited -o jsonpath='{.status.containerStatuses[0].state.terminated.exitCode}')"
clean

echo
echo '# no limits: quiet asked for nothing, modest and greedy for some'
hog quiet 100
hog modest 150 '{requests: {memory: 160Mi}}'
k wait pod/quiet pod/modest --for=condition=Ready --timeout=120s >/dev/null
sleep 20
hog greedy 330 '{requests: {memory: 50Mi}}'
tries=0
until [ "$(count Failed)" -gt 0 ]; do
	tries=$((tries + 1)); [ "$tries" -lt 90 ] || break
	sleep 2
done
sleep 30
for pod in quiet modest greedy; do why "$pod"; done
