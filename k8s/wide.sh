# Sourced by the experiments on zones: one replica in each zone behind a Service,
# and a client in zone a.
# Start again, so that nothing patched by an earlier run is left.
k delete deploy/wide svc/wide pod/client --ignore-not-found >/dev/null
apply <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: wide}
spec:
  replicas: 3
  selector: {matchLabels: {app: wide}}
  template:
    metadata: {labels: {app: wide}}
    spec:
      terminationGracePeriodSeconds: 0
      topologySpreadConstraints:
      - {maxSkew: 1, topologyKey: topology.kubernetes.io/zone, whenUnsatisfiable: DoNotSchedule, labelSelector: {matchLabels: {app: wide}}}
      tolerations:
      - {key: node.kubernetes.io/unreachable, operator: Exists, effect: NoExecute, tolerationSeconds: 20}
      containers:
      - name: c
        image: localhost:5001/first-watch-app:1
        env:
        - {name: POD, valueFrom: {fieldRef: {fieldPath: metadata.name}}}
        - {name: NODE, valueFrom: {fieldRef: {fieldPath: spec.nodeName}}}
---
apiVersion: v1
kind: Service
metadata: {name: wide}
spec: {selector: {app: wide}, ports: [{port: 80, targetPort: 8080}]}
---
apiVersion: v1
kind: Pod
metadata: {name: client}
spec:
  terminationGracePeriodSeconds: 0
  nodeSelector: {topology.kubernetes.io/zone: a}
  containers:
  - {name: c, image: localhost:5001/first-watch-app:1, command: [sleep, "3600"]}
YAML
k rollout status deploy/wide --timeout=180s >/dev/null
k wait pod/client --for=condition=Ready --timeout=120s >/dev/null
ready() { k get endpointslices -l kubernetes.io/service-name=wide -o jsonpath='{range .items[*].endpoints[?(@.conditions.ready==true)]}{.nodeName}{"\n"}{end}' | wc -l; }
# The endpoints can lag behind the rollout.
tries=0
until [ "$(ready)" = 3 ]; do tries=$((tries + 1)); [ "$tries" -lt 60 ] || exit 1; sleep 1; done
sleep 5
nodes=$(kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}={.metadata.labels.topology\.kubernetes\.io/zone} {end}')
# ask N: send N requests, one connection each, and print who answered each.
url=http://$(k get svc wide -o jsonpath='{.spec.clusterIP}')
ask() {
	k exec client -- python3 -c '
import sys, time, urllib.request as u
zones = dict(p.split("=", 1) for p in sys.argv[2].split())
for _ in range(int(sys.argv[1])):
    start = time.time()
    try:
        node = u.urlopen(sys.argv[3], timeout=2).read().decode().split()[-1]
        slow = "50 ms or more" if time.time() - start >= 0.05 else "under 50 ms"
        print(f"answered from zone {zones[node]}, {slow}")
    except OSError:
        print("no answer")
' "$1" "$nodes" "$url" | sort | uniq -c | sed -E 's/^ +[0-9]+ //'
}
