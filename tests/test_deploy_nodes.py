"""Tests of deploy-nodes.py: the nodes file's checks and the inventory."""

import importlib.util
import pathlib
import unittest

SCRIPT = pathlib.Path(__file__).resolve().parent.parent / "deploy-nodes.py"
SPEC = importlib.util.spec_from_file_location("deploy_nodes", SCRIPT)
deploy_nodes = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(deploy_nodes)

INGRESS = "192.0.2.250"


def entry(host, role="worker", **extra):
    return {"host": host, "role": role, "interface": "eth0", "local_path_dir": "/srv/pvs", **extra}


def two_nodes():
    return {"nodes": [entry("192.0.2.10", "controlplane+worker", gpu=True), entry("192.0.2.11")]}


def names(mapping):
    return lambda node: mapping[node["host"]]


class CheckNodesTest(unittest.TestCase):
    def check(self, document):
        return deploy_nodes.check_nodes(document, "ops", INGRESS)

    def refused(self, document, message):
        with self.assertRaisesRegex(deploy_nodes.Refused, message):
            self.check(document)

    def test_two_nodes(self):
        nodes = self.check(two_nodes())
        self.assertEqual([n["role"] for n in nodes], ["controlplane+worker", "worker"])
        self.assertEqual(nodes[1]["ssh_user"], "ops")
        self.assertTrue(nodes[0]["gpu"])
        self.assertFalse(nodes[1]["gpu"])

    def test_trailing_slash_dropped(self):
        document = {"nodes": [entry("192.0.2.10", "controlplane+worker", local_path_dir="/srv/pvs/")]}
        self.assertEqual(self.check(document)[0]["local_path_dir"], "/srv/pvs")

    def test_worker_first(self):
        self.refused({"nodes": [entry("192.0.2.11"), entry("192.0.2.10", "controlplane+worker")]}, "first node")

    def test_two_control_planes(self):
        document = {"nodes": [entry("192.0.2.10", "controlplane+worker"), entry("192.0.2.11", "controlplane+worker")]}
        self.refused(document, "only one control plane")

    def test_duplicate_host(self):
        self.refused({"nodes": [entry("192.0.2.10", "controlplane+worker"), entry("192.0.2.10")]}, "listed twice")

    def test_ingress_is_a_host(self):
        self.refused({"nodes": [entry(INGRESS, "controlplane+worker")]}, "ingress-ip")

    def test_bad_values(self):
        cases = {
            "host is not an IPv4": entry("192.0.2.300", "controlplane+worker"),
            "role must be": entry("192.0.2.10", "master"),
            "interface name: 'eth0 x'": entry("192.0.2.10", "controlplane+worker", interface="eth0 x"),
            "absolute path": entry("192.0.2.10", "controlplane+worker", local_path_dir="srv"),
            "gpu must be": entry("192.0.2.10", "controlplane+worker", gpu="yes"),
            "not a user name": entry("192.0.2.10", "controlplane+worker", ssh_user="Root!"),
            "cannot read ssh_key": entry("192.0.2.10", "controlplane+worker", ssh_key="/nonexistent/key"),
            "unknown keys": entry("192.0.2.10", "controlplane+worker", disks=["sdb"]),
            "not an interface name": entry("192.0.2.10", "controlplane+worker", interface="eth0\n"),
            "absolute path:": entry("192.0.2.10", "controlplane+worker", local_path_dir="/srv/pvs\nx=1"),
        }
        for message, raw in cases.items():
            with self.subTest(message):
                self.refused({"nodes": [raw]}, message)

    def test_missing_key(self):
        self.refused({"nodes": [{"host": "192.0.2.10", "role": "controlplane+worker"}]}, "missing interface")

    def test_empty_file(self):
        for document in (None, {}, {"nodes": []}, {"nodes": "x"}):
            with self.subTest(document):
                self.refused(document, "non-empty list")


