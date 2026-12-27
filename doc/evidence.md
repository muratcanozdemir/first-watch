# Evidence that disappears

**Question:** what can you still read after the Pod, or its node, has gone?

A container's log is a file on its node. An event is an object that expires.
Neither waits for you to come and look.

## Build it

`make up V=evidence` makes two workers, and an API server that keeps events for
one minute instead of an hour. `make outputs V=evidence` runs this, which takes a
few minutes:

```sh
{{#include ../k8s/evidence.sh}}
```

```text
{{#include ../k8s/out/evidence.txt}}
```

`kubectl logs` asks the node. With the Pod deleted there is nothing to ask for,
and with the node gone there is nobody to ask, in the case where you most want to
know what the program said last. The events went by themselves.

The copy survived because it left the node as it was written. It is only as
complete as the last moment before the node was lost: a line not yet read, or
read and not yet delivered, goes with the machine. This shipper is a sketch. It
forgets its place if it restarts, ignores rotation, and its store keeps
everything in one Pod's memory.

## On the clouds

**Imitated.** The log files and the expiry are real. The shipper and the store
stand in for a cloud's logging agent and service.

| | EKS | GKE | AKS |
|---|---|---|---|
| Container logs | not collected until you install an agent, such as the CloudWatch Observability add-on | collected into Cloud Logging by default | on AKS Standard, not collected until you enable monitoring |
| Cluster events | not covered here | removed from the cluster after an hour, and copied to Cloud Logging, on a best-effort basis | collected with monitoring |
| Kept for | what you set on the log group | 30 days in the default bucket, unless you change it | what you set on the workspace |

Collecting is one decision, keeping is another, and being allowed to read is a
third. Settle all three before the failure you will want them for.

Sources: [CloudWatch Observability add-on](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/install-CloudWatch-Observability-EKS-addon.html),
[GKE logs](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/about-logs),
[Cloud Logging retention](https://docs.cloud.google.com/logging/quotas),
[AKS monitoring](https://learn.microsoft.com/en-us/azure/aks/monitor-aks),
[Container insights](https://learn.microsoft.com/en-us/azure/azure-monitor/containers/container-insights-overview),
[logging architecture](https://kubernetes.io/docs/concepts/cluster-administration/logging/).

## Diagnosing

When you are asked what happened before a Pod vanished:

1. `kubectl logs --previous` covers a container that restarted in a Pod that
   still exists, and no more than that.
2. `kubectl get events` soon, or not at all. Save them with the report.
3. Search the collected logs by Pod name and time. If there are none, find out
   whether they were never collected, have expired, or are hidden from you.

## Change one thing

In `evidence.sh`, make the talker write its line and then exit, by replacing
`sleep 3600` with `exit 1`, and give it `--restart=Never`. The script waits for
`Ready`, so change that wait to
`--for=jsonpath='{.status.phase}'=Failed`. Predict what `kubectl logs` says while
the Pod still exists.
