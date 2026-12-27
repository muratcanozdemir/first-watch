# The doorman that does not answer

**Question:** what can a cluster no longer do when a webhook is down?

An admission webhook is a server that the API server asks before it stores an
object. Policy engines, mesh injectors and many add-ons install one. The API
server has to decide what to do when no answer comes: `failurePolicy: Fail`
refuses the request, `Ignore` lets it through unchecked.

## Build it

`make up V=webhook` makes an ordinary cluster. The experiment brings its own
doorman: a small server that refuses Pods labelled `forbidden`, and a webhook
that sends it every new Pod in two namespaces, `first-watch` and its own.

## Lose it

```sh
{{#include ../k8s/webhook.sh}}
```

```text
{{#include ../k8s/out/webhook.txt}}
```

The doorman guarded its own namespace, so once its Pod was gone, the replacement
needed the approval of the Pod it was replacing. Nothing gets better with time.
No Pod can be created in either namespace, although a Deployment that asks for
one is still accepted: the refusal is in the events of its ReplicaSet.

`Ignore` avoids the deadlock and gives up the guarantee: the forbidden Pod was
let in without a word. Leaving the webhook's own namespace out keeps `Fail` and
still lets it recover.

## On the clouds

**Real** API server, webhook and deadlock. The providers' networks and
safeguards are **Described**.

The API server is on the provider's side of the cluster, and it has to reach your
webhook. Here nothing is in the way.

| | EKS | GKE | AKS |
|---|---|---|---|
| Reaching the webhook | the security groups must allow the control plane to reach the Pod's port | in private clusters, only ports 443 and 10250 by default; add a firewall rule for any other | from within the cluster; no calls to outside addresses |
| Protection from your webhook | keep it off `kube-system` yourself | flags webhooks that cover system resources | an admissions enforcer excludes `kube-system` and AKS's own namespaces |

A port that the control plane cannot reach looks the same as a webhook that is
down: every request it covers waits for the time-out, then does what
`failurePolicy` says.

Sources: [admission webhooks](https://kubernetes.io/docs/reference/access-authn-authz/extensible-admission-controllers/),
[EKS security groups](https://docs.aws.amazon.com/eks/latest/userguide/sec-group-reqs.html),
[GKE firewall rules](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/private-clusters),
[GKE webhook checks](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/optimize-webhooks),
[AKS FAQ](https://learn.microsoft.com/en-us/azure/aks/faq).

## Diagnosing

For Pods that are not created, with nothing `Pending`:

1. `kubectl get events -n $NAMESPACE`: `FailedCreate` with `failed calling
   webhook` names it.
2. `kubectl get validatingwebhookconfigurations,mutatingwebhookconfigurations`:
   which rules and namespaces does it cover?
3. Are the Pods behind its Service ready? If it covers them too, they cannot come
   back by themselves.
4. To get out, change `failurePolicy` to `Ignore` or delete the configuration,
   which also drops whatever it was guarding. Put it back once the webhook runs.

## Change one thing

In `webhook.sh`, leave the doorman's namespace out from the start:
`values: [first-watch]`. Predict what happens when its Pod is lost.
