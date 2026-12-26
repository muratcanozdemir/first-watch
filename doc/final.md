# Final watch

Four things are broken in one cluster. Find each cause from the cluster's own
evidence before you open its answer.

`make up V=final && make outputs V=final` breaks them and leaves them broken.

```text
{{#include ../k8s/out/final.txt}}
```

The script that does it gives everything away, so it is folded.

<details>
<summary>The script</summary>

```sh
{{#include ../k8s/final.sh}}
```

</details>

## Diagnosing

Start where each chapter did: events, then the object's status, then what the
node or the proxy says. `KUBECONFIG=$PWD/.kubeconfig kubectl -n first-watch`
reaches the cluster.

<details>
<summary>1. The shop</summary>

The Pods are ready, because nothing probes them. The Service sends to port 8000
and the app listens on 8080: `connection refused`. Compare `targetPort` with what
the container listens on. A readiness probe would have kept such Pods out of the
Service, or shown the fault at once.

</details>

<details>
<summary>2. The ledger</summary>

Its volume exists only in zone `a`, and the Pod insists on zone `b`. `kubectl
describe pod ledger` names the volume's node affinity
([chapter 6](storage.md)).

</details>

<details>
<summary>3. The report</summary>

There is no tag `2`. The event ends in `not found`, which is not what a refused
login says ([chapter 2](images.md)).

</details>

<details>
<summary>4. The caller</summary>

The token was made for `sts.first-watch.test`, and the exchange expects
`sts.first-watch.example` ([chapter 5](identity.md)). One word apart: compare the
strings, not your memory of them.

</details>

## On the clouds

**Mixed.** All four happen on a managed cluster in much the same way. What a
cloud adds is evidence from outside the cluster, which this book cannot
reproduce:

- the load balancer's view of which targets are healthy,
- an audit trail of calls to the cloud's own API, including refused ones,
- quota and capacity errors on the node group or pool,
- control plane logs, if you turned them on ([chapter 1](ship.md)).

Before you rely on any of them, find out which your cluster collects, for how
long, and whether you may read it.

## Change one thing

Fix the four faults, one at a time, with `kubectl`. Before each fix, predict
whether Kubernetes will let you change the object as it is, or make you replace
it. Check each with `kubectl`, not with `make outputs`, which breaks all four
again. For the caller, ask the exchange:

```sh
export KUBECONFIG=$PWD/.kubeconfig
kubectl get --raw /openid/v1/jwks >/tmp/jwks.json
kubectl -n first-watch exec caller -- cat /var/run/tokens/cloud |
  python3 src/sts.py /tmp/jwks.json https://kubernetes.default.svc.cluster.local \
    sts.first-watch.example system:serviceaccount:first-watch:default
```
