"""What a node keeps for itself, by each provider's published rule, and which
Pod the kubelet evicts first when memory runs short."""

EVICTION = 100  # MiB that all three leave free before the kubelet evicts


def gke_tiers(capacity):
    """GKE's sliding percentages, for a node of capacity MiB."""
    if capacity < 1024:
        return 255
    reserved, left = 0, capacity
    for size, percent in ((4, 25), (4, 20), (8, 10), (112, 6), (None, 2)):
        part = left if size is None else min(left, size * 1024)
        reserved += part * percent // 100
        left -= part
    return reserved


def reserved(provider, capacity, max_pods):
    """MiB reserved for the system, without the eviction threshold."""
    if provider == "EKS":
        return 11 * max_pods + 255
    if provider == "GKE":  # new enough versions, Container-Optimized OS
        return min(gke_tiers(capacity), 15 * max_pods + 500)
    return min(20 * max_pods + 50, capacity // 4)  # AKS 1.29 and later


def allocatable(provider, capacity, max_pods):
    return capacity - reserved(provider, capacity, max_pods) - EVICTION


def eviction_order(pods):
    """pods are (name, used, request, priority). The kubelet evicts first those
    that use more than they asked for, then the lowest priority, then the
    furthest above the request."""
    def rank(pod):
        _, used, request, priority = pod
        return (used <= request, priority, request - used)

    return [pod[0] for pod in sorted(pods, key=rank)]
