# KWOK plays the kubelet for nodes that do not exist. The Cluster Autoscaler's
# kwok provider creates and deletes them.
for f in kwok.yaml stage-fast.yaml; do
	kubectl apply -f "https://github.com/kubernetes-sigs/kwok/releases/download/v0.8.0/$f" >/dev/null
done
kubectl -n kube-system rollout status deploy/kwok-controller --timeout=300s
# Fake nodes have no CSINode object, and the autoscaler gives up without one.
helm install ca cluster-autoscaler --repo https://kubernetes.github.io/autoscaler --version 9.61.0 \
	--namespace kube-system --set cloudProvider=kwok --set autoDiscovery.clusterName=first-watch \
	--set extraArgs.scale-down-unneeded-time=1m --set extraArgs.scale-down-delay-after-add=1m \
	--set extraArgs.enable-csi-node-aware-scheduling=false \
	--set fullnameOverride=autoscaler >/dev/null
# Replace the sample node groups that the chart brings.
kubectl -n kube-system delete cm kwok-provider-config kwok-provider-templates >/dev/null
kubectl -n kube-system apply -f ship/scaling-nodes.yaml >/dev/null
kubectl -n kube-system rollout restart deploy/autoscaler >/dev/null
kubectl -n kube-system rollout status deploy/autoscaler --timeout=300s
