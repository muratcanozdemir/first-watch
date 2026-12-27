# Eight things are broken. Running this creates them and shows what a user sees.
clean() {
	k delete deploy,svc shop --ignore-not-found >/dev/null
	k delete pod ledger report caller --ignore-not-found --force --grace-period=0 >/dev/null 2>&1
	k delete pvc ledger --ignore-not-found >/dev/null
	kubectl delete pv ledger --ignore-not-found >/dev/null
	k delete deploy billing search stock --ignore-not-found >/dev/null
	k delete svc stock --ignore-not-found >/dev/null
	k delete pod till auditor --ignore-not-found --force --grace-period=0 >/dev/null 2>&1
	k delete pdb billing --ignore-not-found >/dev/null
	k delete networkpolicy stock --ignore-not-found >/dev/null
	k delete sa auditor --ignore-not-found >/dev/null
	k delete role,rolebinding auditor --ignore-not-found >/dev/null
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
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: billing}
spec:
  replicas: 1
  selector: {matchLabels: {app: billing}}
  template:
    metadata: {labels: {app: billing}}
    spec:
      terminationGracePeriodSeconds: 0
      containers:
      - {name: c, image: localhost:5001/first-watch-app:1, command: [sleep, "3600"]}
---
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata: {name: billing}
spec: {minAvailable: 1, selector: {matchLabels: {app: billing}}}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: search}
spec:
  replicas: 3
  selector: {matchLabels: {app: search}}
  template:
    metadata: {labels: {app: search}}
    spec:
      terminationGracePeriodSeconds: 0
      topologySpreadConstraints:
      - {maxSkew: 1, topologyKey: kubernetes.io/hostname, whenUnsatisfiable: DoNotSchedule, labelSelector: {matchLabels: {app: search}}}
      containers:
      - {name: c, image: localhost:5001/first-watch-app:1, command: [sleep, "3600"]}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: stock}
spec:
  replicas: 1
  selector: {matchLabels: {app: stock}}
  template:
    metadata: {labels: {app: stock}}
    spec:
      terminationGracePeriodSeconds: 0
      containers:
      - name: c
        image: localhost:5001/first-watch-app:1
        env:
        - {name: POD, valueFrom: {fieldRef: {fieldPath: metadata.name}}}
        - {name: NODE, valueFrom: {fieldRef: {fieldPath: spec.nodeName}}}
        readinessProbe: {httpGet: {path: /, port: 8080}}
---
apiVersion: v1
kind: Service
metadata: {name: stock}
spec: {selector: {app: stock}, ports: [{port: 80, targetPort: 8080}]}
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: stock}
spec:
  podSelector: {matchLabels: {app: stock}}
  ingress:
  - from: [{podSelector: {matchLabels: {app: checkout}}}]
---
apiVersion: v1
kind: Pod
metadata: {name: till, labels: {app: till}}
spec:
  terminationGracePeriodSeconds: 0
  containers:
  - {name: c, image: localhost:5001/first-watch-app:1, command: [sleep, "3600"]}
---
apiVersion: v1
kind: ServiceAccount
metadata: {name: auditor}
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata: {name: auditor}
rules: [{apiGroups: [""], resources: [pods], verbs: [get, list]}]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata: {name: auditor}
roleRef: {apiGroup: rbac.authorization.k8s.io, kind: Role, name: auditor}
subjects: [{kind: ServiceAccount, name: auditor, namespace: default}]
---
apiVersion: v1
kind: Pod
metadata: {name: auditor}
spec:
  serviceAccountName: auditor
  terminationGracePeriodSeconds: 0
  containers:
  - {name: c, image: localhost:5001/first-watch-app:1, command: [sleep, "3600"]}
YAML
k rollout status deploy/shop --timeout=180s >/dev/null
k wait pod/caller pod/till pod/auditor --for=condition=Ready --timeout=120s >/dev/null
k rollout status deploy/billing --timeout=180s >/dev/null
k rollout status deploy/stock --timeout=180s >/dev/null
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

echo
echo '# 5. A node cannot be emptied.'
node=$(k get pods -l app=billing -o jsonpath='{.items[0].spec.nodeName}')
kubectl drain "$node" --ignore-daemonsets --pod-selector=app=billing --timeout=10s 2>&1 |
	grep -m1 -o 'Cannot evict pod as it would violate.*budget\.'
kubectl uncordon "$node" >/dev/null
echo
echo '# 6. Search is a replica short, on nodes with room.'
k get pods -l app=search --no-headers | awk '{print $3}' | sort | uniq -c | awk '{print $2 ": " $1}'
echo
echo '# 7. The till cannot reach the stock.'
k exec till -- python3 -c '
import urllib.request as u
try:
    print(u.urlopen("http://stock", timeout=3).status)
except OSError as e:
    print(getattr(e, "reason", e))'
echo
echo '# 8. The auditor may not look.'
k exec auditor -- python3 -c '
import ssl, urllib.request as u, urllib.error
sa = "/var/run/secrets/kubernetes.io/serviceaccount/"
url = "https://kubernetes.default.svc/api/v1/namespaces/first-watch/pods"
request = u.Request(url, headers={"Authorization": "Bearer " + open(sa + "token").read()})
try:
    print(u.urlopen(request, context=ssl.create_default_context(cafile=sa + "ca.crt")).status)
except urllib.error.HTTPError as e:
    print(e.code, e.reason)'
