"""Source ports for connections to one destination. A model: each node may use
so many ports, and keeps one for a while after its connection has closed."""


def run(rate, ports, nodes=1, lasts=1, hold=120, seconds=600):
    """rate new connections a second, spread over the nodes, each open for lasts
    seconds; hold is how long a closed one keeps its port. Returns the most
    ports one node used, and how many connections it made and could not make."""
    busy = []  # (second the port is free again, how many)
    peak = made = failed = 0
    for now in range(seconds):
        busy = [(free, n) for free, n in busy if free > now]
        used = sum(n for _, n in busy)
        # one node's share of the new connections this second
        new = (now + 1) * rate // nodes - now * rate // nodes
        got = min(new, ports - used)
        if got:
            busy.append((now + lasts + hold, got))
        made += got
        failed += new - got
        peak = max(peak, used + got)
    return peak, made, failed
