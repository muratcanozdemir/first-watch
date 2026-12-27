# The way out

**Question:** when a Pod calls something outside the cluster, whose address does
it use, and how many calls can it make at once?

A Pod's address means nothing outside the cluster, so it is rewritten on the way
out, usually to the node's address or to a NAT gateway's. The rewriting needs a
source port for each connection, and there are only so many.
[Traffic in](traffic.md) was about who the Pod sees; this is who the others see.

## Build it

`make up V=egress` makes a cluster with two workers. The experiment starts a
server in a container outside it, and then gives one node only ten source ports
for that server.

```sh
{{#include ../k8s/egress.sh}}
```

```text
{{#include ../k8s/out/egress.txt}}
```

The server never sees a Pod. An allow-list on it has to name every node's
address, and a new node has a new one, unless all of them leave through one
gateway with a fixed address.

Ten ports meant ten connections at once, and the other twenty timed out. Nothing
in the cluster reported it: no event, no log, only the caller's time-out. One
connection used thirty times needed one port.

The thirty connections made one at a time all got through, because this node's
kernel takes back the port of a finished connection when it has no other. **Do
not expect that of a cloud's NAT.** Google's, for one, keeps the port for 30 or
120 seconds after the connection closes, so a service that opens a new
connection for each request can run out with few of them open. kind cannot show
this; the model below can.

## Try it

A model of one destination. `rate` is new connections a second for the whole
cluster, `lasts` how long each is open, `hold` how long a closed one keeps its
port.

```python,demo
from nat import run

rate = 50       # 1..500
ports = 1024    # 64..4096
nodes = 3       # 1..20
lasts = 1       # 0..30
hold = 120      # 0..120

peak, made, failed = run(rate, ports, nodes, lasts, hold)
print(f"most ports in use on a node: {peak} of {ports}")
print(f"failed in ten minutes: {failed} of {made + failed} ({100 * failed // (made + failed)}%)")
```

Set `hold = 0`: the same load needs a few dozen ports. Put it back and try more
`nodes`, then more `ports`.

## On the clouds

**Real** address rewriting by the node; **Imitated** outside server and port
limit. The gateways are **Described**.

| | EKS | GKE | AKS |
|---|---|---|---|
| What the outside sees | the node's or the NAT gateway's address | the node's or Cloud NAT's address | by default, the load balancer's |
| Inside the cloud network | with the VPC CNI's default, the node's address for destinations outside the VPC | a set of private ranges keeps the Pod's address | with overlay networking, the node's address for anything outside the Pod range |
| Ports to one destination | a NAT gateway: 55,000 connections at once for each of its addresses | Cloud NAT: 64 ports for each VM unless you change it | the load balancer: 1,024 for each node in a pool of up to 50 |
| Running out | add addresses, or gateways | raise the ports per VM, or add addresses | set the ports per node, add addresses, or use a NAT gateway |

Reusing connections helps on all three.

Sources: [EKS and SNAT](https://docs.aws.amazon.com/eks/latest/userguide/external-snat.html),
[AWS NAT gateways](https://docs.aws.amazon.com/vpc/latest/userguide/nat-gateway-basics.html),
[GKE IP masquerade](https://docs.cloud.google.com/kubernetes-engine/docs/concepts/ip-masquerade-agent),
[Cloud NAT ports](https://docs.cloud.google.com/nat/docs/ports-and-addresses),
[AKS overlay networking](https://learn.microsoft.com/en-us/azure/aks/concepts-network-azure-cni-overlay),
[AKS outbound ports](https://learn.microsoft.com/en-us/azure/aks/configure-load-balancer-standard).

## Diagnosing

For calls to an outside service that time out now and then:

1. Does the service refuse you? Ask which address it saw, and check its
   allow-list.
2. Do the failures rise with load, to one destination, while others work? Suspect
   ports.
3. Read the NAT's or load balancer's metrics for failed or dropped connections.
4. Count new connections a second. Does the client reuse them?

## Change one thing

In `egress.sh`, send the thirty held connections to two ports of the server:
`connect held 8080,8083`. The node still has ten ports. Predict how many are
answered.
