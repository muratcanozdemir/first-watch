. ./cloud.sh
start_cloud
k delete gateway,httproute --all --ignore-not-found >/dev/null 2>&1 || true
kubectl wait gatewayclass/cloud-provider-kind --for=condition=Accepted --timeout=180s >/dev/null
apply <<'YAML'
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata: {name: door}
spec:
  gatewayClassName: cloud-provider-kind
  listeners: [{name: http, port: 80, protocol: HTTP}]
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata: {name: app}
spec:
  parentRefs: [{name: door}]
  hostnames: [app.example]
  rules:
  - backendRefs: [{name: app, port: 80}]
YAML
k wait gateway/door --for=condition=Programmed --timeout=180s >/dev/null
ip=$(k get gateway door -o jsonpath='{.status.addresses[0].value}')
sleep 10
conditions() { k get httproute app -o jsonpath='{range .status.parents[0].conditions[*]}{.type}={.status} {.reason}{"\n"}{end}' | sort; }
ask() { echo "Host $1: $(request "http://$ip/client" "$1" | cut -d' ' -f1)"; }
conditions
ask app.example
ask other.example
echo
echo '# the route now names a Service that does not exist'
k patch httproute app --type=json -p '[{"op":"replace","path":"/spec/rules/0/backendRefs/0/name","value":"nope"}]' >/dev/null
sleep 10
conditions
ask app.example
k delete httproute app >/dev/null
k delete gateway door >/dev/null
stop_cloud