class NameNodesTest(unittest.TestCase):
    def setUp(self):
        self.nodes = deploy_nodes.check_nodes(two_nodes(), "ops", INGRESS)

    def test_names(self):
        named = deploy_nodes.name_nodes(self.nodes, names({"192.0.2.10": "cp", "192.0.2.11": "w1"}))
        self.assertEqual([n["name"] for n in named], ["cp", "w1"])

    def test_bad_hostname(self):
        with self.assertRaisesRegex(deploy_nodes.Refused, "not usable as a node name"):
            deploy_nodes.name_nodes(self.nodes, names({"192.0.2.10": "CP", "192.0.2.11": "w1"}))

    def test_duplicate_hostname(self):
        with self.assertRaisesRegex(deploy_nodes.Refused, "192.0.2.10, 192.0.2.11 have the same hostname"):
            deploy_nodes.name_nodes(self.nodes, names({"192.0.2.10": "box", "192.0.2.11": "box"}))


class AddNodeTest(unittest.TestCase):
    def setUp(self):
        self.nodes = deploy_nodes.check_nodes(two_nodes(), "ops", INGRESS)

    def test_ssh_failure_refused(self):
        def unreachable(node):
            raise deploy_nodes.Refused("cannot check")

        with self.assertRaisesRegex(deploy_nodes.Refused, "cannot check"):
            deploy_nodes.check_add_node(self.nodes, "192.0.2.11", unreachable)

    def test_new_worker(self):
        deploy_nodes.check_add_node(self.nodes, "192.0.2.11", lambda node: False)

    def test_refusals(self):
        cases = [
            ("192.0.2.99", False, "not a host of the nodes file"),
            ("192.0.2.10", False, "is the control plane"),
            ("192.0.2.11", True, "already a Kubernetes node"),
        ]
        for host, joined, message in cases:
            with self.subTest(host):
                with self.assertRaisesRegex(deploy_nodes.Refused, message):
                    deploy_nodes.check_add_node(self.nodes, host, lambda node, joined=joined: joined)


class InventoryTest(unittest.TestCase):
    def test_two_nodes(self):
        nodes = deploy_nodes.check_nodes(two_nodes(), "ops", INGRESS)
        deploy_nodes.name_nodes(nodes, names({"192.0.2.10": "cp", "192.0.2.11": "w1"}))
        inventory = deploy_nodes.render_inventory(nodes)
        self.assertIn(
            "[man01]\ncp ansible_host=192.0.2.10 ansible_user=ops ansible_python_interpreter=/usr/bin/python3 "
            "yakir_role=controlplane+worker yakir_interface=eth0 yakir_local_path_dir=/srv/pvs yakir_gpu=true\n",
            inventory,
        )
        self.assertTrue(
            inventory.endswith(
                "[nodes]\nw1 ansible_host=192.0.2.11 ansible_user=ops "
                "ansible_python_interpreter=/usr/bin/python3 yakir_role=worker "
                "yakir_interface=eth0 yakir_local_path_dir=/srv/pvs yakir_gpu=false\n"
            )
        )
        self.assertEqual(
            deploy_nodes.summary(nodes),
            "controlplane 192.0.2.10\naddress 192.0.2.10\naddress 192.0.2.11\n",
        )

    def single_host(self, *extra):
        args = deploy_nodes.parse_args(
            ["--inventory", "x", "--single-host", "192.0.2.10", "--interface", "br0"]
            + ["--local-path-dir", "/opt/k8s-pvs", "--ssh-user", "ops", "--ingress-ip", INGRESS, *extra]
        )
        nodes = deploy_nodes.check_nodes(deploy_nodes.load_document(args), args.ssh_user, args.ingress_ip)
        deploy_nodes.name_nodes(nodes, lambda node: "host1")
        return deploy_nodes.render_inventory(nodes)

    def test_single_host_flags_match_the_old_inventory(self):
        self.assertEqual(
            self.single_host(),
            "[man01]\nhost1 ansible_host=192.0.2.10 ansible_user=ops ansible_python_interpreter=/usr/bin/python3 "
            "yakir_role=controlplane+worker yakir_interface=br0 yakir_local_path_dir=/opt/k8s-pvs yakir_gpu=false\n"
            "\n[leader:children]\nman01\n\n[managers:children]\nman01\n\n[nodes]\n",
        )

    def test_single_host_gpu_and_key(self):
        key = str(SCRIPT)
        inventory = self.single_host("--gpu", "--ssh-key", key)
        self.assertIn(f" ansible_ssh_private_key_file={key} ", inventory)
        self.assertIn(" yakir_gpu=true\n", inventory)


if __name__ == "__main__":
    unittest.main()
