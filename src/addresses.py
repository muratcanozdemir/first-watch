"""How many Pods get an address. A model of three rules, not of any plugin's
code."""

# Addresses of a node's block that the plugin keeps for itself, beyond the
# first and the last: kindnet's gateway; Cilium's router and health check.
KEPT = {"kindnet": 1, "cilium": 2}


def per_block(mask, plugin):
    """Pods that one node's block of the given prefix length can serve."""
    return max(0, 2 ** (32 - mask) - 2 - KEPT[plugin])


def per_eks_node(interfaces, addresses):
    """The EKS VPC CNI's limit on Pods, without prefix delegation."""
    return interfaces * (addresses - 1) + 2


def node_blocks(range_mask, node_mask):
    """Nodes that a cluster's Pod range can give a block to."""
    return 2 ** (node_mask - range_mask) if node_mask >= range_mask else 0
