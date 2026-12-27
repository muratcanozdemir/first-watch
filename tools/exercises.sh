#!/bin/sh
# Make each chapter's "Change one thing" and check what comes of it.
# Usage: tools/exercises.sh VARIANT, on a fresh cluster for that variant (make
# exercise does this). The functions are named after the chapters.
set -eu
cd "$(dirname "$0")/.."
: "${KUBECONFIG:?run this through make exercise}"
work=$(mktemp -d)
trap 'rm -rf "$work" k8s/_exercise*.sh' EXIT
trap 'exit 1' INT TERM
k() { kubectl -n first-watch "$@"; }

# change NAME SED...: a copy of k8s/NAME.sh with the edit, as k8s/_exercise.sh.
change() {
	from=k8s/$1.sh
	shift
	sed "$@" "$from" >k8s/_exercise.sh
	! cmp -s "$from" k8s/_exercise.sh || { echo "the edit to $from changed nothing" >&2; exit 1; }
}
# run: the edited experiment. It may stop half way, which some answers expect.
run() {
	sh k8s/run.sh _exercise >"$work/out" 2>&1 || true
	cat "$work/out"
}
# expect LINE: the output has exactly this line.
expect() { grep -qxF -- "$1" "$work/out" || { echo "expected the line: $1" >&2; exit 1; }; }

