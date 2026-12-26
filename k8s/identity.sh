# Two Pods, each with a service account token made for a cloud to read.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
k delete pod reader other --ignore-not-found >/dev/null
for name in reader other; do
	apply <<YAML
apiVersion: v1
kind: ServiceAccount
metadata: {name: $name}
---
apiVersion: v1
kind: Pod
metadata: {name: $name}
spec:
  serviceAccountName: $name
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
      - serviceAccountToken: {path: cloud, audience: sts.first-watch.example, expirationSeconds: 3600}
YAML
done
k wait pod/reader pod/other --for=condition=Ready --timeout=120s >/dev/null
token() { k exec "$1" -- cat "/var/run/$2"; }
# What a cloud is told once, when you set up trust: the issuer and its keys.
kubectl get --raw /openid/v1/jwks >"$work/jwks.json"
issuer=$(kubectl get --raw /.well-known/openid-configuration | python3 -c 'import json,sys; print(json.load(sys.stdin)["issuer"])')
# The trust policy: one audience, one service account.
sts() { python3 ../src/sts.py "$work/jwks.json" "$issuer" sts.first-watch.example system:serviceaccount:first-watch:reader; }

echo '# what the token says'
token reader tokens/cloud | python3 -c '
import base64, json, sys
body = sys.stdin.read().split(".")[1]
claims = json.loads(base64.urlsafe_b64decode(body + "=="))
for name in ("iss", "aud", "sub"):
    print(f"{name}: {claims[name]}")
print("lifetime: %d s" % (claims["exp"] - claims["iat"]))
print("bound to Pod:", claims["kubernetes.io"]["pod"]["name"])'
echo
echo '# what the exchange answers'
token reader tokens/cloud >"$work/reader"
echo "reader, its cloud token:     $(sts <"$work/reader")"
echo "other, its cloud token:      $(token other tokens/cloud | sts)"
echo "reader, its API token:       $(token reader secrets/kubernetes.io/serviceaccount/token | sts)"
forged=$(python3 -c '
import base64, sys
head, body, signature = open(sys.argv[1]).read().split(".")
claims = base64.urlsafe_b64decode(body + "==").replace(b":first-watch:reader", b":kube-system:reader")
print(head, base64.urlsafe_b64encode(claims).decode().rstrip("="), signature, sep=".")' "$work/reader")
echo "reader, with edited claims:  $(echo "$forged" | sts)"

# Ask the cluster itself about the same token.
review() {
	printf '{"apiVersion":"authentication.k8s.io/v1","kind":"TokenReview","spec":{"token":"%s","audiences":["sts.first-watch.example"]}}' "$(cat "$work/reader")" |
		kubectl create -f - -o jsonpath='{.status.authenticated}' | grep . || echo false
}
echo
echo '# the Pod is deleted; the same token is used again'
echo "cluster, before: authenticated=$(review)"
k delete pod reader >/dev/null
# The API server may remember its last answer for a short while.
sleep 15
echo "cluster, after:  authenticated=$(review)"
echo "exchange, after: $(sts <"$work/reader")"
k delete pod other >/dev/null
