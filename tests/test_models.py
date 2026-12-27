"""Each model agrees with the output that the cluster printed."""

import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "src"))

from addresses import node_blocks, per_block, per_eks_node  # noqa: E402
from hpa import replicas_wanted, settled, simulate  # noqa: E402
from names import lookup, searches  # noqa: E402
from nat import run  # noqa: E402
from node import allocatable, eviction_order, gke_tiers  # noqa: E402
from scaling import scale  # noqa: E402
from spread import lose, why  # noqa: E402


def saved(name):
    return (ROOT / "k8s" / "out" / f"{name}.txt").read_text()


class AddressesTest(unittest.TestCase):
    def test_a_block_of_sixteen(self):
        for plugin, name in (("kindnet", "addresses"), ("cilium", "addresses_cilium")):
            running = int(re.search(r"(\d+) Running", saved(name))[1])
            self.assertEqual(per_block(28, plugin), running, plugin)

    def test_clouds(self):
        self.assertEqual(per_eks_node(3, 10), 29)
        self.assertEqual(node_blocks(16, 24), 256)
        self.assertEqual(node_blocks(24, 16), 0)


class HpaTest(unittest.TestCase):
    def test_the_saved_steps(self):
        printed = [int(n) for n in re.findall(r"^replicas: (\d+)$", saved("hpa"), re.M)]
        # The third number is the count held while nothing could be measured.
        self.assertEqual(printed, [settled(350), settled(900), settled(900), settled(0)])

    def test_the_exercise(self):
        self.assertEqual(settled(350, percent=70), 3)

    def test_a_limit_hides_demand(self):
        self.assertEqual([row[2] for row in simulate(lambda _: 350, 1)][:3], [1, 2, 4])

    def test_pods_that_are_starting_damp_the_next_step(self):
        self.assertEqual(replicas_wanted(2, 1, 200, 100), 2)


class NodeTest(unittest.TestCase):
    def test_the_saved_evictions(self):
        pods = [("quiet", 100, 0, 0), ("modest", 150, 160, 0), ("greedy", 330, 50, 0)]
        self.assertIn(f"{eviction_order(pods)[0]}: Evicted", saved("reserve"))
        pods[2] = ("greedy", 330, 360, 0)  # the exercise
        self.assertEqual(eviction_order(pods)[0], "quiet")

    def test_the_published_examples(self):
        # AKS's page: 8 GB and 30 Pods reserve 650 MB; 4 GB and 70 Pods, a quarter.
        self.assertEqual(8000 - allocatable("AKS", 8000, 30), 650 + 100)
        self.assertEqual(4000 - allocatable("AKS", 4000, 70), 1000 + 100)
        self.assertEqual(gke_tiers(16 * 1024), 1024 + 819 + 819)


class NatTest(unittest.TestCase):
    def test_the_saved_counts(self):
        counts = dict(re.findall(r"^30 (.+?):\s+(\d+) of 30 answered$", saved("egress"), re.M))
        self.assertEqual(run(30, 10, seconds=1)[1], int(counts["connections, held open"]))
        # This kernel takes a finished connection's port back: no hold.
        self.assertEqual(run(1, 10, hold=0, lasts=0, seconds=30)[1], int(counts["connections, one at a time"]))

    def test_a_held_port_runs_out(self):
        self.assertEqual(run(50, 1024, nodes=3, hold=0)[2], 0)
        self.assertGreater(run(50, 1024, nodes=3, hold=120)[2], 0)


class NamesTest(unittest.TestCase):
    def test_the_saved_lookups(self):
        exists = {"app.first-watch.svc.cluster.local", "api.shop.example"}
        blocks = dict(re.findall(r"^# (\S+): resolved\n((?:  .*\n)+)", saved("names"), re.M))
        self.assertEqual(len(blocks), 4)
        for name, block in blocks.items():
            asked = lookup(name, exists, searches("first-watch"))
            self.assertEqual(asked, re.findall(r"^  (\S+) +A=", block, re.M), name)
            self.assertIn(f"queries: {2 * len(asked)}\n", block)


class SpreadTest(unittest.TestCase):
    def test_the_replacement_is_held_back(self):
        running, pending = lose(3)
        self.assertEqual((sum(running.values()), pending), (2, 1))
        self.assertIn(why(pending), saved("lose_zone"))

    def test_rules_that_let_it_start(self):
        for rule in ({"honor_taints": True}, {"schedule_anyway": True}, {"max_skew": 2}):
            self.assertEqual(lose(3, **rule)[1], 0, rule)


class ScalingTest(unittest.TestCase):
    def test_the_saved_steps(self):
        printed = re.findall(r"fake nodes: (\d+), running: (\d+), pending: (\d+)", saved("scaling"))
        for replicas, expected in zip((3, 9, 0), printed, strict=True):
            self.assertEqual(scale(replicas, 1500, 4000, 3, 100), tuple(map(int, expected)))

    def test_a_pod_larger_than_a_node_adds_none(self):
        self.assertEqual(scale(2, 5000, 4000, 3), (0, 0, 2))


if __name__ == "__main__":
    unittest.main()
