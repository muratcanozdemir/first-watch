# Losing a zone

**Question:** what still works when a zone stops, and what does it cost while
all of them run?

`make up V=zones` makes three workers, one in each of zones `a`, `b` and `c`.

```sh
{{#include ../k8s/wide.sh}}
```

## Distance

```sh
{{#include ../k8s/zones.sh}}
```

```text
{{#include ../k8s/out/zones.txt}}
```

A Service spreads connections over all its endpoints, so two thirds of these
leave the zone. `PreferSameZone` keeps them in it, at the price of loading each
zone's Pods only with that zone's callers.

## Loss

```sh
{{#include ../k8s/lose_zone.sh}}
```

```text
{{#include ../k8s/out/lose_zone.txt}}
```

At first nothing knows: the dead node's endpoint is still listed as ready, and
some requests get no answer. Only when the node's Lease has expired is the
endpoint taken out.

Then the replacement Pod does not start, although two zones have room. The
spread rule says that the zones may differ by one Pod at most, and the dead zone
still counts, with none. A rule written to survive the loss of a zone is what
holds the replacement back.

## On the clouds

**Imitated.** A frozen container stands for a lost zone, and `netem` for the
distance. A real failure can be partial, and can take the zone's disks and load
balancer nodes with it.

| | EKS | GKE | AKS |
|---|---|---|---|
| Control plane across zones | yes, three availability zones | in a regional cluster; a zonal cluster has one | yes, by default |
| Traffic between zones | charged | charged | not charged |

`ScheduleAnyway` in place of `DoNotSchedule`, or `nodeTaintsPolicy: Honor`,
changes what the spread rule does in an outage. Choose before one happens. A
single-zone disk in the lost zone does not move at all
([chapter 6](storage.md)). On AKS, a zone-resilient control plane does not make
your nodes so: enable zones on each node pool.

Sources: [EKS architecture](https://docs.aws.amazon.com/eks/latest/userguide/eks-architecture.html),
[EKS network costs](https://docs.aws.amazon.com/eks/latest/best-practices/cost-opt-networking.html),
[GKE regional clusters](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/regional-clusters),
[Google Cloud network pricing](https://cloud.google.com/vpc/network-pricing),
[AKS reliability](https://learn.microsoft.com/en-us/azure/reliability/reliability-aks),
[Azure availability zones](https://learn.microsoft.com/en-us/azure/reliability/availability-zones-overview).

## Diagnosing

1. `kubectl get nodes -L topology.kubernetes.io/zone`: are the unready nodes all
   in one zone?
2. Errors that fade after about a minute fit endpoints of dead nodes.
3. `Pending` replacements: read the `FailedScheduling` event for spread
   constraints and volume affinity.

## Change one thing

In `wide.sh`, add `nodeTaintsPolicy: Honor` to the spread constraint. Predict
whether the replacement starts, and in which zone, then run `lose_zone.sh`.
