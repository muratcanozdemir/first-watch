# A node taken away

**Question:** what can your Pods count on when the cloud wants the machine back?

Spare capacity is sold cheaply on the condition that it can be taken back:
EC2 Spot Instances, and Spot VMs on Google Cloud and Azure. You get a notice,
and when it runs out the machine goes, whether or not you are done.

## Build it

`make up V=preemption` makes two workers. `make outputs V=preemption` runs this,
in which a drain is what follows the notice and a frozen node is the machine
going:

```sh
{{#include ../k8s/preemption.sh}}
```

```text
{{#include ../k8s/out/preemption.txt}}
```

The budget did its job and it made no difference. It refused the eviction, the
node went anyway, and one replica was left where two were wanted. A
PodDisruptionBudget limits who may ask a Pod to leave. It cannot keep a machine.
A budget with no room is worse than none here: it spends the notice refusing, so
the Pod is never told to stop. GKE says as much: taking a Spot VM back is not
covered by the guarantees of a PodDisruptionBudget.

In the last round the Pod was told, and had 60 seconds of
`terminationGracePeriodSeconds`. It got ten. The grace period in your manifest is
a request, and the notice is the limit.

## On the clouds

**Imitated.** The drain, the budget and the signal are real. The notice and the
loss of the machine are not: nothing here warns a node.

| | EKS | GKE | AKS |
|---|---|---|---|
| Notice | two minutes | 30 seconds, of which your Pods get 15; you can ask for up to 120 | up to 30 seconds, delivered on a best-effort basis |
| What acts on it | a managed node group drains the node | the node shuts its Pods down within the notice | read it from Scheduled Events inside the VM |
| Marking the nodes | your own labels and taints, or your autoscaler's | the label `cloud.google.com/gke-spot` | a taint, `kubernetes.azure.com/scalesetpriority=spot:NoSchedule`, that your Pods must tolerate |

On EKS the two minutes are not all yours: evictions start after a delay and go
one at a time.

So run on these nodes what can be stopped half way. Keep on others whatever must
not lose every replica at once, and make work that takes longer than the notice
resumable.

Sources: [EC2 Spot interruption notices](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/spot-instance-termination-notices.html),
[EKS managed node groups](https://docs.aws.amazon.com/eks/latest/userguide/managed-node-groups.html),
[GKE Spot VMs](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/spot-vms),
[Azure Spot VMs](https://learn.microsoft.com/en-us/azure/virtual-machines/spot-vms),
[AKS Spot node pools](https://learn.microsoft.com/en-us/azure/aks/spot-node-pool),
[disruptions](https://kubernetes.io/docs/concepts/workloads/pods/disruptions/).

## Diagnosing

For Pods that disappear and work that is left half done:

1. `kubectl get nodes` and their ages: has a node been replaced?
2. `kubectl get events` while you still can: a node that was not ready, or a
   drain.
3. Is the node pool a spot pool? Read the node's labels and taints.
4. In your program's log, is there a "told to stop" with no end to it? Compare
   the work it had left with the notice, not with the grace period.

## Change one thing

In `preemption.sh`, put both replicas on one node by
adding `nodeSelector: {kubernetes.io/hostname: first-watch-worker}` to the Pod.
Predict what the budget reports once that node is gone, then run the first part.
