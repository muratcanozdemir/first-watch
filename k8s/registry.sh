# Sourced by the experiments on the private registry.
ref=localhost:5002/app:1
hosts=/etc/containerd/certs.d/localhost:5002/hosts.toml
worker() { docker exec -i first-watch-worker "$@"; }
password() { docker logs first-watch-private 2>&1 | grep -o ' password=[^ ]*' | tail -1 | cut -d= -f2; }
# Give the node's container runtime a password of its own, or take it away.
node_login() {
	{
		echo '[host."http://first-watch-private:5000"]'
		[ -z "$1" ] || printf '  [host."http://first-watch-private:5000".header]\n    Authorization = "Basic %s"\n' \
			"$(printf 'docker:%s' "$1" | base64 -w0)"
	} | worker cp /dev/stdin "$hosts"
}
publish() {
	cfg=$(mktemp -d)
	password | docker --config "$cfg" login localhost:5002 -u docker --password-stdin >/dev/null 2>&1
	# A new image each time: the kubelet remembers how it got each one before.
	echo 'FROM localhost:5001/first-watch-app:1' | docker build -q --label run="$(date +%s%N)" -t "$ref" - >/dev/null
	docker --config "$cfg" push -q "$ref" >/dev/null
	rm -rf "$cfg"
}
# pod NAME PULL_POLICY [EXTRA_SPEC]: start a Pod and say how the pull went.
pod() {
	k apply -f - >/dev/null <<YAML
apiVersion: v1
kind: Pod
metadata: {name: $1, labels: {uses: private}}
spec:
  terminationGracePeriodSeconds: 0
  ${3:-restartPolicy: Always}
  containers:
  - {name: c, image: $ref, imagePullPolicy: $2, command: [sleep, "3600"]}
YAML
	tries=0
	while :; do
		phase=$(k get pod "$1" -o jsonpath='{.status.phase}')
		why=$(k get events --field-selector "involvedObject.name=$1,reason=Failed" \
			-o jsonpath='{range .items[*]}{.message}{"\n"}{end}' | grep -m1 '^Failed to pull' || true)
		[ "$phase" != Running ] || { echo "$1: Running"; return; }
		[ -z "$why" ] || { echo "$1: refused: ${why##*: }"; return; }
		tries=$((tries + 1)); [ "$tries" -lt 90 ] || { echo "$1: neither running nor refused" >&2; exit 1; }
		sleep 1
	done
}
# Start from nothing: no Pods, no Secret, no image on the node, no node password.
k delete pod -l uses=private --ignore-not-found >/dev/null
k delete secret private --ignore-not-found >/dev/null
k delete events --all >/dev/null
node_login ''
worker crictl rmi "$ref" >/dev/null 2>&1 || true
publish
