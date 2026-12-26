# Storage and zones

**Question:** why does a Pod with a disk stay `Pending` while there are idle
nodes?

A cloud disk lives in one zone. The Pod that uses it has to run there.

## Build it

`make up V=storage` makes three workers: two labelled as zone `a`, which share
one directory as their "disk", and one in zone `b`, which does not have it.

## Move the Pod

```sh
{{#include ../k8s/storage.sh}}
```

```text
{{#include ../k8s/out/storage.txt}}
```

Within its zone the Pod moves and finds its data. With both nodes of the zone
closed to it, the Pod waits, although zone `b` has room. The message names the
volume's node affinity, which is how to tell this from a lack of CPU or memory.

## When is the volume made?

```sh
{{#include ../k8s/binding.sh}}
```

```text
{{#include ../k8s/out/binding.txt}}
```

With `WaitForFirstConsumer` the claim waits for a Pod, so that the volume can be
made where the Pod can run. A volume made before that may be in a place the Pod
cannot go. `kind`'s default volumes are tied to a node, not a zone.

## On the clouds

**Imitated.** The scheduling is real. The disk is a shared directory, and
nothing enforces that only one node uses it.

| | EKS | GKE |
|---|---|---|
| Disk | EBS volume | Persistent Disk |
| Where it can be attached | only in its availability zone | a zonal disk in its zone; a regional disk in either of two zones |
| Waiting for the Pod | set `volumeBindingMode` on the StorageClass | the default `standard-rwo` class does |
| Driver | the EBS CSI driver | built in |

So a single-replica database on a zonal disk is down when its zone is, however
large the rest of the cluster. A regional disk on GKE survives one of its zones;
on EKS, plan on replicating in the application or restoring a snapshot.

Sources: [EBS volumes](https://docs.aws.amazon.com/ebs/latest/userguide/ebs-volumes.html),
[EBS CSI on EKS](https://docs.aws.amazon.com/eks/latest/userguide/ebs-csi.html),
[persistent volumes on GKE](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/persistent-volumes),
[StorageClasses](https://kubernetes.io/docs/concepts/storage/storage-classes/).

## Diagnosing

For a `Pending` Pod with a volume:

1. `kubectl describe pod $POD`. Look for `volume node affinity conflict`.
2. `kubectl get pv $PV -o yaml`, and read `nodeAffinity`: which zone?
3. `kubectl get nodes -L topology.kubernetes.io/zone`: is there a node in that
   zone that is ready, not cordoned, and has room?

## Change one thing

In `storage.sh`, allow zones `a` and `b` in the volume's node affinity, as for a
disk that spans both. Predict what the Pod on zone `b` would find on it here.
