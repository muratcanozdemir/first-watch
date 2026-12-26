# The same request on the same range, with Cilium handing out the addresses.
k scale deploy/app --replicas=20 >/dev/null
sleep 45
echo '# 20 replicas asked for, 45 s later'
k get pods -l app=app --no-headers | awk '{print $3}' | sort | uniq -c
echo
echo '# one of the Pods that did not start'
k get events --field-selector reason=FailedCreatePodSandBox -o jsonpath='{.items[0].message}{"\n"}' |
	sed -E 's/"[0-9a-f]{32,}"/"ID"/'
echo
echo '# who holds the addresses, from the agent on that node'
agent=$(kubectl -n kube-system get pods -l k8s-app=cilium --field-selector spec.nodeName=first-watch-worker -o name)
kubectl -n kube-system exec "$agent" -c cilium-agent -- cilium-dbg status --all-addresses |
	sed -nE 's/^ +10\.[0-9.]+ \((.*)\)$/\1/p' | sed -E 's|^first-watch/app-.*|a Pod of the app|' | sort | uniq -c
echo
echo '# Service rules in iptables on the node, which kube-proxy writes'
[ "$(docker exec first-watch-worker sh -c 'iptables-save -t nat | grep -c KUBE-SVC')" != 0 ] && echo some || echo none
k scale deploy/app --replicas=2 >/dev/null
