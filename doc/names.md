# Names

**Question:** how many questions does one name cost, and who answers them?

A Pod's resolver does not know which names are inside the cluster. It has a list
of suffixes to try, and `ndots`: a name with fewer dots than that is tried with
each suffix before it is tried as it is.

## Build it

`make up V=names` makes a cluster whose CoreDNS logs every query and answers for
a made-up outside zone, `example`, so nothing here depends on the internet. It
also removes the nodes' own search domains:

```sh
{{#include ../ship/names.sh}}
```

## One lookup, several questions

```sh
{{#include ../k8s/names.sh}}
```

```text
{{#include ../k8s/out/names.txt}}
```

The short name was found at the first try. The outside name, with two dots, was
first asked for inside the cluster, three times, and each try cost two queries:
one for an IPv4 address and one for IPv6. A dot at the end says the name is
complete, and the list is not used.

With no CoreDNS the address still works and the name does not. An application
that reports "cannot connect" may have never got as far as connecting.

## Try it

A model of the resolver's search list. `node_domains` is how many search domains
the node adds; this lab removed them, and a cloud node has at least one.

```python,demo
from names import lookup, searches

name = "api.shop.example"
node_domains = 1    # 0..3
ndots = 5           # 1..6

node = [f"zone{n}.compute.internal" for n in range(1, node_domains + 1)]
exists = {"app.first-watch.svc.cluster.local", "api.shop.example"}
asked = lookup(name, exists, searches("first-watch", node), ndots)
print("\n".join(asked))
print(f"queries: {2 * len(asked)}")
```

Set `ndots = 2`: the outside name now costs two queries. Then change `name` to
`app.first-watch`, which has one dot and is still found. With `ndots = 1` it is
asked for outside first, and only then in the cluster.

## On the clouds

**Real** resolver and CoreDNS; **Imitated** outside zone. The caches on each node
are **Described**.

| | EKS | GKE | AKS |
|---|---|---|---|
| Cluster DNS | CoreDNS, two replicas to start with | kube-dns by default on Standard, or Cloud DNS | CoreDNS |
| More replicas | the add-on's autoscaling, if you turn it on | managed for you | managed for you |
| Cache on each node | not by default | NodeLocal DNSCache: on by default in Autopilot and in new enough Standard versions | LocalDNS: depends on the version and the node pool |
| Changing it | the add-on's configuration | the provider's settings | a `coredns-custom` ConfigMap; the main one is not yours |

On EKS, each network interface may send 1024 packets a second to the VPC's own
resolver, and that limit cannot be raised. CoreDNS forwards outside names there,
so queries that the search list multiplies count against it, on the nodes where
CoreDNS runs.

Sources: [CoreDNS on EKS](https://docs.aws.amazon.com/eks/latest/userguide/managing-coredns.html),
[CoreDNS autoscaling](https://docs.aws.amazon.com/eks/latest/userguide/coredns-autoscaling.html),
[VPC quotas](https://docs.aws.amazon.com/vpc/latest/userguide/amazon-vpc-limits.html),
[GKE service discovery](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/service-discovery),
[GKE NodeLocal DNSCache](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/nodelocal-dns-cache),
[AKS CoreDNS](https://learn.microsoft.com/en-us/azure/aks/coredns-custom),
[AKS LocalDNS](https://learn.microsoft.com/en-us/azure/aks/localdns-custom).

## Diagnosing

For a name that fails, or lookups that are slow:

1. Call the address instead. If that works, it is the name.
2. `kubectl exec $POD -- cat /etc/resolv.conf`: which suffixes, and what `ndots`?
3. Are CoreDNS's Pods ready? `kubectl -n kube-system get pods -l k8s-app=kube-dns`.
4. Does a [NetworkPolicy](policy.md) stop the Pod from reaching them?
5. For outside names only, look at what CoreDNS forwards to, and its log.

## Change one thing

Give the `client` Pod
`dnsConfig: {options: [{name: ndots, value: "2"}]}` in `names.sh`. Predict the
number of queries for `api.shop.example` and for `app.first-watch`.
