# Who may use the cluster

**Question:** who are you to the cluster, and who can take that away?

The API server keeps no list of users. Something vouches for a caller, with a
name and some groups, and then RBAC decides what that name and those groups may
do. On a cloud the something is the cloud's own directory.

## Build it

`make up V=access`, then `make outputs V=access` runs this:

```sh
{{#include ../k8s/access.sh}}
```

```text
{{#include ../k8s/out/access.txt}}
```

You were an administrator all along: the certificate that `kind` wrote for you
names a group that is bound to `cluster-admin`.

A certificate says who `alice` is and nothing about what she may do. The binding
names her group, so the next person in it gets the same rights without another
binding. Removing the binding took her rights away at once. It did not make the
cluster forget her: the certificate is still accepted until it expires, even
with the request for it deleted. Kubernetes has no list of revoked client
certificates, so a binding to that group made next week would let her back in.

`Unauthorized` and `Forbidden` are different answers. The first says the cluster
does not know who you are, the second that it does and will not.

## On the clouds

**Real** authentication and RBAC; **Imitated** directory. A certificate that the
cluster signs stands in for a cloud identity.

| | EKS | GKE | AKS |
|---|---|---|---|
| Who vouches for you | AWS IAM | Google Cloud | Microsoft Entra ID, if you integrate it |
| What gives a cloud identity its rights | an access entry, with an access policy, a Kubernetes group for your RBAC, or both | IAM roles, RBAC, or both | RBAC, or Azure role assignments if you enable them |
| Beside your own bindings | the older `aws-auth` ConfigMap, where still enabled | an IAM role covers every cluster in the project | a local administrator account, on by default, that bypasses Entra ID |

On EKS an access entry may name a group that no binding mentions. It is accepted
without an error and grants nothing.

On GKE the two add up: what either allows, you may do. So reading the RoleBindings
of a cluster does not tell you who can use it. Read the project's IAM policy too.

On AKS, turn the local account off. If people used it on an existing cluster,
rotate the cluster's certificates as well: that is the revocation this chapter
does not have.

Sources: [EKS access entries](https://docs.aws.amazon.com/eks/latest/userguide/access-entries.html),
[creating access entries](https://docs.aws.amazon.com/eks/latest/userguide/creating-access-entries.html),
[access to EKS](https://docs.aws.amazon.com/eks/latest/userguide/grant-k8s-access.html),
[GKE access control](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/access-control),
[AKS access and identity](https://learn.microsoft.com/en-us/azure/aks/concepts-identity),
[AKS local accounts](https://learn.microsoft.com/en-us/azure/aks/manage-local-accounts-managed-azure-ad),
[Entra ID authorization on AKS](https://learn.microsoft.com/en-us/azure/aks/manage-azure-rbac),
[Kubernetes certificate signing requests](https://kubernetes.io/docs/reference/access-authn-authz/certificate-signing-requests/).

## Diagnosing

For a person or a pipeline that cannot use the cluster:

1. `Unauthorized`: the identity is not recognised. Check which one your client
   is sending, and whether it has expired.
2. `Forbidden`: read the name in the message. `kubectl auth whoami` shows it
   with its groups.
3. `kubectl auth can-i --list -n $NAMESPACE` shows what that identity may do.
   Compare the group names in your bindings with the ones you have, character
   for character.
4. On a cloud, look on both sides: the bindings in the cluster, and the cloud's
   own grants.

## Change one thing

In `access.sh`, bind `edit` in place of `view`. Predict which of the four
answers change, then run it.
