# Make the second worker a small node: 600 MiB for Pods and 12 Pods, whatever
# the machine running kind has. It does that the way a provider does, by
# reserving the rest. A taint keeps everything else off it.
node=first-watch-worker2
kubectl wait --for=condition=Ready "node/$node" --timeout=180s >/dev/null
capacity=$(kubectl get node "$node" -o jsonpath='{.status.capacity.memory}')
docker exec "$node" cat /var/lib/kubelet/config.yaml |
	awk '/^[A-Za-z]/ {skip = /^(evictionHard|maxPods|systemReserved|evictionPressureTransitionPeriod):/} !skip' >"${TMPDIR:-/tmp}/kubelet.$$"
cat >>"${TMPDIR:-/tmp}/kubelet.$$" <<CONF
maxPods: 12
systemReserved: {memory: $((${capacity%Ki} - 700 * 1024))Ki}
evictionHard: {memory.available: 100Mi}
evictionPressureTransitionPeriod: 10s
CONF
docker exec -i "$node" cp /dev/stdin /var/lib/kubelet/config.yaml <"${TMPDIR:-/tmp}/kubelet.$$"
rm "${TMPDIR:-/tmp}/kubelet.$$"
docker exec "$node" systemctl restart kubelet
kubectl label node "$node" lab=small >/dev/null
kubectl taint node "$node" lab=small:NoSchedule >/dev/null
