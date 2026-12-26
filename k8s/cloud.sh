# Sourced by the experiments on traffic: the stand-in for the cloud's controller,
# and a client outside the cluster.
# The proxies it starts outlive it, and a new one cannot take them over.
stop_cloud() {
	docker rm -f first-watch-cloud >/dev/null 2>&1 || true
	docker ps -aq --filter label=io.x-k8s.cloud-provider-kind.cluster=first-watch | xargs -r docker rm -f >/dev/null 2>&1 || true   # it may already be going
}
start_cloud() {
	stop_cloud
	docker run -d --name first-watch-cloud --network kind -v /var/run/docker.sock:/var/run/docker.sock \
		registry.k8s.io/cloud-provider-kind/cloud-controller-manager:v0.12.0 >/dev/null
}
# request URL [HOST]: print the status and the body.
request() {
	docker run --rm --network kind localhost:5001/first-watch-app:1 python3 -c '
import sys, urllib.request as u, urllib.error
r = u.Request(sys.argv[1], headers={"Host": sys.argv[2]} if sys.argv[2] else {})
try:
    a = u.urlopen(r, timeout=5); print(a.status, a.read().decode().strip())
except urllib.error.HTTPError as e:
    print(e.code)
' "$1" "${2:-}"
}
# Say whose address the Pod saw.
whose() {
	nodes=" $(kubectl get nodes -o jsonpath='{.items[*].status.addresses[?(@.type=="InternalIP")].address}') "
	proxies=" $(for c in $(docker ps -q --filter label=io.x-k8s.cloud-provider-kind.cluster=first-watch); do
		docker inspect -f '{{.NetworkSettings.Networks.kind.IPAddress}}' "$c"; done | tr '\n' ' ') "
	while read -r status address; do
		case "$proxies" in *" $address "*) echo "$status: the load balancer"; continue ;; esac
		case "$nodes" in *" $address "*) echo "$status: a node"; continue ;; esac
		case "$address" in 10.244.*) echo "$status: a node" ;; *) echo "$status: another address" ;; esac
	done
}
