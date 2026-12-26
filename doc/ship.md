# The ship

**Question:** which parts of your cluster stop being yours on a cloud?

## Build it

`make up` gives you one control-plane node, two workers, a registry and a small
app. Here is what you have:

```sh
{{#include ../k8s/ship.sh}}
```

```text
{{#include ../k8s/out/ship.txt}}
```

The files in the manifest directory are the control plane: the API server, the
controller manager, the scheduler and etcd. Here they are on a machine you can
enter.

## Break it

```sh
{{#include ../k8s/no_scheduler.sh}}
```

```text
{{#include ../k8s/out/no_scheduler.txt}}
```

The Pod has no node and no events. A scheduler that ran and found no room would
have said so in a `FailedScheduling` event. Silence, with a Lease that has
stopped being renewed, says that nothing is scheduling at all.

## On the clouds

**Described.**

| | Here | EKS | GKE | AKS |
|---|---|---|---|---|
| Who runs the control plane | you | AWS | Google | Azure |
| Where cluster state is | etcd on your node | etcd, across three zones | etcd or Spanner | etcd |
| Scheduler's own log | on the node | off until you enable it | off until you enable it | off until you add a diagnostic setting |

So you cannot make this failure happen there, or fix it by moving a file. The
Pod's state and its events are still read through the API. The scheduler's own
words are available only if its log was being collected when it happened, so
decide that before you need it.

Sources: [EKS architecture](https://docs.aws.amazon.com/eks/latest/userguide/eks-architecture.html),
[EKS control plane logs](https://docs.aws.amazon.com/eks/latest/userguide/control-plane-logs.html),
[GKE cluster architecture](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/cluster-architecture),
[GKE logs](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/about-logs),
[AKS core concepts](https://learn.microsoft.com/en-us/azure/aks/core-aks-concepts),
[AKS monitoring](https://learn.microsoft.com/en-us/azure/aks/monitor-aks).

## Diagnosing

For a Pod that stays `Pending`:

1. `kubectl describe pod $POD`. A `FailedScheduling` event gives the reason.
2. No events: `kubectl -n kube-system get lease kube-scheduler -o yaml`, and
   read `renewTime`. Whether your cloud lets you read this Lease has not been
   checked here.
3. On a cloud, with the scheduler not running, this is the provider's to fix.
   Open a support case with what you just read.

## Change one thing

Move `kube-controller-manager.yaml` out in place of the scheduler's file. Predict
first: after `kubectl scale`, will there be a new Pod at all? Put the file back
afterwards.
