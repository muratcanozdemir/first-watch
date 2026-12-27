# Node autoscaling

**Question:** what adds a node, and what stops it?

An autoscaler does not watch load. It watches for Pods that cannot be scheduled,
and asks whether a new node of some group would take them.

## Build it

`make up V=scaling` installs the
[Cluster Autoscaler](https://github.com/kubernetes/autoscaler/tree/cluster-autoscaler-1.36.2/cluster-autoscaler/cloudprovider/kwok)
with its `kwok` provider, and [KWOK](https://kwok.sigs.k8s.io/) to play the
kubelet. The nodes it adds are objects in the API with nothing behind them.

```yaml
{{#include ../ship/scaling-nodes.yaml}}
```

## Scale up, hit the limit, scale down

```sh
{{#include ../k8s/scaling.sh}}
```

```text
{{#include ../k8s/out/scaling.txt}}
```

The number of nodes follows the Pods' requests, not what they use: these Pods run
nothing at all. At the group's maximum the Pods stay `Pending`, and the event
says which limit was hit. Scale-down waits a while before it removes a node that
is no longer needed; here that wait is cut to a minute.

## Try it

A model of one rule: identical Pods, one group, CPU only. `daemons` is what
DaemonSets request on every node; here `kindnet` asks for 100 millicores.

```python,demo
from scaling import scale

replicas = 9       # 0..30
request = 1500     # 100..5000
node_cpu = 4000    # 1000..16000
max_nodes = 3      # 1..10
daemons = 100      # 0..1000

nodes, running, pending = scale(replicas, request, node_cpu, max_nodes, daemons)
print(f"nodes: {nodes}, running: {running}, pending: {pending}")
```

In the demo, set `request = 2000`. Two such Pods are 4000 millicores, the size of
a node, but the DaemonSet's share leaves room for only one.

## On the clouds

**Real** autoscaler and scheduler; **Imitated** nodes. Nothing boots, so a node
is `Ready` far sooner than a machine would be.

| | EKS | GKE | AKS |
|---|---|---|---|
| Who adds nodes | Auto Mode or Karpenter, or Cluster Autoscaler on Auto Scaling groups | the cluster autoscaler, per node pool | node auto-provisioning (Karpenter), or the cluster autoscaler per node pool |
| What bounds it | the limits you give it, and account quotas | the pool's size limits, and project quotas | the limits you give it, and subscription quotas |
| Choosing a machine size | Karpenter chooses from the types you allow | from the pool's machine type, or compute classes | Karpenter chooses, or the pool's VM size |

On a cloud a scale-up can fail for reasons this chapter cannot show: a quota, no
capacity in the zone, or a subnet with no addresses left
([chapter 3](pod_addresses.md)).

The AKS cluster autoscaler is not zone-aware. If your Pods must spread across
zones, give each zone its own node pool.

Sources: [EKS autoscaling](https://docs.aws.amazon.com/eks/latest/userguide/autoscaling.html),
[GKE cluster autoscaler](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/cluster-autoscaler),
[AKS cluster autoscaler](https://learn.microsoft.com/en-us/azure/aks/cluster-autoscaler-overview),
[AKS node auto-provisioning](https://learn.microsoft.com/en-us/azure/aks/node-auto-provisioning).

## Diagnosing

For Pods that stay `Pending` in a cluster that should grow:

1. `kubectl describe pod $POD`. `TriggeredScaleUp` means a node is on its way.
2. `NotTriggerScaleUp` gives the reasons: a maximum reached, or no group whose
   node would take the Pod.
3. No event of either kind: is the autoscaler running, and does its log show
   errors? One that fails on every pass adds nothing and tells the Pod nothing.

## Change one thing

Give the `burst` Pods the annotation
`cluster-autoscaler.kubernetes.io/safe-to-evict: "false"`. At the end of
`scaling.sh`, scale to one replica instead of none, and remove the lines after
that, which wait for every node to go. Predict which nodes remain, then watch
`kubectl get nodes` for ten minutes. An empty node can take longer to go than
the one-minute wait suggests: one that the autoscaler has just found it cannot
remove is not looked at again for five minutes.
