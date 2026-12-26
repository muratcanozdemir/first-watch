# Upgrades

**Question:** what happens to your Pods when the nodes are upgraded, and what
can stop it?

`make up V=upgrades` makes a cluster whose control plane runs 1.37 and whose two
workers still run 1.36. A kubelet may be up to three minor versions older than
the API server, never newer
([version skew policy](https://kubernetes.io/releases/version-skew-policy/)),
so the control plane goes first.

## Upgrade under load

This needs a fresh cluster each time: the nodes are not downgraded again.

```sh
{{#include ../k8s/upgrade.sh}}
```

```text
{{#include ../k8s/out/upgrade.txt}}
```

A drain evicts Pods, and an eviction respects the PodDisruptionBudget. A budget
that leaves no room blocks the drain for as long as you let it.

Both replicas end on the first node. It came back while the second was being
drained, and nothing moves a running Pod afterwards to even things out.

No request failed here. That is not a promise: this app goes on answering after
it is told to stop, until the grace period ends, which gives the endpoints time
to be withdrawn.

## On the clouds

**Real** drain, eviction and version skew; **Described** upgrade policies. The
node is upgraded in place by replacing one file, where managed node pools
replace the node with a new one.

| | EKS | GKE | AKS |
|---|---|---|---|
| Who starts a control plane upgrade | you, until extended support ends | Google, on a schedule you can shape with release channels and windows | you, or an auto-upgrade channel you set |
| Versions at a time | one minor | one minor | one minor |
| Nodes | managed node groups are not upgraded with the control plane | node pools are auto-upgraded by default | upgraded with the control plane unless you upgrade it alone |
| A budget that blocks a node drain | a managed node group update fails after 15 minutes, unless forced | a surge upgrade waits up to an hour, then evicts anyway | the upgrade fails after the drain timeout, 30 minutes by default, unless you force it or have it set the node aside |

The last row matters most: by default, the budget that protects your app can
fail an upgrade on EKS and AKS, and is overridden on GKE.

EKS supports a minor version for 14 months, then 12 more at extra cost, and then
upgrades the control plane itself. AKS supports three minor versions, and up to
about two years for one version with long-term support on its Premium tier. From
1 June 2027 it upgrades clusters left on an unsupported version, and may override
a disruption budget to do it.

Sources: [EKS cluster upgrades](https://docs.aws.amazon.com/eks/latest/userguide/update-cluster.html),
[EKS node update behaviour](https://docs.aws.amazon.com/eks/latest/userguide/managed-node-update-behavior.html),
[EKS versions](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html),
[GKE cluster upgrades](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/cluster-upgrades),
[GKE node upgrade strategies](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/node-pool-upgrade-strategies),
[AKS upgrade options](https://learn.microsoft.com/en-us/azure/aks/upgrade-options),
[AKS drain failures](https://learn.microsoft.com/en-us/troubleshoot/azure/azure-kubernetes/create-upgrade-delete/error-code-poddrainfailure),
[AKS versions](https://learn.microsoft.com/en-us/azure/aks/supported-kubernetes-versions),
[AKS long-term support](https://learn.microsoft.com/en-us/azure/aks/long-term-support).

## Diagnosing

For an upgrade that does not finish:

1. `kubectl get pdb -A`: any with `ALLOWED DISRUPTIONS` of 0?
2. `kubectl get pods -A -o wide --field-selector spec.nodeName=$NODE`: what is
   still there?
3. `kubectl get nodes`: which nodes are cordoned, and which run the old version?

## Change one thing

On a fresh cluster, run one replica under a budget that wants one:

```sh
export KUBECONFIG=$PWD/.kubeconfig
kubectl -n first-watch scale deploy/app --replicas=1
kubectl -n first-watch create pdb app --selector=app=app --min-available=1
kubectl -n first-watch get pods -o wide   # repeat until one Pod is listed
```

Predict what a drain of the node that runs the Pod does, then try it with
`kubectl drain $NODE --ignore-daemonsets --timeout=30s`.
