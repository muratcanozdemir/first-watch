# Traffic in

**Question:** who makes the load balancer, and what does your Pod see of the
caller?

A `Service` of type `LoadBalancer` is only a request. Something outside
Kubernetes has to answer it. Here that is
[cloud-provider-kind](https://github.com/kubernetes-sigs/cloud-provider-kind),
which starts an Envoy container for each load balancer.

`make up V=traffic` makes a cluster with three workers. The app answers `/client`
with the address its caller appears to have.

```sh
{{#include ../k8s/cloud.sh}}
```

## A load balancer

```sh
{{#include ../k8s/load_balancer.sh}}
```

```text
{{#include ../k8s/out/load_balancer.txt}}
```

Without a provider the Service waits for ever, and nothing reports an error.

With `Cluster`, every node passes the health check, also one with no Pod of the
app, because it can forward the request. The Pod sees a node's address. With
`Local`, only nodes that have a Pod pass, the request stays on the node it
arrived at, and the sender is no longer replaced. The sender here is the load
balancer itself, so the Pod still does not see the client.

## A Gateway

```sh
{{#include ../k8s/gateway.sh}}
```

```text
{{#include ../k8s/out/gateway.txt}}
```

The route was accepted both times. `ResolvedRefs` is what says that it points at
nothing. A 404 means no route matched, and a 500 here means one matched and had
no backend.

## On the clouds

**Imitated.** The Service, the Gateway objects and the health checks answered by
the nodes are real. The load balancer is not.

| | EKS | GKE | AKS |
|---|---|---|---|
| `LoadBalancer` Service | a Classic Load Balancer unless you install the AWS Load Balancer Controller, which makes Network Load Balancers | a pass-through Network Load Balancer | a Standard Load Balancer |
| Reachable from | a Network Load Balancer is internal unless annotated `internet-facing` | external unless annotated as internal | external unless annotated as internal |
| Sends to | instances, or Pod addresses with target type `ip` | nodes | nodes |
| Gateway API | not covered here | built in, with `gke-l7-*` classes | an add-on you enable, with the `approuting-istio` class |

The difference that matters for your application: the balancers of GKE and AKS
can deliver the client's own address. With `externalTrafficPolicy: Local` the Pod
sees it; on AKS with the default, `Cluster`, it sees a node's. The stand-in here
is a proxy and cannot show that.

Sources: [EKS load balancing](https://docs.aws.amazon.com/eks/latest/userguide/network-load-balancing.html),
[GKE LoadBalancer Services](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/service-load-balancer),
[GKE Gateway API](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/gateway-api),
[AKS load balancer](https://learn.microsoft.com/en-us/azure/aks/configure-load-balancer-standard),
[AKS internal load balancer](https://learn.microsoft.com/en-us/azure/aks/internal-lb),
[AKS Gateway API](https://learn.microsoft.com/en-us/azure/aks/app-routing-gateway-api).

## Diagnosing

1. No external address: `kubectl describe svc $SVC`. No events at all means no
   controller is looking at it.
2. An address but no answer: are any nodes passing the health check? With
   `Local`, only nodes with a ready Pod do.
3. A Gateway: read `Programmed` on the Gateway, then `Accepted` and
   `ResolvedRefs` on the route.

## Change one thing

In `load_balancer.sh`, set the app to one replica before the loop. Predict how
many nodes pass each health check.
