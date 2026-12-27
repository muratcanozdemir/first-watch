# metrics-server is what the autoscaler reads CPU use from. kind's kubelets have
# certificates that it cannot verify, hence the extra flag.
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/download/v0.9.2/components.yaml >/dev/null
kubectl -n kube-system patch deploy metrics-server --type=json \
	-p '[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]' >/dev/null
kubectl -n kube-system rollout status deploy/metrics-server --timeout=300s
