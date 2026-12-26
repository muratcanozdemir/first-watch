# Roadmap

One small app, run locally. EKS and GKE first; AKS later. No cloud accounts.
Each chapter: build, break, read the evidence, compare the clouds.
All ten chapters are written. AKS is not covered yet.

| Stage | Chapter | Locally | Cloud difference | Label |
|---|---|---|---|---|
| Deck | 1. The ship (**written**) | three-node kind, app, registry | the managed control plane | Described |
| Aboard | 2. Images (**written**) | push, pull, break authentication | ECR, Artifact Registry | Imitated |
| | 3. Pod addresses (**written**) | two network plugins, run out of addresses | VPC CNI, Dataplane V2 | Real and Imitated |
| | 4. Traffic in (**written**) | cloud-provider-kind, Gateway API | load balancers, health checks | Imitated |
| Identity | 5. Workload identity (**written**) | verify a service account token | EKS and GKE identity | Real token, imitated exchange |
| Keeping | 6. Storage and zones (**written**) | zone labels, a stranded volume | zonal disks | Imitated |
| Growing | 7. Node autoscaling (**written**) | Cluster Autoscaler with KWOK | node pools, quotas | Real autoscaler, fake nodes |
| | 8. Losing a zone (**written**) | cut off a node, `tc netem` | cross-zone behaviour and cost | Imitated |
| Watch | 9. Upgrades (**written**) | upgrade nodes under load | upgrade policies | Real drain, described policy |
| | 10. Final watch (**written**) | a broken cluster, no hints | clues that exist only on a cloud | Mixed |

## Not done

- AKS.
- Nothing has been run on a real cloud; the cloud comparisons come from the
  providers' documentation.
