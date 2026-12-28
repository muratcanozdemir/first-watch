# A server outside the cluster, what it sees of its callers, and a node that is
# given only ten ports to reach it with.
out=first-watch-outside
worker=first-watch-worker
nat() { docker exec "$worker" iptables -t nat "$1" POSTROUTING -p tcp -d "$server" -j MASQUERADE --to-ports 20000-20009; }
server=
clean() {
	[ -z "$server" ] || while nat -D 2>/dev/null; do :; done
	docker rm -f "$out" >/dev/null 2>&1 || true
	k delete pod -l lab=egress --ignore-not-found --force --grace-period=0 >/dev/null 2>&1
}
trap clean EXIT
trap 'exit 1' INT TERM
clean
docker run -d --name "$out" --network kind localhost:5001/first-watch-app:1 python3 -c '
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"  # so that a connection can be used again
    def do_GET(self):
        body = self.client_address[0].encode()
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def log_message(self, *a): pass
for port in range(8080, 8084):
    threading.Thread(target=ThreadingHTTPServer(("", port), H).serve_forever).start()
' >/dev/null
server=$(docker inspect -f '{{.NetworkSettings.Networks.kind.IPAddress}}' "$out")
for n in 1:$worker 2:${worker}2; do
	apply <<YAML
apiVersion: v1
kind: Pod
metadata: {name: client-${n%:*}, labels: {lab: egress}}
spec:
  nodeName: ${n#*:}
  terminationGracePeriodSeconds: 0
  containers:
  - {name: c, image: "localhost:5001/first-watch-app:1", command: [sleep, "3600"]}
YAML
done
k wait pod -l lab=egress --for=condition=Ready --timeout=120s >/dev/null

# seen POD: whose address does the server see?
seen() {
	got=$(k exec "$1" -- python3 -c 'import sys, urllib.request as u; print(u.urlopen(sys.argv[1], timeout=3).read().decode())' "http://$server:8080")
	node=$(k get pod "$1" -o jsonpath='{.spec.nodeName}')
	if [ "$got" = "$(k get pod "$1" -o jsonpath='{.status.podIP}')" ]; then
		echo "$1: the server saw the Pod's address"
	elif [ "$got" = "$(k get node "$node" -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}')" ]; then
		echo "$1: the server saw the address of $node"
	else
		echo "$1: the server saw $got"
	fi
}
# connect HOW PORT[,PORT]: 30 requests from client-1, to each port in turn. HOW is held (30 connections, all
# left open), closed (30, one after another) or reused (one connection). A closed
# connection's port may not be free at once, so those wait long enough to retry.
connect() {
	k exec client-1 -- python3 -c '
import http.client, sys
how, host, ports = sys.argv[1], sys.argv[2], sys.argv[3].split(",")
answered, held, one = 0, [], None
wait = 5 if how == "closed" else 1
for i in range(30):
    c = one or http.client.HTTPConnection(host, int(ports[i % len(ports)]), timeout=wait)
    try:
        c.request("GET", "/")
        c.getresponse().read()
        answered += 1
    except OSError:
        c.close()
    if how == "held":
        held.append(c)
    elif how == "closed":
        c.close()
    else:
        one = c
print(f"{answered} of 30 answered")
' "$1" "$server" "$2"
}

echo '# one server, called from two nodes'
seen client-1
seen client-2
echo
nat -I
echo "# $worker now has 10 ports for this server"
echo "30 connections, held open:        $(connect held 8080)"
echo "30 connections, one at a time:    $(connect closed 8081)"
echo "30 requests on one connection:    $(connect reused 8082)"
echo
echo '# the other node has its own ports'
seen client-2
