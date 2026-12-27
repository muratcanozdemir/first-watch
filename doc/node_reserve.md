# What a node keeps

**Question:** how much of a node do your Pods get, and who goes when it runs
out?

A node's capacity is not what Pods can use. Part is reserved for the kubelet and
the system, and a little is kept free so the kubelet can act before the kernel
does. What is left is the node's **allocatable**, and the scheduler counts only
that.

## Build it

`make up V=reserve` makes a second worker small: 600 MiB and 12 Pods, the same on
any machine.

```sh
{{#include ../ship/reserve.sh}}
```

## Fill it

```sh
{{#include ../k8s/reserve.sh}}
```

```text
{{#include ../k8s/out/reserve.txt}}
```

The 12 includes the Pods every node already runs, so only 10 more fit, however
small they are.

A Pod over its own limit is killed for it, whatever room the node has: exit code
137, and usually the reason `OOMKilled`.

When the node runs short, the kubelet ranks the Pods: first those using more than
they requested, then by priority, then by how far above the request they are.
`greedy` asked for 50 MiB and took much more, so it went. `quiet` asked for
nothing and stayed, because it was less far over.

## Try it

First, what each provider reserves, for a node of `gib` GiB that may run
`max_pods` Pods:

```python,demo
from node import allocatable, eviction_order

max_pods = 110   # 10..250
gib = 16         # 2..128

for provider in ("EKS", "GKE", "AKS"):
    left = allocatable(provider, gib * 1024, max_pods)
    print(f"{provider}: {left} MiB for Pods, {100 * left // (gib * 1024)}% of the node")

# Name, MiB used, MiB requested, priority.
pods = [("quiet", 100, 0, 0), ("modest", 150, 160, 0), ("greedy", 330, 50, 0)]
print("evicted first:", ", ".join(eviction_order(pods)))
```

Make the node small and `max_pods` large. Then change the Pods: give `greedy` a
request of 360, or a priority of 1000, and see who is first.

## On the clouds

**Real** kubelet, limits and eviction; **Imitated** node size, made by
reserving. The providers' formulas are **Described**.

| | EKS | GKE | AKS |
|---|---|---|---|
| Memory reserved, MiB | 255 + 11 × max Pods | on new versions, the lower of 500 + 15 × max Pods and a share of the node | the lower of 50 + 20 × max Pods and a quarter of the node |
| Also kept free | 100 | 100 | 100 |
| Applies to | the EKS-optimized AMI | Container-Optimized OS; Ubuntu nodes reserve more | Kubernetes 1.29 and later |

The share of the node that GKE compares with is 25% of the first 4 GiB, 20% of
the next 4, 10% of the next 8, 6% of the next 112 and 2% of the rest. Older GKE
versions use the share alone. The demo treats Azure's MB as MiB.

How many Pods a node takes differs too, and on EKS with the VPC CNI it depends
on the machine's network interfaces ([chapter 3](pod_addresses.md)).

Sources: [EKS kubelet settings](https://github.com/awslabs/amazon-eks-ami/blob/main/nodeadm/internal/kubelet/config.go),
[GKE node sizes](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/plan-node-sizes),
[AKS resource reservations](https://learn.microsoft.com/en-us/azure/aks/node-resource-reservations),
[node-pressure eviction](https://kubernetes.io/docs/concepts/scheduling-eviction/node-pressure-eviction/).

## Diagnosing

For Pods that are killed, evicted or never placed:

1. `kubectl get pod $POD -o yaml`: `Evicted` is the node's doing; exit code 137
   on a container often means its own limit.
2. `kubectl describe node $NODE`: compare `Allocatable` with `Capacity`, and look
   for `MemoryPressure`.
3. `Too many pods` in a scheduling event: the node is full by count, not by size.
4. Which Pods have no memory request? They are counted as needing nothing.

## Change one thing

In `reserve.sh`, let `greedy` request 360Mi, more than it uses. Predict which Pod
is evicted now.
