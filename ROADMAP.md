# Roadmap

One small app, run locally. EKS and GKE first; AKS later. No cloud accounts.
Each chapter: build, break, read the evidence, compare the clouds.
Tools and labels not yet checked against documentation are marked *to check*.

| Stage | Chapter | Locally | Cloud difference | Label |
|---|---|---|---|---|
| Deck | 1. The ship (**written**) | three-node kind, app, registry | the managed control plane | Described |
| Aboard | 2. Images | push, pull, break authentication | ECR, Artifact Registry | Imitated, *to check* |
| | 3. Pod addresses (**written**) | two network plugins, run out of addresses | VPC CNI, Dataplane V2 | Real and Imitated |
| | 4. Traffic in (**written**) | cloud-provider-kind, Gateway API | load balancers, health checks | Imitated |
| Identity | 5. Workload identity (**next**) | verify a service account token | EKS and GKE identity | Real token, imitated exchange, *to check* |
| Keeping | 6. Storage and zones | zone labels, a stranded volume | zonal disks | Imitated, *to check* |
| Growing | 7. Node autoscaling | Karpenter or Cluster Autoscaler with KWOK | node pools, quotas | Real autoscaler, fake nodes, *to check* |
| | 8. Losing a zone | cut off a node, `tc netem` | cross-zone behaviour and cost | Imitated |
| Watch | 9. Upgrades | upgrade nodes under load | upgrade policies | Real drain, described policy |
| | 10. Final watch | a broken cluster, no hints | clues that exist only on a cloud | Mixed |

Chapter 3 is the test of the format: if the local version teaches too little
about the cloud difference, change the format before writing more.