ship() {
	change no_scheduler 's/kube-scheduler\.yaml/kube-controller-manager.yaml/g; s/--name kube-scheduler/--name kube-controller-manager/'
	run
	expect 'no Pending Pod' # there is no new Pod at all
}
images() {
	change images_secret "s/^pod cached IfNotPresent\$/pod cached IfNotPresent 'imagePullSecrets: [{name: private}]'/"
	run
	expect 'cached: Running'
}
pod_addresses() {
	# The range is set when the cluster is made, so make it again.
	make down >/dev/null 2>&1
	sed 's/value: "28"/value: "27"/' ship/addresses.yaml >"$work/kind.yaml"
	CONFIG=$work/kind.yaml sh ship/up.sh addresses >/dev/null
	cp k8s/addresses.sh k8s/_exercise.sh # the same experiment, on the new cluster
	run
	expect '     20 Running'
}
traffic() {
	change load_balancer 's/^for policy in Cluster Local; do$/k scale deploy\/app --replicas=1 >\/dev\/null\nk rollout status deploy\/app >\/dev\/null\nsleep 10\n&/'
	run
	expect '      2 node with 0 Pod(s) of the app: 503'
	expect '      1 node with 1 Pod(s) of the app: 200'
}
identity() {
	change identity '/^sts() /s/first-watch:reader/first-watch:other/'
	run
	expect 'reader, its cloud token:     refused: subject'
	expect 'other, its cloud token:      granted'
	expect 'reader, its API token:       refused: audience'
	expect 'reader, with edited claims:  refused: bad signature'
}
storage() {
	# With both zones allowed the Pod could start in either, so zone b is kept
	# closed until the last move. That way it gets there after writing in zone a.
	change storage -e 's/values: \[a\]/values: [a, b]/' \
		-e 's/^docker exec first-watch-worker sh -c .rm -f \/mnt\/disk\/log.$/&\nkubectl cordon -l topology.kubernetes.io\/zone=b >\/dev\/null/' \
		-e 's/^# Now no node of zone a will take it\.$/kubectl uncordon -l topology.kubernetes.io\/zone=b >\/dev\/null\n&/'
	echo 'k rollout status deploy/keeper --timeout=120s >/dev/null
echo "now in zone $(zone_of "$(where)"): $(k exec deploy/keeper -- sh -c "wc -l </data/log") start(s) recorded"' >>k8s/_exercise.sh
	run
	expect 'starts recorded on the disk: 2'
	expect 'now in zone b: 1 start(s) recorded' # its own: the data is not there
}
scaling() {
	change scaling \
		-e 's/^    metadata: {labels: {app: burst}}$/    metadata: {labels: {app: burst}, annotations: {cluster-autoscaler.kubernetes.io\/safe-to-evict: "false"}}/' \
		-e 's/--replicas=0 >\/dev\/null$/--replicas=1 >\/dev\/null/' \
		-e '/^echo .# no replicas/,$ { s/^until_state 0 0 0$/until_state 1 1 0; sleep 90/; /^k delete deploy burst/d }'
	run
	expect 'fake nodes: 1, running: 1, pending: 0'
}
zones() {
	sed 's/labelSelector: {matchLabels: {app: wide}}}$/nodeTaintsPolicy: Honor, labelSelector: {matchLabels: {app: wide}}}/' \
		k8s/wide.sh >k8s/_exercise_wide.sh
	change lose_zone 's/^\. \.\/wide\.sh$/. .\/_exercise_wide.sh/'
	run
	expect '      3 Running'
}
upgrades() {
	k scale deploy/app --replicas=1 >/dev/null
	k create pdb app --selector=app=app --min-available=1 >/dev/null
	tries=0
	while [ "$(k get pods -l app=app -o name | wc -l)" != 1 ]; do
		tries=$((tries + 1)); [ "$tries" -lt 90 ] || exit 1
		sleep 1
	done
	node=$(k get pods -l app=app -o jsonpath='{.items[0].spec.nodeName}')
	kubectl drain "$node" --ignore-daemonsets --timeout=30s >"$work/out" 2>&1 && { echo 'the drain went through' >&2; exit 1; }
	grep -q 'Cannot evict pod' "$work/out"
}
final() {
	sh k8s/run.sh final >/dev/null
	k patch svc shop -p '{"spec":{"ports":[{"port":80,"targetPort":8080}]}}'
	# A Pod's node selector and volumes cannot be changed, so these two are replaced.
	k get pod ledger -o json | python3 -c 'import json,sys; p=json.load(sys.stdin); p["spec"]["nodeSelector"]={"topology.kubernetes.io/zone":"a"}; p.pop("status"); p["spec"].pop("nodeName",None); p["metadata"]={"name":"ledger"}; json.dump(p,sys.stdout)' >"$work/ledger.json"
	k replace --force -f "$work/ledger.json"
	k set image pod/report c=localhost:5001/first-watch-app:1
	k get pod caller -o json | python3 -c 'import json,sys; p=json.load(sys.stdin); v=next(v for v in p["spec"]["volumes"] if v["name"]=="token"); v["projected"]["sources"][0]["serviceAccountToken"]["audience"]="sts.first-watch.example"; p.pop("status"); p["spec"].pop("nodeName",None); p["metadata"]={"name":"caller"}; json.dump(p,sys.stdout)' >"$work/caller.json"
	k replace --force -f "$work/caller.json"
	k scale deploy/billing --replicas=2
	k patch deploy search --type=json -p '[{"op":"add","path":"/spec/template/spec/topologySpreadConstraints/0/nodeTaintsPolicy","value":"Honor"}]'
	k label pod till app=checkout --overwrite
	k patch rolebinding auditor --type=json -p '[{"op":"replace","path":"/subjects/0/namespace","value":"first-watch"}]'
	k wait pod/ledger pod/report pod/caller --for=condition=Ready --timeout=180s
	for d in shop billing search stock; do k rollout status "deploy/$d" --timeout=180s; done
	sleep 10
	k exec caller -- python3 -c 'import urllib.request as u; u.urlopen("http://shop", timeout=3)'
	k exec till -- python3 -c 'import urllib.request as u; u.urlopen("http://stock", timeout=3)'
	[ "$(k auth can-i list pods --as=system:serviceaccount:first-watch:auditor)" = yes ]
	node=$(k get pods -l app=billing -o jsonpath='{.items[0].spec.nodeName}')
	kubectl drain "$node" --ignore-daemonsets --pod-selector=app=billing --timeout=60s
	kubectl uncordon "$node"
	kubectl get --raw /openid/v1/jwks >"$work/jwks.json"
	k exec caller -- cat /var/run/tokens/cloud |
		python3 src/sts.py "$work/jwks.json" https://kubernetes.default.svc.cluster.local \
			sts.first-watch.example system:serviceaccount:first-watch:default >"$work/out"
	expect granted
}
access() {
	change access 's/--clusterrole=view/--clusterrole=edit/'
	run
	expect 'get secrets: allowed'
	expect 'delete pod -l app=app: allowed'
	expect 'get pods --all-namespaces: Forbidden'
}
preemption() {
	change preemption 's/^      terminationGracePeriodSeconds: 60$/&\n      nodeSelector: {kubernetes.io\/hostname: first-watch-worker}/; s/^k delete pdb job >\/dev\/null$/exit 0/'
	run
	expect 'healthy: 0 of the 2 wanted'
}
policy() {
	change policy '/matchLabels: {role: friend}}}\]$/{n;s/8080/80/}'
	run
	expect 'friend, by address: timed out'
}
evidence() {
	change evidence \
		-e 's/sleep 3600. >\/dev\/null$/exit 1'"'"' >\/dev\/null/' \
		-e 's/--command -- sh -c/--restart=Never --command -- sh -c/' \
		-e 's/k wait "pod\/\$1" --for=condition=Ready/k wait "pod\/$1" --for=jsonpath="{.status.phase}"=Failed/'
	run
	expect 'order 17 failed: disk full' # still readable while the Pod exists
}
names() {
	change names 's/^  terminationGracePeriodSeconds: 0$/&\n  dnsConfig: {options: [{name: ndots, value: "2"}]}/'
	run
	expect '# api.shop.example: resolved'
	grep -A2 -xF '# api.shop.example: resolved' "$work/out" | grep -qxF '  queries: 2'
	grep -A3 -xF '# app.first-watch: resolved' "$work/out" | grep -qxF '  queries: 4'
}
more_pods() {
	change hpa -e 's/averageUtilization: 50/averageUtilization: 70/' -e 's/^until_replicas 4$/until_replicas 3/'
	run
	expect 'replicas: 3'
}
egress() {
	change egress 's/connect held 8080)/connect held 8080,8083)/'
	run
	expect '30 connections, held open:        20 of 30 answered'
}
node_reserve() {
	change reserve 's/requests: {memory: 50Mi}/requests: {memory: 360Mi}/'
	run
	expect 'quiet: Evicted'
	expect 'greedy: Running'
}
webhooks() {
	change webhook 's/values: \[first-watch, doorman\]/values: [first-watch]/'
	run
	# Its Pod comes back, and new Pods are approved again.
	grep -A2 -xF '# its Pod is lost' "$work/out" | grep -qxF 'doorman: 1 ready'
	grep -A2 -xF '# its Pod is lost' "$work/out" | grep -qxF 'plain Pod: created'
}

case $1 in
addresses) pod_addresses ;;
cilium) echo 'no exercise of its own' ;;
hpa) more_pods ;;
reserve) node_reserve ;;
webhook) webhooks ;;
*) "$1" ;;
esac
echo "exercise $1: as the chapter says"
