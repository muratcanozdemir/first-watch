# When is the volume made, and so where?
cleanup() { k delete pod late --ignore-not-found --now >/dev/null; k delete pvc late --ignore-not-found >/dev/null; }
cleanup
echo "binding mode of the default class: $(kubectl get storageclass standard -o jsonpath='{.volumeBindingMode}')"
apply <<'YAML'
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: late}
spec:
  accessModes: [ReadWriteOnce]
  resources: {requests: {storage: 1Gi}}
YAML
sleep 10
echo "claim with no Pod, 10 s later: $(k get pvc late -o jsonpath='{.status.phase}')"
apply <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: late}
spec:
  nodeSelector: {topology.kubernetes.io/zone: b}
  containers:
  - name: c
    image: localhost:5001/first-watch-app:1
    command: [sleep, "3600"]
    volumeMounts: [{name: data, mountPath: /data}]
  volumes: [{name: data, persistentVolumeClaim: {claimName: late}}]
YAML
k wait pod/late --for=condition=Ready --timeout=180s >/dev/null
echo "claim once a Pod wants zone b: $(k get pvc late -o jsonpath='{.status.phase}')"
node=$(kubectl get pv "$(k get pvc late -o jsonpath='{.spec.volumeName}')" -o jsonpath='{.spec.nodeAffinity.required.nodeSelectorTerms[0].matchExpressions[0].values[0]}')
echo "the volume is tied to a node in zone: $(kubectl get node "$node" -o jsonpath='{.metadata.labels.topology\.kubernetes\.io/zone}')"
cleanup
