# Symptom index

Start from what you see. Each link goes to the steps in that chapter.

| What you see | Where to look |
|---|---|
| A Pod is `Pending`, with no events | [The ship](ship.md#diagnosing) |
| `ImagePullBackOff` | [Images](images.md#diagnosing) |
| `ContainerCreating` for a long time, with `FailedCreatePodSandBox` | [Pod addresses](pod_addresses.md#diagnosing) |
| A `LoadBalancer` Service with no external address, or one that does not answer | [Traffic in](traffic.md#diagnosing) |
| A Gateway route that answers 404 or 500 | [Traffic in](traffic.md#diagnosing) |
| Calls to an outside service time out under load, or are refused by its allow-list | [The way out](egress.md#diagnosing) |
| A name does not resolve, or lookups are slow | [Names](names.md#diagnosing) |
| "Access denied" from a cloud service | [Workload identity](identity.md#diagnosing) |
| `volume node affinity conflict` | [Storage and zones](storage.md#diagnosing) |
| The replica count does not follow the load | [More Pods](more_pods.md#diagnosing) |
| Pods are `Evicted`, or `Pending` with `Too many pods` | [What a node keeps](node_reserve.md#diagnosing) |
| Pods are `Pending` and no node is added | [Node autoscaling](scaling.md#diagnosing) |
| Some requests fail while nodes of one zone are not ready | [Losing a zone](zones.md#diagnosing) |
| Replacement Pods stay `Pending` after a zone is lost | [Losing a zone](zones.md#diagnosing) |
| An upgrade or a node drain does not finish | [Upgrades](upgrades.md#diagnosing) |
| `Unauthorized` or `Forbidden` from `kubectl` | [Who may use the cluster](access.md#diagnosing) |
| Pods vanish with a node, and work is left half done | [A node taken away](preemption.md#diagnosing) |
| A Deployment is accepted but no Pods appear, with `failed calling webhook` | [The doorman that does not answer](webhooks.md#diagnosing) |
| A call times out, or a NetworkPolicy does not block it | [Who may talk to whom](policy.md#diagnosing) |
| You need the logs or events of something that is gone | [Evidence that disappears](evidence.md#diagnosing) |
| Something is broken and you do not yet know what kind | [Final watch](final.md#diagnosing) |

For what happens inside a container or a node, such as `CrashLoopBackOff` or
`OOMKilled`, use underkube's
[symptom index](https://muratcanozdemir.github.io/underkube/symptoms.html).
