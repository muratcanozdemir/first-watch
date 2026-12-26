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

| | EKS | GKE | AKS |
|---|---|---|---|
| Disk | EBS volume | Persistent Disk | Azure Disk |
| Where it can be attached | in its availability zone; a multi-AZ volume in either of two, after a failover | a zonal disk in its zone; a regional disk in either of two zones | an LRS disk in its zone; a ZRS disk in any of three zones |
| Waiting for the Pod | set `volumeBindingMode` on the StorageClass | the default `standard-rwo` class does | set `volumeBindingMode` on the StorageClass |
| Driver | the EBS CSI driver | built in | the Azure Disk CSI driver |

So a single-replica database on a single-zone disk is down when its zone is,
however large the rest of the cluster. Each cloud sells a disk that keeps a copy
in another zone:

- **EKS:** a multi-AZ volume. EBS does not fail over by itself; the CSI driver
  does before it attaches the volume on a node in the standby zone.
- **GKE:** a regional disk.
- **AKS:** a ZRS disk. From Kubernetes 1.29 the built-in classes make these in a
  cluster that spans zones. If the old node is affected by the outage, the disk
  may have to be force detached from it.

Sources: [EBS volumes](https://docs.aws.amazon.com/ebs/latest/userguide/ebs-volumes.html),
[EBS multi-AZ volumes](https://docs.aws.amazon.com/ebs/latest/userguide/ebs-multi-az-volumes.html),
[EBS CSI parameters](https://github.com/kubernetes-sigs/aws-ebs-csi-driver/blob/master/docs/parameters.md),
[EBS CSI on EKS](https://docs.aws.amazon.com/eks/latest/userguide/ebs-csi.html),
[persistent volumes on GKE](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/persistent-volumes),
[StorageClasses](https://kubernetes.io/docs/concepts/storage/storage-classes/),
[AKS storage](https://learn.microsoft.com/en-us/azure/aks/concepts-storage),
[Azure disk redundancy](https://learn.microsoft.com/en-us/azure/virtual-machines/disks-redundancy).

## Diagnosing

For a `Pending` Pod with a volume:

1. `kubectl describe pod $POD`. Look for `volume node affinity conflict`.
2. `kubectl get pv $PV -o yaml`, and read `nodeAffinity`: which zone?
3. `kubectl get nodes -L topology.kubernetes.io/zone`: is there a node in that
   zone that is ready, not cordoned, and has room?

## Change one thing

In `storage.sh`, allow zones `a` and `b` in the volume's node affinity, as for a
disk that spans both. Predict what the Pod on zone `b` would find on it here.
