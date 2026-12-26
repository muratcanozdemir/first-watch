# Ask for Pods that fit only on nodes that do not exist yet.
fake_nodes() { kubectl get nodes -l kwok-nodegroup=small -o name | wc -l; }
count() { k get pods -l app=burst --field-selector "status.phase=$1" -o name | wc -l; }
# until_state NODES RUNNING PENDING
until_state() {
	tries=0
	until [ "$(fake_nodes) $(count Running) $(count Pending)" = "$1 $2 $3" ]; do
		tries=$((tries + 1)); [ "$tries" -lt 120 ] || { echo "not reached: $1 nodes, $2 running, $3 pending" >&2; exit 1; }
		sleep 5
	done
}
show() { echo "fake nodes: $(fake_nodes), running: $(count Running), pending: $(count Pending)"; }
k delete deploy burst --ignore-not-found >/dev/null
until_state 0 0 0
k delete events --all >/dev/null
apply <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: burst}
spec:
  replicas: 0
  selector: {matchLabels: {app: burst}}
  template:
    metadata: {labels: {app: burst}}
    spec:
      terminationGracePeriodSeconds: 0
      nodeSelector: {kwok-nodegroup: small}
      tolerations: [{key: kwok-provider, operator: Exists}]
      containers:
      - {name: c, image: none, resources: {requests: {cpu: 1500m}}}
YAML
echo '# 3 replicas of 1.5 CPUs each, on nodes of 4 CPUs'
k scale deploy/burst --replicas=3 >/dev/null
until_state 2 3 0
show
k get events --field-selector reason=TriggeredScaleUp -o jsonpath='{.items[0].message}{"\n"}'
echo
echo '# 9 replicas; the group may have 3 nodes'
k scale deploy/burst --replicas=9 >/dev/null
until_state 3 6 3
sleep 20
show
k get events --field-selector reason=NotTriggerScaleUp --sort-by=.lastTimestamp -o jsonpath='{.items[-1:].message}{"\n"}'
echo
echo '# no replicas, until the autoscaler takes the nodes away'
k scale deploy/burst --replicas=0 >/dev/null
until_state 0 0 0
show
k delete deploy burst >/dev/null
