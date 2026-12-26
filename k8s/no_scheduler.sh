# The kubelet runs whatever is in its manifest directory. Take the scheduler's
# file out, ask for one more replica, then put the file back.
restore() { node sh -c '[ ! -f /root/kube-scheduler.yaml ] || mv /root/kube-scheduler.yaml /etc/kubernetes/manifests/'; }
trap restore EXIT
trap 'exit 1' INT TERM
node mv /etc/kubernetes/manifests/kube-scheduler.yaml /root/
tries=0
while [ -n "$(node crictl ps -q --name kube-scheduler)" ]; do
	tries=$((tries + 1)); [ "$tries" -lt 60 ] || { echo 'the scheduler did not stop' >&2; exit 1; }
	sleep 1
done
k scale deploy/app --replicas=3 >/dev/null
sleep 20
pod=$(k get pods -l app=app --field-selector status.phase=Pending -o name)
[ -n "$pod" ] || { echo 'no Pending Pod' >&2; exit 1; }
echo '# the new Pod, 20 s later'
k get "$pod" -o jsonpath='phase={.status.phase}{"\n"}node={.spec.nodeName}{"\n"}'
echo "events=$(k get events --field-selector "involvedObject.name=${pod#pod/}" -o name | wc -l)"
renewed=$(kubectl -n kube-system get lease kube-scheduler -o jsonpath='{.spec.renewTime}')
[ $(($(date +%s) - $(date -d "$renewed" +%s))) -ge 15 ] && age='15 s or more' || age='under 15 s'
echo "scheduler lease last renewed: $age ago"
restore
k rollout status deploy/app --timeout=180s >/dev/null
echo
echo '# the file put back'
k get deploy app -o jsonpath='ready={.status.readyReplicas} of {.spec.replicas}{"\n"}'
k scale deploy/app --replicas=2 >/dev/null
