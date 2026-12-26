# Ask for more Pods than one node has addresses for.
echo '$ kubectl get node first-watch-worker -o jsonpath={.spec.podCIDR}'
kubectl get node first-watch-worker -o jsonpath='{.spec.podCIDR}{"\n"}'
k scale deploy/app --replicas=20 >/dev/null
sleep 45
echo
echo '# 20 replicas asked for, 45 s later'
k get pods -l app=app --no-headers | awk '{print $3}' | sort | uniq -c
echo
echo '# one of the Pods that did not start'
k get events --field-selector reason=FailedCreatePodSandBox -o jsonpath='{range .items[*]}{.message}{"\n"}{end}' |
	head -n 1 |
	sed -E 's/"[0-9a-f]{32,}"/"ID"/'
echo
echo '# addresses leased on the node, one file each'
docker exec first-watch-worker sh -c 'ls /run/cni-ipam-state/kindnet | grep -c "^[0-9]"'
echo
echo '# Service rules in iptables on the node, which kube-proxy writes'
[ "$(docker exec first-watch-worker sh -c 'iptables-save -t nat | grep -c KUBE-SVC')" != 0 ] && echo some || echo none
k scale deploy/app --replicas=2 >/dev/null
