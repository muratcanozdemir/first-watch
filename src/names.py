"""Which DNS queries one lookup makes. A model of the Linux resolver's search
list, as glibc applies it to the resolv.conf that the kubelet writes."""

CLUSTER = "cluster.local"


def searches(namespace, node=()):
    """A Pod's search list: the cluster's three, then whatever the node has."""
    return [f"{namespace}.svc.{CLUSTER}", f"svc.{CLUSTER}", CLUSTER, *node]


def tried(name, search, ndots=5):
    """The names asked for, in order, when none of them exists."""
    if name.endswith("."):
        return [name[:-1]]
    candidates = [f"{name}.{suffix}" for suffix in search]
    return [name, *candidates] if name.count(".") >= ndots else [*candidates, name]


def lookup(name, exists, search, ndots=5):
    """The names asked for until one exists. Each costs two queries, A and AAAA."""
    asked = []
    for candidate in tried(name, search, ndots):
        asked.append(candidate)
        if candidate in exists:
            break
    return asked
