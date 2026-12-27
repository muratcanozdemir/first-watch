# The same NetworkPolicy objects, on a cluster that does not enforce them and on
# one that does. Cilium's enforcement is switched off and then on.
enforcement() {
	kubectl -n kube-system patch cm cilium-config --type merge \
		-p "{\"data\":{\"enable-policy\":\"$1\"}}" >/dev/null
	kubectl -n kube-system rollout restart ds/cilium >/dev/null
	kubectl -n kube-system rollout status ds/cilium --timeout=300s >/dev/null
}
clean() {
	k delete networkpolicy --all >/dev/null
	k delete pod friend stranger --ignore-not-found --force --grace-period=0 >/dev/null 2>&1
}
trap 'clean; enforcement default' EXIT
trap 'exit 1' INT TERM
clean
for who in friend stranger; do
	k run "$who" --image=localhost:5001/first-watch-app:1 --labels=role="$who" \
		--command -- sleep 3600 >/dev/null
done
k wait pod/friend pod/stranger --for=condition=Ready --timeout=120s >/dev/null
ip=$(k get svc app -o jsonpath='{.spec.clusterIP}')
# call POD HOST: what comes back from the app.
call() {
	k exec "$1" -- python3 -c '
import socket, sys, urllib.request as u
try:
    u.urlopen("http://" + sys.argv[1], timeout=3).read()
    print("answered")
except OSError as e:
    reason = getattr(e, "reason", e)
    print("name not resolved" if isinstance(reason, socket.gaierror) else
          "timed out" if isinstance(reason, TimeoutError) else reason)
' "$2"
}
# expect POD HOST RESULT: rules take a moment, so ask until RESULT, then report.
expect() {
	tries=0
	until got=$(call "$1" "$2") && [ "$got" = "$3" ]; do
		tries=$((tries + 1)); [ "$tries" -lt 20 ] || break
		sleep 2
	done
	case $2 in app) how='by name' ;; *) how='by address' ;; esac
	echo "$1, $how: $got"
}

enforcement never
apply <<'YAML'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: nobody}
spec:
  podSelector: {matchLabels: {app: app}}
  policyTypes: [Ingress]
YAML
echo '# a policy that lets nobody reach the app, with enforcement off'
k get networkpolicy --no-headers | awk '{print "stored: " $1}'
sleep 5
expect stranger app answered

enforcement default
echo
echo '# the same policy, enforced'
expect stranger app 'timed out'
expect friend app 'timed out'

apply <<'YAML'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: friends}
spec:
  podSelector: {matchLabels: {app: app}}
  ingress:
  - from: [{podSelector: {matchLabels: {role: friend}}}]
    ports: [{port: 8080}]
YAML
echo
echo '# a second policy adds what friend may do'
expect friend app answered
expect stranger app 'timed out'

apply <<'YAML'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: friend-out}
spec:
  podSelector: {matchLabels: {role: friend}}
  policyTypes: [Egress]
  egress:
  - to: [{podSelector: {matchLabels: {app: app}}}]
    ports: [{port: 8080}]
YAML
echo
echo '# friend may now send to the app and nowhere else'
expect friend "$ip" answered
expect friend app 'name not resolved'

apply <<'YAML'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: friend-dns}
spec:
  podSelector: {matchLabels: {role: friend}}
  policyTypes: [Egress]
  egress:
  - to:
    - namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: kube-system}}
      podSelector: {matchLabels: {k8s-app: kube-dns}}
    ports: [{port: 53, protocol: UDP}, {port: 53, protocol: TCP}]
YAML
echo
echo '# and to the cluster DNS'
expect friend app answered
