# Four things are broken. Running this creates them and shows what a user sees.
clean() {
	k delete deploy,svc shop --ignore-not-found >/dev/null
	k delete pod ledger report caller --ignore-not-found --force --grace-period=0 >/dev/null 2>&1
	k delete pvc ledger --ignore-not-found >/dev/null
	kubectl delete pv ledger --ignore-not-found >/dev/null
	k delete events --all >/dev/null
}
clean
apply <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: shop}
spec:
  replicas: 2
  selector: {matchLabels: {app: shop}}
  template:
    metadata: {labels: {app: shop}}
    spec:
      terminationGracePeriodSeconds: 0
      containers:
      - name: c
        image: localhost:5001/first-watch-app:1
        env:
        - {name: POD, valueFrom: {fieldRef: {fieldPath: metadata.name}}}
        - {name: NODE, valueFrom: {fieldRef: {fieldPath: spec.nodeName}}}
---
apiVersion: v1
kind: Service
metadata: {name: shop}
spec: {selector: {app: shop}, ports: [{port: 80, targetPort: 8000}]}
---
apiVersion: v1
kind: PersistentVolume
metadata: {name: ledger}
spec:
  capacity: {storage: 1Gi}
  accessModes: [ReadWriteOnce]
  storageClassName: zonal
  hostPath: {path: /var/ledger}
  nodeAffinity:
    required:
      nodeSelectorTerms:
      - matchExpressions: [{key: topology.kubernetes.io/zone, operator: In, values: [a]}]
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: ledger}
spec: {accessModes: [ReadWriteOnce], storageClassName: zonal, resources: {requests: {storage: 1Gi}}}
---
apiVersion: v1
kind: Pod
metadata: {name: ledger}
spec:
  nodeSelector: {topology.kubernetes.io/zone: b}
  containers:
  - name: c
    image: localhost:5001/first-watch-app:1
    volumeMounts: [{name: data, mountPath: /data}]
  volumes: [{name: data, persistentVolumeClaim: {claimName: ledger}}]
---
apiVersion: v1
kind: Pod
metadata: {name: report}
spec:
  containers:
  - {name: c, image: "localhost:5001/first-watch-app:2"}
---
apiVersion: v1
kind: Pod
metadata: {name: caller}
spec:
  terminationGracePeriodSeconds: 0
  containers:
  - name: c
    image: localhost:5001/first-watch-app:1
    command: [sleep, "3600"]
    volumeMounts: [{name: token, mountPath: /var/run/tokens}]
  volumes:
  - name: token
    projected:
      sources:
      - serviceAccountToken: {path: cloud, audience: sts.first-watch.test, expirationSeconds: 3600}
YAML
k rollout status deploy/shop --timeout=180s >/dev/null
k wait pod/caller --for=condition=Ready --timeout=120s >/dev/null
sleep 20

echo '# 1. The shop does not answer.'
k get pods -l app=shop --no-headers | awk '{print "a shop Pod: " $2 " " $3}'
k exec caller -- python3 -c '
import urllib.request as u, urllib.error
try:
    print(u.urlopen("http://shop", timeout=3).status)
except urllib.error.URLError as e:
    print(e.reason)'
echo
echo '# 2. The ledger never starts.'
k get pod ledger --no-headers | awk '{print "ledger: " $3}'
echo
echo '# 3. Nor does the report.'
k get pod report --no-headers | awk '{print "report: " $3}' | sed 's/ErrImagePull/ImagePullBackOff/'
echo
echo '# 4. The caller is refused by the cloud.'
work=$(mktemp -d)
kubectl get --raw /openid/v1/jwks >"$work/jwks.json"
k exec caller -- cat /var/run/tokens/cloud |
	python3 ../src/sts.py "$work/jwks.json" https://kubernetes.default.svc.cluster.local \
		sts.first-watch.example system:serviceaccount:first-watch:default
rm -rf "$work"
