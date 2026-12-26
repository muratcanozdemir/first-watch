# A volume that exists in one zone, and a Pod that uses it.
zone_of() { kubectl get node "$1" -o jsonpath='{.metadata.labels.topology\.kubernetes\.io/zone}'; }
where() { k get pods -l app=keeper --field-selector status.phase=Running -o jsonpath='{.items[0].spec.nodeName}'; }
# Move the Pod off its node, and wait for the old one to be gone.
move() {
	kubectl cordon "$(where)" >/dev/null
	k delete pod -l app=keeper >/dev/null
}
cleanup() {
	kubectl uncordon -l topology.kubernetes.io/zone >/dev/null
	k delete deploy keeper --ignore-not-found >/dev/null
	k delete pod -l app=keeper --ignore-not-found --force --grace-period=0 >/dev/null 2>&1
	k delete pvc disk --ignore-not-found >/dev/null
	kubectl delete pv disk-a --ignore-not-found >/dev/null
}
trap cleanup EXIT
trap 'exit 1' INT TERM
cleanup
docker exec first-watch-worker sh -c 'rm -f /mnt/disk/log'

apply <<'YAML'
apiVersion: v1
kind: PersistentVolume
metadata: {name: disk-a}
spec:
  capacity: {storage: 1Gi}
  accessModes: [ReadWriteOnce]
  storageClassName: zonal
  hostPath: {path: /mnt/disk}
  nodeAffinity:
    required:
      nodeSelectorTerms:
      - matchExpressions: [{key: topology.kubernetes.io/zone, operator: In, values: [a]}]
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: disk}
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: zonal
  resources: {requests: {storage: 1Gi}}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: keeper}
spec:
  replicas: 1
  selector: {matchLabels: {app: keeper}}
  template:
    metadata: {labels: {app: keeper}}
    spec:
      terminationGracePeriodSeconds: 0
      containers:
      - name: c
        image: localhost:5001/first-watch-app:1
        command: [sh, -c, 'echo started >>/data/log; sleep 3600']
        volumeMounts: [{name: data, mountPath: /data}]
      securityContext: {runAsUser: 0}
      volumes: [{name: data, persistentVolumeClaim: {claimName: disk}}]
YAML
k rollout status deploy/keeper --timeout=120s >/dev/null
first=$(where)
echo "first start:  zone $(zone_of "$first")"

move
k rollout status deploy/keeper --timeout=120s >/dev/null
second=$(where)
[ "$second" != "$first" ] && other='another node' || other='the same node'
echo "after a move: zone $(zone_of "$second"), $other"
echo "starts recorded on the disk: $(k exec deploy/keeper -- sh -c 'wc -l </data/log')"

# Now no node of zone a will take it.
move
sleep 10
echo
echo '# both nodes of zone a are cordoned; zone b has room'
k get pods -l app=keeper --no-headers | awk '{print "the Pod is " $3}'
k get events --field-selector reason=FailedScheduling --sort-by=.lastTimestamp \
	-o jsonpath='{range .items[*]}{.message}{"\n"}{end}' | tail -n 1 | sed 's/ preemption:.*//'
