"""How a HorizontalPodAutoscaler follows a load. A model of its rule for CPU
utilisation, with the default limits on how fast it moves."""

import math


def replicas_wanted(current, ready, usage, target, tolerance=0.1):
    """usage and target are millicores for one Pod; usage is the ready Pods' average."""
    ratio = usage / target
    if ratio > 1:
        # Pods that are not ready yet are assumed to use nothing, which damps a
        # scale-up that is already under way.
        ratio = usage * ready / current / target
        if ratio <= 1 + tolerance:
            return current
        return math.ceil(current * ratio)
    return current if ratio >= 1 - tolerance else math.ceil(ready * ratio)


def simulate(load, minutes, request=200, limit=200, percent=50, max_replicas=6,
             start=0, window=300, period=15):
    """load(seconds) is the work there is, in millicores. start is how long a Pod
    takes to be ready, window the scale-down stabilisation. Returns one
    (seconds, load, replicas, ready) for each pass, starting from one Pod."""
    pods = [0]  # when each Pod is ready
    recent = []  # (seconds, wanted), for the scale-down window
    history = []
    for now in range(0, minutes * 60 + 1, period):
        current = len(pods)
        ready = sum(at <= now for at in pods)
        history.append((now, load(now), current, ready))
        if not ready:
            continue
        usage = min(limit, load(now) / ready)  # a limit hides the rest of the demand
        wanted = replicas_wanted(current, ready, usage, request * percent / 100)
        wanted = max(1, min(wanted, max_replicas, max(2 * current, current + 4)))
        recent = [(at, n) for at, n in recent if now - at < window] + [(now, wanted)]
        if wanted < current:
            wanted = min(current, max(n for _, n in recent))
        if wanted > current:
            pods += [now + max(start, period)] * (wanted - current)
        else:
            del pods[wanted:]
    return history


def settled(load, **settings):
    """The number of Pods after a long time under a steady load."""
    return simulate(lambda _: load, 30, **settings)[-1][2]
