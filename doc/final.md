# Final watch

Eight things are broken in one cluster. Find each cause from the cluster's own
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
([chapter 8](storage.md)).

</details>

<details>
<summary>3. The report</summary>

There is no tag `2`. The event ends in `not found`, which is not what a refused
login says ([chapter 2](images.md)).

</details>

<details>
<summary>4. The caller</summary>

The token was made for `sts.first-watch.test`, and the exchange expects
`sts.first-watch.example` ([chapter 7](identity.md)). One word apart: compare the
strings, not your memory of them.

</details>

<details>
<summary>5. The node</summary>

`billing` has one replica and a budget that wants one, so no eviction is ever
allowed. `kubectl get pdb` shows `ALLOWED DISRUPTIONS` 0
([chapter 13](upgrades.md)). More replicas, or a budget with room.

</details>

<details>
<summary>6. Search</summary>

The spread rule counts the control plane as a place a Pod could go, although its
taint keeps every one of these Pods off it. With none there, no worker may take a
second. `nodeTaintsPolicy: Honor` leaves it out of the count
([chapter 12](zones.md)).

</details>

<details>
<summary>7. The till</summary>

The policy on `stock` lets in Pods labelled `app=checkout`, and the till is
`app=till`. A time-out, not a refusal, is the sign
([chapter 16](policy.md)).

</details>

<details>
<summary>8. The auditor</summary>

The RoleBinding names the service account `auditor` in the namespace `default`.
The Pod's is in `first-watch`. `kubectl auth can-i list pods
--as=system:serviceaccount:first-watch:auditor -n first-watch` says `no`
([chapter 14](access.md)).

</details>

## On the clouds

**Mixed.** All eight can happen on a managed cluster in much the same way,
though the till's time-out needs network policy to be enforced
([chapter 16](policy.md)). What a cloud adds is evidence from outside the
cluster, which this book cannot reproduce:

- the load balancer's view of which targets are healthy,
- an audit trail of calls to the cloud's own API, including refused ones,
- quota and capacity errors on the node group or pool,
- control plane logs, if you turned them on ([chapter 1](ship.md)).

Before you rely on any of them, find out which your cluster collects, for how
long, and whether you may read it.

## Change one thing

Fix the eight faults, one at a time, with `kubectl`. Before each fix, predict
whether Kubernetes will let you change the object as it is, or make you replace
it. Check each with `kubectl`, not with `make outputs`, which breaks all of them
again. For the caller, ask the exchange:

```sh
export KUBECONFIG=$PWD/.kubeconfig
kubectl get --raw /openid/v1/jwks >/tmp/jwks.json
kubectl -n first-watch exec caller -- cat /var/run/tokens/cloud |
  python3 src/sts.py /tmp/jwks.json https://kubernetes.default.svc.cluster.local \
    sts.first-watch.example system:serviceaccount:first-watch:default
```
