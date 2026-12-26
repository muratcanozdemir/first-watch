# Images

**Question:** who logs in to the registry, the Pod or the node?

## Build it

`make up V=images` adds a second registry that asks for a password. Every
experiment here starts with the image published and not on the node.

```sh
{{#include ../k8s/registry.sh}}
```

## The Pod brings the credential

```sh
{{#include ../k8s/images_secret.sh}}
```

```text
{{#include ../k8s/out/images_secret.txt}}
```

The last Pod is the surprise. The image is already on the node and the policy is
`IfNotPresent`, yet the Pod is refused. The kubelet remembers that this image was
fetched with a Secret, and does not lend it to a Pod that cannot show one
([ensure image pull credential verification](https://kubernetes.io/docs/concepts/containers/images/#ensureimagepullcredentialverification),
on by default since Kubernetes 1.35).

## The node holds the credential

This is the arrangement on a cloud: no Pod has a pull Secret. Here the password
is written into the container runtime's configuration.

```sh
{{#include ../k8s/images_node.sh}}
```

```text
{{#include ../k8s/out/images_node.txt}}
```

`borrower` started when the node no longer had the password at all. An image
that the node fetched with its own credential is open to every Pod on it, unlike
one fetched with a Secret. If some Pods must not run an image, do not let the
node be what can pull it.

When the password changed, running Pods kept running. Only new pulls failed, so
an expired credential can go unnoticed until something restarts or moves.

## On the clouds

**Imitated.** A password in a file stands in for a cloud identity that hands out
short-lived tokens. No cloud identity or token is involved.

| | EKS | GKE | AKS |
|---|---|---|---|
| Registry | ECR | Artifact Registry | Azure Container Registry |
| What lets a node pull | the node's IAM role, with ECR pull permissions | the node's service account, with `roles/artifactregistry.reader` | the kubelet's managed identity, with `AcrPull` |
| Pull Secret in the Pod | not part of the documented setup | not needed for the same project | not needed once the registry is attached |
| A token you get by hand lasts | 12 hours | 60 minutes | 3 hours |

The last row is about logging in from your own machine or from CI: a password
copied into a `docker-registry` Secret stops working when the token does.

An Azure registry set to repository permissions asks for `Container Registry
Repository Reader` in place of `AcrPull`.

On any of them, a pull that fails in one project or account and works in another
is a permission on the registry: grant it to the identity of the node.

Sources: [ECR authentication](https://docs.aws.amazon.com/AmazonECR/latest/userguide/registry_auth.html),
[ECR on EKS](https://docs.aws.amazon.com/AmazonECR/latest/userguide/ECR_on_EKS.html),
[Artifact Registry authentication](https://docs.cloud.google.com/artifact-registry/docs/docker/authentication),
[Artifact Registry with GKE](https://docs.cloud.google.com/artifact-registry/docs/integrate-gke),
[ACR with AKS](https://learn.microsoft.com/en-us/azure/aks/cluster-container-registry-integration),
[ACR authentication](https://learn.microsoft.com/en-us/azure/container-registry/container-registry-authentication).

## Diagnosing

For `ImagePullBackOff`:

1. `kubectl describe pod $POD` and read the end of the `Failed to pull` event.
2. Ask whose credential should have been used: a Secret named in
   `imagePullSecrets`, or the node's.
3. A Secret: check the server name in it, and how old the token is. The node:
   check the permissions of its identity.

## Change one thing

In `images_secret.sh`, give the `cached` Pod the same `imagePullSecrets` as the
`secret` Pod. Predict whether it starts, then run it.
