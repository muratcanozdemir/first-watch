# Zone b is the node first-watch-worker2. Freeze it, as if its power had gone.
cleanup() {
	docker unpause first-watch-worker2 >/dev/null 2>&1 || true
	k delete deploy wide --ignore-not-found >/dev/null
	k delete pod client --ignore-not-found >/dev/null
	k delete svc wide --ignore-not-found >/dev/null
}
trap cleanup EXIT
trap 'exit 1' INT TERM
cleanup
kubectl wait node --all --for=condition=Ready --timeout=180s >/dev/null
. ./wide.sh
echo "before: $(ready) ready endpoints"
docker pause first-watch-worker2 >/dev/null
echo
echo '# at once'
echo "$(ready) ready endpoints"
ask 30 | sed 's/, .*//' | sort -u

kubectl wait node/first-watch-worker2 --for=condition=Ready=Unknown --timeout=180s >/dev/null
sleep 10
echo
echo '# once the node is marked unreachable'
echo "node Ready: $(kubectl get node first-watch-worker2 -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')"
echo "$(ready) ready endpoints"
ask 30 | sed 's/, .*//' | sort -u

sleep 40
echo
echo '# after the Pod has been evicted'
k get pods -l app=wide --no-headers | awk '{print $3}' | sort | uniq -c
k get events --field-selector reason=FailedScheduling --sort-by=.lastTimestamp \
	-o jsonpath='{range .items[*]}{.message}{"\n"}{end}' | tail -n 1 | sed 's/ preemption:.*//'
