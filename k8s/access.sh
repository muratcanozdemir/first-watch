# Give a second person access. A certificate stands in for the cloud's directory:
# either way the API server is handed a user name and a list of groups.
work=$(mktemp -d)
clean() {
	k delete rolebinding developers --ignore-not-found >/dev/null
	kubectl delete csr alice --ignore-not-found >/dev/null
}
trap 'clean; rm -rf "$work"' EXIT
trap 'exit 1' INT TERM
clean
alice() { kubectl --kubeconfig "$work/alice" -n first-watch "$@"; }
# try COMMAND...: say whether alice may, in the server's own words if not.
try() {
	if out=$(alice "$@" 2>&1); then
		echo "$*: allowed"
	else
		echo "$*: $(echo "$out" | sed -E 's/.*(Forbidden|Unauthorized).*/\1/;s/.*must be logged in.*/Unauthorized/' | tail -n 1)"
	fi
}
# Bindings take a moment to reach the authoriser.
until_may() {
	tries=0
	until [ "$(alice auth can-i list pods 2>/dev/null)" = "$1" ]; do
		tries=$((tries + 1)); [ "$tries" -lt 60 ] || { echo "can-i never answered $1" >&2; exit 1; }
		sleep 1
	done
}
# request NAME: a key and a certificate request for alice, in group developers.
request() {
	openssl req -new -newkey rsa:2048 -nodes -subj /O=developers/CN=alice \
		-keyout "$work/$1.key" -out "$work/$1.csr" 2>/dev/null
}
# kubeconfig NAME: the cluster's address, with NAME's certificate and key.
kubeconfig() {
	kubectl config view --raw --minify --flatten >"$work/$1"
	kubectl --kubeconfig "$work/$1" config set-credentials alice --embed-certs \
		--client-certificate "$work/$1.crt" --client-key "$work/$1.key" >/dev/null
	kubectl --kubeconfig "$work/$1" config set-context --current --user alice >/dev/null
}

echo '# who you are, and why you may do anything'
kubectl auth whoami -o jsonpath='{.status.userInfo.username} in {.status.userInfo.groups}{"\n"}'
kubectl get clusterrolebinding kubeadm:cluster-admins \
	-o jsonpath='{.subjects[0].kind} {.subjects[0].name} is bound to {.roleRef.name}{"\n"}'

request alice
apply <<YAML
apiVersion: certificates.k8s.io/v1
kind: CertificateSigningRequest
metadata: {name: alice}
spec:
  request: $(base64 <"$work/alice.csr" | tr -d '\n')
  signerName: kubernetes.io/kube-apiserver-client
  expirationSeconds: 3600
  usages: [client auth]
YAML
kubectl certificate approve alice >/dev/null
tries=0
until [ -n "$(kubectl get csr alice -o jsonpath='{.status.certificate}')" ]; do
	tries=$((tries + 1)); [ "$tries" -lt 60 ] || { echo 'no certificate' >&2; exit 1; }
	sleep 1
done
kubectl get csr alice -o jsonpath='{.status.certificate}' | base64 -d >"$work/alice.crt"
kubeconfig alice

echo
echo '# alice is known, and may do nothing'
alice auth whoami -o jsonpath='{.status.userInfo.username} in {.status.userInfo.groups}{"\n"}'
try get pods

echo
echo '# her group may view one namespace'
k create rolebinding developers --clusterrole=view --group=developers >/dev/null
until_may yes
try get pods
try get secrets
try delete pod -l app=app
try get pods --all-namespaces

echo
echo '# the binding is removed; her certificate still works'
k delete rolebinding developers >/dev/null
kubectl delete csr alice >/dev/null
until_may no
alice auth whoami -o jsonpath='{.status.userInfo.username} in {.status.userInfo.groups}{"\n"}'
try get pods

echo
echo '# the same names, signed by someone else'
request mallory
openssl x509 -req -in "$work/mallory.csr" -signkey "$work/mallory.key" -days 1 \
	-out "$work/mallory.crt" 2>/dev/null
kubeconfig mallory
cp "$work/mallory" "$work/alice"
try get pods
