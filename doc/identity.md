# Workload identity

**Question:** how does a cloud know which Pod is asking, without a password in
the Pod?

The cluster signs a short-lived token that names a service account. The cloud is
told the cluster's public keys once, and from then on checks signatures.

## Build it

`src/sts.py` is the cloud's side in miniature. It is given the public keys, an
issuer, an audience and a subject, and answers `granted` or why not. It never
talks to the cluster.

```python
{{#include ../src/sts.py}}
```

## Try it

`make up V=identity`, then:

```sh
{{#include ../k8s/identity.sh}}
```

```text
{{#include ../k8s/out/identity.txt}}
```

The token for the API server is refused because it was made for another
audience: a token that leaks from one service is of no use at another. Editing
the claims breaks the signature.

The last three lines matter most. The token is bound to its Pod, and the cluster
stops accepting it once the Pod is gone. Something that only checks the
signature cannot know that, and accepts it until it expires.

## On the clouds

**Real** token and signature; **Imitated** exchange. No cloud permissions are
involved.

| | EKS: IAM roles for service accounts | EKS: Pod Identity | GKE: Workload Identity Federation |
|---|---|---|---|
| The cloud trusts | the cluster's OIDC issuer, set up in IAM | the Pod Identity service | the project's pool, `PROJECT_ID.svc.id.goog` |
| What names the Pod | `system:serviceaccount:NS:SA` | an association of a role with a service account | a principal ending in `ns/NS/sa/SA` |
| Who does the exchange | your SDK, with the security token service | an agent on each node | a metadata server on each node |

With IAM roles for service accounts, the trust policy conditions are the
`audience` and `subject` of this chapter. A condition that leaves the subject
open lets every service account that matches take the role.

On GKE, a Pod with `hostNetwork: true` does not get its own identity: it reaches
the node's metadata server instead.

Sources: [IAM roles for service accounts](https://docs.aws.amazon.com/eks/latest/userguide/iam-roles-for-service-accounts.html),
[EKS Pod Identity](https://docs.aws.amazon.com/eks/latest/userguide/pod-identities.html),
[GKE Workload Identity Federation](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/workload-identity),
[projected service account tokens](https://kubernetes.io/docs/tasks/configure-pod-container/configure-service-account/).

## Diagnosing

For "access denied" from a cloud service:

1. Ask which identity was used. If it is the node's, the Pod's own never came
   into play.
2. Read the token's `aud` and `sub`, and compare them with what the cloud was
   told to expect, character for character.
3. Check `exp`, and that your program reads the token file again when it is
   rotated.

## Change one thing

In the trust policy line of `identity.sh`, change the subject to the `other`
service account. Predict all four answers, then run it.
