# Who may talk to whom

**Question:** you applied a NetworkPolicy; is anything enforcing it?

A NetworkPolicy is a request, like a `LoadBalancer` Service
([chapter 4](traffic.md)). The network plugin has to act on it. The API server
stores it either way.

## Build it

`make up V=policy` makes a cluster with Cilium, whose enforcement can be switched
off. `make outputs V=policy` runs this:

```sh
{{#include ../k8s/policy.sh}}
```

```text
{{#include ../k8s/out/policy.txt}}
```

With enforcement off, the strictest policy there is does nothing, and nothing
says so: no event, no status, no warning from `kubectl apply`.

Policies only add. Before any policy selects a Pod, everything may reach it. Once
one does, only what some policy allows gets through, so a second policy widens
the first and cannot narrow it. Ingress and egress are separate: a rule about
who may call a Pod says nothing about where that Pod may call.

Denying egress takes the DNS with it. The address still works and the name does
not, which looks like a DNS fault and is not one. A packet refused by a policy is
dropped, so the caller sees a time-out and not "connection refused".

## On the clouds

**Real** policies and enforcement by Cilium; **Imitated** switch. A cloud turns
enforcement on in its own way, not by editing Cilium's configuration.

| | EKS | GKE | AKS |
|---|---|---|---|
| Enforced | after you set `enableNetworkPolicy` on the VPC CNI add-on | with Dataplane V2; otherwise after you enable it, which recreates the nodes | by the engine you choose for the cluster |
| Engine | the VPC CNI's own agent | Cilium with Dataplane V2, otherwise Calico | Cilium or Calico; Azure's own manager is being retired |
| Worth knowing | applies to Linux EC2 nodes, not Fargate or Windows | with Dataplane V2, egress rules may need to allow `169.254.169.254` for the metadata server | retirement of Azure Network Policy Manager on Linux: 30 September 2028 |

So the same manifest can protect one cluster and do nothing on the next. Test a
policy by making a call that should fail.

Sources: [EKS network policies](https://docs.aws.amazon.com/eks/latest/userguide/cni-network-policy.html),
[turning them on in EKS](https://docs.aws.amazon.com/eks/latest/userguide/cni-network-policy-configure.html),
[GKE network policy](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/network-policy),
[AKS network policies](https://learn.microsoft.com/en-us/azure/aks/use-network-policies),
[NetworkPolicy](https://kubernetes.io/docs/concepts/services-networking/network-policies/).

## Diagnosing

For a call that times out:

1. `kubectl get networkpolicy -n $NAMESPACE`, on both ends: the caller's egress
   and the server's ingress must each allow it.
2. Does the name fail while the address works? Look for an egress policy without
   a rule for DNS.
3. A policy that should block and does not: is enforcement on? Ask the cluster's
   settings, then prove it with a call.
4. A port in a policy is the Pod's port, not the Service's.

## Change one thing

In the `friends` policy of `policy.sh`, name port 80, the Service's, in place of
8080. Predict what `friend` gets, then run it.
