# What is left to read after a Pod or its node has gone, without and with
# something that copies logs off the node as they are written.
frozen=
clean() {
	[ -z "$frozen" ] || docker unpause "$frozen" >/dev/null 2>&1 || true
	k delete daemonset shipper --ignore-not-found >/dev/null
	k delete svc store --ignore-not-found >/dev/null
	k delete pod store first second --ignore-not-found --force --grace-period=0 >/dev/null 2>&1
}
trap clean EXIT
trap 'exit 1' INT TERM
clean
apply <<'YAML'
# The store keeps the lines in memory, on a node that will not be lost.
apiVersion: v1
kind: Pod
metadata: {name: store, labels: {app: store}}
spec:
  terminationGracePeriodSeconds: 0
  nodeSelector: {node-role.kubernetes.io/control-plane: ""}
  tolerations: [{key: node-role.kubernetes.io/control-plane, operator: Exists}]
  containers:
  - name: c
    image: localhost:5001/first-watch-app:1
    command:
    - python3
    - -c
    - |
      from http.server import BaseHTTPRequestHandler, HTTPServer
      lines = []
      class Store(BaseHTTPRequestHandler):
          def do_POST(self):
              lines.append(self.rfile.read(int(self.headers["Content-Length"])))
              self.send_response(204); self.end_headers()
          def do_GET(self):
              self.send_response(200); self.end_headers()
              self.wfile.write(b"".join(lines))
          def log_message(self, *args): pass
      HTTPServer(("", 8080), Store).serve_forever()
---
apiVersion: v1
kind: Service
metadata: {name: store}
spec: {selector: {app: store}, ports: [{port: 80, targetPort: 8080}]}
---
# The shipper: one on each node, reading the log files the runtime writes there.
apiVersion: apps/v1
kind: DaemonSet
metadata: {name: shipper}
spec:
  selector: {matchLabels: {app: shipper}}
  template:
    metadata: {labels: {app: shipper}}
    spec:
      terminationGracePeriodSeconds: 0
      containers:
      - name: c
        image: localhost:5001/first-watch-app:1
        securityContext: {runAsUser: 0}
        volumeMounts: [{name: logs, mountPath: /var/log, readOnly: true}]
        command:
        - python3
        - -c
        - |
          import glob, os, time, urllib.request as u
          sent, started = {}, time.time()
          while True:
              for name in ("first", "second"):
                  for path in glob.glob(f"/var/log/containers/{name}_first-watch_*.log"):
                      try:
                          # A Pod of the same name, from an earlier run.
                          if os.path.getmtime(path) < started:
                              continue
                          with open(path, "rb") as log:
                              log.seek(sent.get(path, 0))
                              for line in log:
                                  # time, stream, flag, then what the program wrote
                                  text = line.split(b" ", 3)[3]
                                  u.urlopen("http://store", data=name.encode() + b": " + text, timeout=2)
                                  sent[path] = log.tell()
                      except OSError:
                          pass
              time.sleep(1)
      volumes: [{name: logs, hostPath: {path: /var/log}}]
YAML
k wait pod/store --for=condition=Ready --timeout=120s >/dev/null
k rollout status daemonset/shipper --timeout=120s >/dev/null
# talker NAME NODE: a Pod that reports one failure and then does nothing.
talker() {
	k run "$1" --image=localhost:5001/first-watch-app:1 \
		--overrides="{\"spec\":{\"nodeName\":\"$2\",\"terminationGracePeriodSeconds\":0}}" \
		--command -- sh -c 'echo "order 17 failed: disk full"; sleep 3600' >/dev/null
	k wait "pod/$1" --for=condition=Ready --timeout=120s >/dev/null
}
stored() { k exec store -- python3 -c 'import urllib.request as u; print(u.urlopen("http://localhost:8080").read().decode(), end="")'; }
until_stored() {
	tries=0
	until stored | grep -q "^$1: "; do
		tries=$((tries + 1)); [ "$tries" -lt 60 ] || { echo "$1 was never shipped" >&2; exit 1; }
		sleep 1
	done
}
events() { k get events --field-selector "involvedObject.name=$1" -o name | wc -l; }

talker first first-watch-worker
until_stored first
echo '# while the Pod exists'
k logs first
[ "$(events first)" -gt 0 ] && echo 'it has events'

echo
echo '# the Pod is deleted'
k delete pod first >/dev/null
k logs first 2>&1 | sed -E 's/.*NotFound.*/kubectl logs: NotFound/'

talker second first-watch-worker2
until_stored second
frozen=first-watch-worker2
docker pause "$frozen" >/dev/null
echo
echo '# the node of a second Pod is gone'
if k logs second --request-timeout=10s >/dev/null 2>&1; then
	echo 'kubectl logs: answered'
else
	echo 'kubectl logs: failed'
fi

echo
echo '# some minutes later'
tries=0
until [ "$(events first)" = 0 ]; do
	tries=$((tries + 1)); [ "$tries" -lt 60 ] || { echo 'the events never expired' >&2; exit 1; }
	sleep 5
done
echo "events of the first Pod: $(events first)"

echo
echo '# what was copied off the nodes'
stored
docker unpause "$frozen" >/dev/null
kubectl wait node "$frozen" --for=condition=Ready --timeout=180s >/dev/null
frozen=
