# Status

As of 2026-12-26: all ten chapters are written and published at
<https://muratcanozdemir.github.io/first-watch/>, comparing EKS, GKE and AKS.

| Chapter | What you do locally |
|---|---|
| 1. The ship | Remove the scheduler and read the silence |
| 2. Images | Log in to a registry as the Pod, then as the node |
| 3. Pod addresses | Run out of addresses under `kindnet` and Cilium |
| 4. Traffic in | `LoadBalancer` and Gateway API |
| 5. Workload identity | Verify a real service account token |
| 6. Storage and zones | Strand a volume in a zone |
| 7. Node autoscaling | Scale fake nodes up, to the limit, and back down |
| 8. Losing a zone | Freeze a node with traffic running |
| 9. Upgrades | Upgrade kubelets from 1.36 to 1.37 under load |
| 10. Final watch | Diagnose four faults |

## Before you rely on it

- **No cloud runs.** Nothing ran on EKS, GKE or AKS. The comparisons come from
  the providers' documentation. Its figures and main claims were compared with
  the page text on 2026-12-26.
- **Azure zone traffic.** The documentation says it is free. Azure's retail price
  API still lists inter-zone meters at $0.01 per GB in some regions.
- **Stand-ins.** The load balancer, the extra nodes, the disk and the token
  exchange are imitations, and each chapter says so.
- **Autoscaler.** Its `kwok` provider moved to
  `kubernetes-sigs/cluster-autoscaler` on 2026-07-31. Chapter 7 pins 1.36.2, so
  an upgrade may need the new home. It also needs CSI-aware scheduling turned
  off.
- **Exercises.** All ten "Change one thing" exercises were run on 2026-12-26.
  They are not part of CI.

## Worth a look

- **Cached images** ([chapter 2](doc/images.md)). A Pod without the pull Secret
  is refused an image that was fetched with one, although it is on the node. If
  the node fetched it with its own credential, any Pod on that node can use it.
- **Zone loss** ([chapter 8](doc/zones.md)). A strict zone spread rule stops the
  replacement Pod from starting when a zone is lost.
