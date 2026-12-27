# Pod addresses

**Question:** where does a Pod's address come from, and how do you run out?

A node can have CPU and memory to spare and still be unable to start a Pod,
because there is no address left to give it.

## Build it

`make up V=addresses` makes a cluster with one worker that may use only sixteen
addresses. The network plugin is kind's own, `kindnet`.

```sh
{{#include ../k8s/addresses.sh}}
```

```text
{{#include ../k8s/out/addresses.txt}}
```

The Pods that did not start have been scheduled: they have a node. The event
comes from the network plugin, and names the range that is used up. The leases
are files on the node, which you can list.

## Change the plugin

`make down && make up V=cilium` makes the same cluster with Cilium, doing the
work of both `kindnet` and `kube-proxy`.

```sh
{{#include ../k8s/addresses_cilium.sh}}
```

```text
{{#include ../k8s/out/addresses_cilium.txt}}
```

The same range holds one application Pod fewer: Cilium takes an address for its
own router interface and one for its health checks. The error is worded by the
plugin, so search for the meaning and not for one message. No `iptables` rules
for Services are left, and the Service is still served, by eBPF programs.

## Try it

A model of the arithmetic, not of the plugins. It gives the counts above for a
/28, and the clouds' limits for the numbers you choose.

```python,demo
from addresses import node_blocks, per_block, per_eks_node

replicas = 20     # 1..60
mask = 28         # 24..30
interfaces = 3    # 1..15
addresses = 10    # 2..50
range_mask = 16   # 14..22

for plugin in ("kindnet", "cilium"):
    running = min(replicas, per_block(mask, plugin))
    print(f"/{mask} with {plugin}: {running} running, {replicas - running} without an address")

print(f"EKS, {interfaces} interfaces of {addresses}: {per_eks_node(interfaces, addresses)} Pods on a node")
print(f"a /{range_mask} Pod range in /24 blocks: {node_blocks(range_mask, 24)} nodes")
```

In the demo, set `range_mask = 22`. The cluster stops at four nodes, however
few Pods each one holds.

## On the clouds

| | EKS | GKE | AKS with Azure CNI Overlay |
|---|---|---|---|
| A Pod's address comes from | your VPC subnet, through the node's network interfaces | a secondary range of your VPC, one block per node | a range apart from your VNet, a /24 block per node |
| Limit on one node | interfaces × (addresses per interface − 1) + 2 | 110 Pods by default, with a /24 block | 250 Pods by default |
| Running out across the cluster | no new Pods or nodes once the subnets are full | no new nodes once the range is used up | no new nodes once the range is used up |
| Label here | **Imitated** | **Real** plugin, imitated ranges | **Real** plugin if you choose Cilium, imitated ranges |

**EKS.** The VPC CNI gives each Pod an address that the rest of your network
sees. So Pods compete for addresses with everything else in the subnet, which a
block per node does not show. An instance with 3 interfaces of 10 addresses each
takes 3 × 9 + 2 = 29 Pods, however idle it is. Prefix delegation raises that by
assigning blocks to interfaces.

**GKE.** Dataplane V2 is Cilium, and it replaces `kube-proxy`, as the second
cluster does. The per-node block is taken from the Pod range when the node is
made, whether or not Pods use it, so a small range limits the number of nodes.
That range cannot be resized later, though more ranges can be added.

**AKS.** With the overlay, Pods take no addresses from your VNet, and traffic
that leaves the cluster carries the node's address. The range can be expanded on
clusters with only Linux nodes, never shrunk. AKS also has a flat model, Pod
Subnet, where Pods take VNet addresses as they do on EKS. Cilium is a data plane
you can choose, and with it there is no `kube-proxy`.

The error messages above are what these local plugins print. What the clouds
print has not been checked.

Sources: [EKS networking](https://docs.aws.amazon.com/eks/latest/best-practices/vpc-cni.html),
[EKS address planning](https://docs.aws.amazon.com/eks/latest/best-practices/ip-opt.html),
[GKE Pods per node](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/flexible-pod-cidr),
[GKE Dataplane V2](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/dataplane-v2),
[AKS address planning](https://learn.microsoft.com/en-us/azure/aks/concepts-network-ip-address-planning),
[AKS overlay networking](https://learn.microsoft.com/en-us/azure/aks/concepts-network-cni-overview),
[expanding the AKS Pod range](https://learn.microsoft.com/en-us/azure/aks/azure-cni-overlay-pod-expand),
[AKS with Cilium](https://learn.microsoft.com/en-us/azure/aks/azure-cni-powered-by-cilium).

## Diagnosing

For a Pod that stays `ContainerCreating`:

1. `kubectl describe pod $POD`. A `FailedCreatePodSandBox` event that mentions
   IP allocation means the plugin has nothing to give.
2. `kubectl get node $NODE -o jsonpath='{.spec.podCIDR}'`, and count the Pods on
   the node that have their own address. This holds where each node has a block
   of its own.
3. On EKS, look at the free addresses of the subnet, and at the instance type's
   limit.

## Change one thing

In `ship/addresses.yaml`, set `node-cidr-mask-size` to `27`. Predict how many of
the twenty replicas will start, then run it.
