"""How many nodes a group adds for Pods that do not fit. A model of one
autoscaler rule for identical Pods, one group and CPU requests only."""


def scale(replicas, request, node_cpu, max_nodes, daemons=0):
    """CPU is in millicores; daemons is what DaemonSets request on each node.
    Returns the nodes, the Pods running and the Pods Pending, starting from no
    nodes."""
    per_node = max(0, node_cpu - daemons) // request
    if not per_node:  # a new node would not take the Pod, so none is added
        return 0, 0, replicas
    nodes = min(max_nodes, -(-replicas // per_node))
    running = min(replicas, nodes * per_node)
    return nodes, running, replicas - running
