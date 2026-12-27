"""Where a replacement Pod may go when a zone is lost. A model of one
scheduler rule, topology spread over zones, with one worker in each zone."""

ZONES = "abc"


def place(running, lost, honor_taints=False, schedule_anyway=False, max_skew=1):
    """running maps a zone to its Pods that still count. Returns the zones that
    may take one more Pod."""
    healthy = [z for z in ZONES if z != lost]
    if schedule_anyway:  # the spread only ranks the nodes
        least = min(running[z] for z in healthy)
        return [z for z in healthy if running[z] == least]
    # Under the default nodeTaintsPolicy, Ignore, the lost zone still counts.
    counted = healthy if honor_taints else ZONES
    fewest = min(running[z] for z in counted)
    return [z for z in healthy if running[z] + 1 - fewest <= max_skew]


def lose(replicas, lost="b", **rule):
    """Spread the replicas, lose a zone, and replace its Pods one at a time.
    Returns the Pods in each zone and how many stay Pending."""
    running = {z: len(range(i, replicas, len(ZONES))) for i, z in enumerate(ZONES)}
    homeless, running[lost], pending = running[lost], 0, 0
    for _ in range(homeless):
        fits = place(running, lost, **rule)
        if fits:
            running[min(fits, key=running.get)] += 1
        else:
            pending += 1
    return running, pending


def why(pending):
    """The scheduler's message for the lab's four nodes: the control plane and
    the lost worker are tainted, and the other two break the spread."""
    if not pending:
        return ""
    return ("0/4 nodes are available: 2 node(s) didn't match pod topology spread "
            "constraints, 2 node(s) had untolerated taint(s).")
