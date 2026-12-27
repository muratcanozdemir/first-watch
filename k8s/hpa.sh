# A fixed amount of work, shared by however many Pods there are, and an
# autoscaler that only sees how busy those Pods are.
metrics() { kubectl -n kube-system scale deploy/metrics-server --replicas="$1" >/dev/null; }
clean() { k delete hpa,deploy,svc,cm -l lab=hpa --ignore-not-found >/dev/null; }
restore() {
	clean
	metrics 1
	kubectl -n kube-system rollout status deploy/metrics-server --timeout=180s >/dev/null
}
trap restore EXIT
trap 'exit 1' INT TERM
clean
# work MILLICORES: how much there is to do, for all the Pods together.
work() {
	k create cm work --from-literal=total="$1" --dry-run=client -o yaml |
		k label --local -f - lab=hpa -o yaml | apply
}
replicas() { k get deploy burner -o jsonpath='{.status.replicas}'; }
# until_replicas N: wait for N, and for it to still be N a while later.
until_replicas() {
	tries=0
	until [ "$(replicas)" = "$1" ] && sleep 45 && [ "$(replicas)" = "$1" ]; do
		tries=$((tries + 1)); [ "$tries" -lt 90 ] || { echo "not reached: $1 replicas, there are $(replicas)" >&2; exit 1; }
		sleep 5
	done
	echo "replicas: $1"
}
condition() { k get hpa burner -o jsonpath="{.status.conditions[?(@.type==\"$1\")].reason}"; }

work 0
apply <<'YAML'
apiVersion: v1
kind: ConfigMap
metadata: {name: burner, labels: {lab: hpa}}
data:
  burn.py: |
    # Uses its share of the work: the total, divided by the ready Pods.
    import socket, time
    share, checked = 0, 0
    while True:
        if time.monotonic() - checked > 2:
            checked = time.monotonic()
            try:
                pods = len(socket.getaddrinfo("burner", 80, type=socket.SOCK_STREAM))
                share = int(open("/work/total").read()) / pods
            except OSError:
                share = 0
        start = time.process_time()
        while time.process_time() - start < min(share / 1000, 1) * 0.1:
            pass
        time.sleep(max(0, 0.1 - share / 10000))
---
apiVersion: v1
kind: Service
metadata: {name: burner, labels: {lab: hpa}}
spec:
  clusterIP: None
  selector: {app: burner}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: burner, labels: {lab: hpa}}
spec:
  replicas: 1
  selector: {matchLabels: {app: burner}}
  template:
    metadata: {labels: {app: burner}}
    spec:
      terminationGracePeriodSeconds: 0
      containers:
      - name: c
        image: localhost:5001/first-watch-app:1
        command: [python3, /code/burn.py]
        resources: {requests: {cpu: 200m}, limits: {cpu: 200m}}
        volumeMounts: [{name: code, mountPath: /code}, {name: work, mountPath: /work}]
      volumes:
      - {name: code, configMap: {name: burner}}
      - {name: work, configMap: {name: work}}
---
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata: {name: burner, labels: {lab: hpa}}
spec:
  scaleTargetRef: {apiVersion: apps/v1, kind: Deployment, name: burner}
  minReplicas: 1
  maxReplicas: 6
  metrics:
  - type: Resource
    resource: {name: cpu, target: {type: Utilization, averageUtilization: 50}}
  behavior:
    scaleDown: {stabilizationWindowSeconds: 30}
YAML
k rollout status deploy/burner --timeout=180s >/dev/null

echo '# 350 millicores of work; each Pod asks for 200 and should be half busy'
work 350
until_replicas 4
echo
echo '# 900 millicores of work; at most 6 Pods'
work 900
until_replicas 6
echo "ScalingLimited: $(condition ScalingLimited)"
echo
echo '# no work, but metrics-server is gone'
metrics 0
work 0
sleep 150
echo "replicas: $(replicas)"
echo "ScalingActive: $(condition ScalingActive)"
echo
echo '# metrics-server is back'
metrics 1
until_replicas 1
