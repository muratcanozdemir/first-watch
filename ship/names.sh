# A node passes its own search domains on to its Pods, and what they are depends
# on the machine running kind. Remove them, so that everyone sees the same names.
for node in $(kind get nodes --name first-watch); do
	docker exec "$node" sh -c 'grep -v "^search" /etc/resolv.conf >/tmp/resolv; cat /tmp/resolv >/etc/resolv.conf'
done
# CoreDNS logs every query, and answers for a made-up outside zone, "example",
# so that no experiment depends on the internet.
corefile=$(kubectl -n kube-system get cm coredns -o jsonpath='{.data.Corefile}')
printf '%s\n' "$corefile" | sed 's/^\( *\)errors$/&\n\1log/' >"${TMPDIR:-/tmp}/Corefile.$$"
cat >>"${TMPDIR:-/tmp}/Corefile.$$" <<'ZONE'
example:53 {
    log
    template IN A api.shop.example {
        answer "{{ .Name }} 60 IN A 192.0.2.10"
    }
    template IN AAAA api.shop.example {
        rcode NOERROR
    }
    template ANY ANY {
        rcode NXDOMAIN
    }
}
ZONE
kubectl -n kube-system create cm coredns --from-file=Corefile="${TMPDIR:-/tmp}/Corefile.$$" \
	--dry-run=client -o yaml | kubectl -n kube-system apply -f - >/dev/null 2>&1
rm "${TMPDIR:-/tmp}/Corefile.$$"
kubectl -n kube-system rollout restart deploy/coredns >/dev/null
kubectl -n kube-system rollout status deploy/coredns --timeout=300s
