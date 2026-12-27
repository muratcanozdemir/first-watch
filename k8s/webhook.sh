# A webhook that must approve every new Pod, its own included, and what happens
# when nobody is there to answer.
dm() { kubectl -n doorman "$@"; }
work=$(mktemp -d)
clean() {
	kubectl delete validatingwebhookconfiguration doorman --ignore-not-found >/dev/null
	k delete pod -l lab=webhook --ignore-not-found --force --grace-period=0 >/dev/null 2>&1 || true
	kubectl delete namespace doorman --ignore-not-found >/dev/null
}
trap 'clean; rm -rf "$work"' EXIT
trap 'exit 1' INT TERM
clean
kubectl create namespace doorman >/dev/null
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=doorman \
	-addext subjectAltName=DNS:doorman.doorman.svc -keyout "$work/tls.key" -out "$work/tls.crt" 2>/dev/null
dm create secret tls doorman --cert="$work/tls.crt" --key="$work/tls.key" >/dev/null
dm apply -f - >/dev/null <<'YAML'
apiVersion: v1
kind: ConfigMap
metadata: {name: doorman}
data:
  doorman.py: |
    # Refuses a Pod labelled forbidden, and lets in every other.
    import json, ssl
    from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
    class Handler(BaseHTTPRequestHandler):
        def do_POST(self):
            review = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            request = review["request"]
            no = "forbidden" in request["object"]["metadata"].get("labels", {})
            review["response"] = {"uid": request["uid"], "allowed": not no,
                                  "status": {"message": "that label is not allowed"}}
            body = json.dumps(review).encode()
            self.send_response(200)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        def log_message(self, *args):
            pass
    server = ThreadingHTTPServer(("", 8443), Handler)
    tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    tls.load_cert_chain("/tls/tls.crt", "/tls/tls.key")
    server.socket = tls.wrap_socket(server.socket, server_side=True)
    server.serve_forever()
---
apiVersion: v1
kind: Service
metadata: {name: doorman}
spec:
  selector: {app: doorman}
  ports: [{port: 443, targetPort: 8443}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: doorman}
spec:
  replicas: 1
  selector: {matchLabels: {app: doorman}}
  template:
    metadata: {labels: {app: doorman}}
    spec:
      terminationGracePeriodSeconds: 0
      containers:
      - name: c
        image: localhost:5001/first-watch-app:1
        command: [python3, /code/doorman.py]
        readinessProbe: {tcpSocket: {port: 8443}}
        volumeMounts: [{name: code, mountPath: /code}, {name: tls, mountPath: /tls}]
      volumes:
      - {name: code, configMap: {name: doorman}}
      - {name: tls, secret: {secretName: doorman, defaultMode: 0444}}
YAML
dm rollout status deploy/doorman --timeout=180s >/dev/null
kubectl apply -f - >/dev/null <<YAML
apiVersion: admissionregistration.k8s.io/v1
kind: ValidatingWebhookConfiguration
metadata: {name: doorman}
webhooks:
- name: doorman.first-watch.example
  admissionReviewVersions: [v1]
  sideEffects: None
  failurePolicy: Fail
  timeoutSeconds: 5
  clientConfig:
    service: {namespace: doorman, name: doorman}
    caBundle: $(base64 -w0 "$work/tls.crt")
  namespaceSelector:
    matchExpressions:
    - {key: kubernetes.io/metadata.name, operator: In, values: [first-watch, doorman]}
  rules:
  - {apiGroups: [""], apiVersions: [v1], operations: [CREATE], resources: [pods]}
YAML
# try [LABEL]: ask for a Pod, and say what the API server answered.
try() {
	if said=$(k run visitor --image=localhost:5001/first-watch-app:1 --labels="lab=webhook${1:+,$1=yes}" \
		--command -- sleep 3600 2>&1); then
		echo "${1:-plain} Pod: created"
	elif echo "$said" | grep -q 'failed calling webhook'; then
		echo "${1:-plain} Pod: refused, failed calling webhook"
	else
		echo "${1:-plain} Pod: refused, ${said##*denied the request: }"
	fi
	k delete pod visitor --ignore-not-found --force --grace-period=0 >/dev/null 2>&1 || true
}
# The rules and the endpoints take a moment to reach the API server.
until_try() {
	tries=0
	until [ "$(try ${2:-})" = "$1" ]; do
		tries=$((tries + 1)); [ "$tries" -lt 30 ] || break
		sleep 2
	done
	try ${2:-}
}
ready() { got=$(dm get deploy doorman -o jsonpath='{.status.readyReplicas}'); echo "doorman: ${got:-0} ready"; }
# lose: the Pod is gone before its replacement is asked for, as when its node dies.
lose() {
	dm scale deploy/doorman --replicas=0 >/dev/null
	dm wait pod -l app=doorman --for=delete --timeout=60s >/dev/null
	until [ -z "$(dm get endpointslices -o jsonpath='{.items[*].endpoints[*].addresses[0]}')" ]; do sleep 1; done
	sleep 5
	dm scale deploy/doorman --replicas=1 >/dev/null
	sleep 20
	ready
}
policy() { kubectl patch validatingwebhookconfiguration doorman --type=json -p "$1" >/dev/null; }

echo '# the webhook answers'
until_try 'plain Pod: created'
until_try 'forbidden Pod: refused, that label is not allowed' forbidden

echo
echo '# its Pod is lost'
lose
until_try 'plain Pod: refused, failed calling webhook'
dm get events --field-selector reason=FailedCreate -o jsonpath='{.items[*].message}' |
	grep -q 'failed calling webhook' && echo 'its own replacement: failed calling webhook'

echo
echo '# failurePolicy: Ignore, and still nobody there'
dm scale deploy/doorman --replicas=0 >/dev/null
policy '[{"op":"replace","path":"/webhooks/0/failurePolicy","value":"Ignore"}]'
until_try 'forbidden Pod: created' forbidden

echo
echo '# Fail again, and leave its own namespace out'
policy '[{"op":"replace","path":"/webhooks/0/failurePolicy","value":"Fail"},
	{"op":"replace","path":"/webhooks/0/namespaceSelector/matchExpressions/0/values","value":["first-watch"]}]'
dm scale deploy/doorman --replicas=1 >/dev/null
dm rollout status deploy/doorman --timeout=120s >/dev/null
ready
until_try 'forbidden Pod: refused, that label is not allowed' forbidden
lose
