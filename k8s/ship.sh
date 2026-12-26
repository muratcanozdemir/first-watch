echo '$ kubectl get nodes'
kubectl get nodes --no-headers -o custom-columns='NAME:.metadata.name,TAINT:.spec.taints[*].key'
echo
echo '$ ls /etc/kubernetes/manifests    # on the control-plane node'
node ls /etc/kubernetes/manifests
echo
echo '# Pods of the app on each node'
k get pods -l app=app --no-headers -o custom-columns=NODE:.spec.nodeName | sort
echo
echo '# one request through the Service'
k exec deploy/app -- python3 -c 'import urllib.request as u; print(u.urlopen("http://app").read().decode(), end="")' |
	sed -E 's/^app-[a-z0-9-]+ on first-watch-worker2?$/app-POD on a worker/'
