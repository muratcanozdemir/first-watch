# More Pods

**Question:** how does the number of Pods follow the load, and what does the
autoscaler not see?

A `HorizontalPodAutoscaler` compares how much CPU the Pods use with how much they
asked for, and changes the replica count to bring the two to a target. It reads
the use from `metrics-server`. [Node autoscaling](scaling.md) starts where this
stops: when the new Pods have no node to go to.

## Build it

`make up V=hpa` installs
[metrics-server](https://github.com/kubernetes-sigs/metrics-server):

```sh
{{#include ../ship/hpa.sh}}
```

## Follow the load, then lose sight of it

The work is a number of millicores, shared by the Pods that are ready.

```sh
{{#include ../k8s/hpa.sh}}
```

```text
{{#include ../k8s/out/hpa.txt}}
```

One Pod cannot show 350 millicores of work: its limit stops it at 200. So the
autoscaler first asks for two, and only when those are busy too for four. At the
maximum it says so in a condition, not in anything that fails.

With `metrics-server` gone the work ended and the six Pods stayed. The autoscaler
does nothing when it cannot measure, and only its conditions and events say why.

## Try it

A model of the autoscaler's rule. The load rises after one minute and ends after
six. `start` is how long a new Pod takes to be ready.

```python,demo
from hpa import simulate

peak = 900       # 0..2000
percent = 50     # 10..100
limit = 200      # 200..1000
start = 30       # 0..300
window = 300     # 0..600

load = lambda t: peak if 60 <= t < 360 else 0
history = simulate(load, 16, limit=limit, percent=percent, start=start, window=window)
print("time  load  Pods  ready")
for t, work, pods, ready in history[::4]:
    print(f"{t // 60:>3}m {work:>5} {pods:>5} {ready:>6}")
```

Set `start = 180` and see how long the work waits for Pods. Then give the Pods
room with `limit = 1000`: one busy Pod now shows the autoscaler more of the
demand, and it asks for more at once. Last, set `window = 0`.

## On the clouds

**Real** autoscaler and `metrics-server`; **Imitated** load.

| | EKS | GKE | AKS |
|---|---|---|---|
| `metrics-server` | not deployed by default; install it, for example as a community add-on | deployed for you, and resized as the cluster grows | runs in `kube-system` |

The autoscaler's settings that are flags of the controller manager, such as how
long it waits before scaling down by default, are on the control plane, which is
not yours. What you can set is in each autoscaler's `behavior`.

Sources: [HPA](https://kubernetes.io/docs/concepts/workloads/autoscaling/horizontal-pod-autoscale/),
[metrics-server on EKS](https://docs.aws.amazon.com/eks/latest/userguide/metrics-server.html),
[metrics-server on GKE](https://docs.cloud.google.com/architecture/best-practices-for-running-cost-effective-kubernetes-applications-on-gke),
[AKS core concepts](https://learn.microsoft.com/en-us/azure/aks/core-aks-concepts).

## Diagnosing

For a replica count that does not move:

1. `kubectl describe hpa $NAME`: read the conditions. `ScalingActive: False`
   means it cannot measure.
2. `kubectl top pods`: if this fails, look at `metrics-server`.
3. Do the Pods have CPU requests? Utilisation is a share of the request.
4. `ScalingLimited: True` means the minimum or maximum is holding it.
5. New Pods `Pending`? That is [node autoscaling](scaling.md#diagnosing).

## Change one thing

In `hpa.sh`, raise the target from 50 to 70 per cent. Predict how many Pods 350
millicores of work settles at, change the number that the script waits for, and
run it.
