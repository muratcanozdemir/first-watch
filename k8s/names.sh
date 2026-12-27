# What one lookup costs in DNS queries, and what happens with no DNS at all.
dns() { kubectl -n kube-system "$@"; }
clean() {
	k delete pod client --ignore-not-found --force --grace-period=0 >/dev/null 2>&1
}
restore() {
	clean
	dns scale deploy/coredns --replicas=2 >/dev/null
	dns rollout status deploy/coredns --timeout=180s >/dev/null
}
trap restore EXIT
trap 'exit 1' INT TERM
clean
client() {
	apply <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: client}
spec:
  terminationGracePeriodSeconds: 0
  containers:
  - {name: c, image: "localhost:5001/first-watch-app:1", command: [sleep, "3600"]}
YAML
	k wait pod/client --for=condition=Ready --timeout=120s >/dev/null
}
# resolve NAME: look it up as any program would.
resolve() {
	k exec client -- python3 -c '
import socket, sys
try:
    socket.getaddrinfo(sys.argv[1], 80)
    print("resolved")
except socket.gaierror as e:
    print(e.strerror)
' "$1"
}
# The queries that CoreDNS has logged for the client, as "TYPE name answer".
logged() {
	ip=$(k get pod client -o jsonpath='{.status.podIP}')
	dns logs -l k8s-app=kube-dns --tail=-1 |
		sed -n "s/^\[INFO\] $ip:[0-9]* - [0-9]* \"\([A-Z]*\) IN \([^ ]*\)\. .*\" \([A-Z]*\) .*/\1 \2 \3/p"
}
# asked NAME: resolve it and show what that made CoreDNS answer.
asked() {
	before=$(logged | wc -l)
	echo "# $1: $(resolve "$1")"
	sleep 3
	# The two queries of a pair can arrive in either order.
	logged | tail -n +$((before + 1)) | awk '{names[$2] = names[$2] " " $1 "=" $3; if (!($2 in seen)) {order[++n] = $2; seen[$2] = 1}}
		END {for (i = 1; i <= n; i++) {split(substr(names[order[i]], 2), q, " "); if (q[1] > q[2]) {t = q[1]; q[1] = q[2]; q[2] = t}; printf "  %-48s %s %s\n", order[i], q[1], q[2]}; }'
	echo "  queries: $(($(logged | wc -l) - before))"
}

# One replica, so that the log is in the order the queries came.
dns scale deploy/coredns --replicas=1 >/dev/null
dns rollout status deploy/coredns --timeout=180s >/dev/null
tries=0
while [ "$(dns get pods -l k8s-app=kube-dns -o name | wc -l)" != 1 ]; do
	tries=$((tries + 1)); [ "$tries" -lt 90 ] || exit 1
	sleep 1
done
client
echo "# the client's /etc/resolv.conf, without the server's address"
k exec client -- grep -v '^nameserver' /etc/resolv.conf
echo
for name in app app.first-watch api.shop.example api.shop.example.; do
	asked "$name"
	echo
done

ip=$(k get svc app -o jsonpath='{.spec.clusterIP}')
dns scale deploy/coredns --replicas=0 >/dev/null
dns wait pod -l k8s-app=kube-dns --for=delete --timeout=120s >/dev/null
echo '# CoreDNS has no Pods'
echo "by name: $(resolve app)"
k exec client -- python3 -c 'import sys, urllib.request as u; u.urlopen("http://" + sys.argv[1], timeout=3); print("by address: answered")' "$ip"
