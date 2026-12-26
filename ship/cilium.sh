# Cilium in place of kind's own plugin and of kube-proxy. It takes each node's
# range from the Node object, as kindnet does.
helm install cilium cilium --repo https://helm.cilium.io/ --version 1.20.6 --namespace kube-system \
	--set ipam.mode=kubernetes --set operator.replicas=1 --set kubeProxyReplacement=true \
	--set k8sServiceHost=first-watch-control-plane --set k8sServicePort=6443 >/dev/null
kubectl -n kube-system rollout status ds/cilium --timeout=600s
kubectl wait --for=condition=Ready nodes --all --timeout=180s
# While only one node was ready, system Pods may have landed on the worker. Move
# them, so that the worker's addresses are the app's and the network plugin's.
for d in kube-system/coredns local-path-storage/local-path-provisioner; do
	kubectl -n "${d%/*}" patch deploy "${d#*/}" -p \
		'{"spec":{"template":{"spec":{"nodeSelector":{"node-role.kubernetes.io/control-plane":""}}}}}'
	kubectl -n "${d%/*}" rollout status deploy "${d#*/}" --timeout=180s
done
