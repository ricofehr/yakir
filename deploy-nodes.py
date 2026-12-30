#!/usr/bin/env python3
"""Check the cluster's nodes and write the Ansible inventory.

Called by deploy-to-baremetal, with the deployment's virtualenv (PyYAML comes
with Ansible). The nodes come from a nodes file, or from the single-host flags
as a one-node list: both take the same checks and the same inventory. Each node
is named after the hostname read on it over SSH.

On success it prints, one per line, ``controlplane <address>`` and ``address
<address>`` for every node, for the shell script's own checks. On a refusal it prints why on stderr and exits 2.
"""

import argparse
import ipaddress
import os
import re
import shlex
import subprocess
import sys

import yaml

CONTROLPLANE = "controlplane+worker"
WORKER = "worker"
KEYS = {"host", "role", "interface", "local_path_dir", "gpu", "ssh_user", "ssh_key"}
REQUIRED = ("host", "role", "interface", "local_path_dir")
INTERFACE = re.compile(r"^[A-Za-z0-9_.-]{1,15}$")
PATH = re.compile(r"^/[A-Za-z0-9._/-]+$")
USER = re.compile(r"^[a-z_][a-z0-9_-]*$")
NODE_NAME = re.compile(r"^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$")
KUBELET_CONF = "/etc/kubernetes/kubelet.conf"


class Refused(Exception):
    """A value the deployment cannot use; the message says which and why."""


def is_ipv4(value):
    try:
        ipaddress.IPv4Address(value)
    except ValueError:
        return False
    return True


def check_node(index, raw, default_user):
    """Return the node of entry ``index`` with its defaults filled in."""
    where = f"node {index + 1}"
    if not isinstance(raw, dict):
        raise Refused(f"{where}: an entry is a mapping of host, role, interface, local_path_dir")
    unknown = sorted(set(raw) - KEYS)
    if unknown:
        raise Refused(f"{where}: unknown keys {', '.join(unknown)}")
    missing = [key for key in REQUIRED if key not in raw]
    if missing:
        raise Refused(f"{where}: missing {', '.join(missing)}")
    host = str(raw["host"])
    where = f"node {index + 1} ({host})"
    if not is_ipv4(host):
        raise Refused(f"{where}: host is not an IPv4 address")
    if raw["role"] not in (CONTROLPLANE, WORKER):
        raise Refused(f"{where}: role must be {CONTROLPLANE} or {WORKER}, not '{raw['role']}'")
    if not INTERFACE.fullmatch(str(raw["interface"])):
        raise Refused(f"{where}: not an interface name: '{raw['interface']}'")
    # Compared with the host's mount points as is: no trailing slash.
    path = str(raw["local_path_dir"]).rstrip("/")
    if not PATH.fullmatch(path):
        raise Refused(f"{where}: local_path_dir must be an absolute path: '{raw['local_path_dir']}'")
    gpu = raw.get("gpu", False)
    if not isinstance(gpu, bool):
        raise Refused(f"{where}: gpu must be true or false")
    user = str(raw.get("ssh_user", default_user))
    if not USER.fullmatch(user):
        raise Refused(f"{where}: not a user name: '{user}'")
    key = raw.get("ssh_key", "")
    if key:
        key = os.path.abspath(os.path.expanduser(str(key)))
        if not os.access(key, os.R_OK) or not PATH.fullmatch(key):
            raise Refused(f"{where}: cannot read ssh_key {key}")
    return {
        "host": host,
        "role": raw["role"],
        "interface": str(raw["interface"]),
        "local_path_dir": path,
        "gpu": gpu,
        "ssh_user": user,
        "ssh_key": key,
    }


def check_nodes(document, default_user, ingress_ip):
    """Return the checked nodes of a nodes file's content."""
    if not isinstance(document, dict) or not isinstance(document.get("nodes"), list) or not document["nodes"]:
        raise Refused("the nodes file must hold a non-empty list under 'nodes'")
    nodes = [check_node(i, raw, default_user) for i, raw in enumerate(document["nodes"])]
    if nodes[0]["role"] != CONTROLPLANE:
        raise Refused(f"the first node must be the control plane ({CONTROLPLANE}), not {nodes[0]['host']}")
    extra = [node["host"] for node in nodes[1:] if node["role"] == CONTROLPLANE]
    if extra:
        raise Refused(f"only one control plane is supported: {', '.join(extra)} must be {WORKER}")
    hosts = [node["host"] for node in nodes]
    duplicates = sorted({host for host in hosts if hosts.count(host) > 1})
    if duplicates:
        raise Refused(f"hosts listed twice: {', '.join(duplicates)}")
    if ingress_ip in hosts:
        raise Refused(f"--ingress-ip must be a second address of the control plane, not a node's host ({ingress_ip})")
    return nodes


def name_nodes(nodes, read_hostname):
    """Add each node's name, read by ``read_hostname(node)``, and check them."""
    for node in nodes:
        name = read_hostname(node)
        if not NODE_NAME.fullmatch(name):
            raise Refused(
                f"the hostname of {node['host']} is not usable as a node name "
                f"(lowercase letters, digits and '-'): '{name}'"
            )
        node["name"] = name
    names = [node["name"] for node in nodes]
    for name in sorted({name for name in names if names.count(name) > 1}):
        same = ", ".join(node["host"] for node in nodes if node["name"] == name)
        raise Refused(f"{same} have the same hostname '{name}': node names must be unique")
    return nodes


def check_add_node(nodes, add_node, is_joined):
    """Refuse an --add-node host that is not a worker of the file or already joined."""
    match = [node for node in nodes if node["host"] == add_node]
    if not match:
        raise Refused(f"--add-node {add_node} is not a host of the nodes file")
    if match[0]["role"] != WORKER:
        raise Refused(f"--add-node {add_node} is the control plane: only workers are added")
    if is_joined(match[0]):
        raise Refused(f"--add-node {add_node} already has {KUBELET_CONF}: it is already a Kubernetes node")


def host_line(node):
    fields = [
        node["name"],
        f"ansible_host={node['host']}",
        f"ansible_user={node['ssh_user']}",
        "ansible_python_interpreter=/usr/bin/python3",
    ]
    if node["ssh_key"]:
        fields.append(f"ansible_ssh_private_key_file={node['ssh_key']}")
    fields += [
        f"yakir_role={node['role']}",
        f"yakir_interface={node['interface']}",
        f"yakir_local_path_dir={node['local_path_dir']}",
        f"yakir_gpu={str(node['gpu']).lower()}",
    ]
    return " ".join(fields)


def render_inventory(nodes):
    """The inventory: the control plane is man01, leader and the only manager."""
    lines = ["[man01]", host_line(nodes[0]), "", "[leader:children]", "man01", ""]
    lines += ["[managers:children]", "man01", "", "[nodes]"]
    lines += [host_line(node) for node in nodes[1:]]
    return "\n".join(lines) + "\n"


def summary(nodes):
    lines = [f"controlplane {nodes[0]['host']}"]
    lines += [f"address {node['host']}" for node in nodes]
    return "\n".join(lines) + "\n"


def ssh(node, ssh_params, command):
    argv = ["ssh", *shlex.split(ssh_params)]
    if node["ssh_key"]:
        argv += ["-i", node["ssh_key"]]
    argv += [f"{node['ssh_user']}@{node['host']}", command]
    # ssh's own errors (host key changed, key refused) reach the terminal.
    return subprocess.run(argv, stdout=subprocess.PIPE, text=True, check=False)


def ssh_hostname(ssh_params):
    def read(node):
        result = ssh(node, ssh_params, "hostname -s")
        if result.returncode != 0:
            raise Refused(f"cannot read the hostname of {node['ssh_user']}@{node['host']} over SSH")
        return result.stdout.strip()

    return read


def ssh_is_joined(ssh_params):
    def joined(node):
        result = ssh(node, ssh_params, f"test -e {KUBELET_CONF}")
        if result.returncode not in (0, 1):
            raise Refused(f"cannot check {node['ssh_user']}@{node['host']} over SSH")
        return result.returncode == 0

    return joined


def parse_args(argv):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--inventory", required=True)
    parser.add_argument("--nodes-file")
    parser.add_argument("--single-host")
    parser.add_argument("--interface")
    parser.add_argument("--local-path-dir")
    parser.add_argument("--ssh-user", required=True)
    parser.add_argument("--ssh-key", default="")
    parser.add_argument("--gpu", action="store_true")
    parser.add_argument("--ingress-ip", required=True)
    parser.add_argument("--add-node")
    parser.add_argument("--ssh-params", default="")
    return parser.parse_args(argv)


def load_document(args):
    if args.nodes_file:
        with open(args.nodes_file, encoding="utf-8") as stream:
            return yaml.safe_load(stream)
    node = {
        "host": args.single_host,
        "role": CONTROLPLANE,
        "interface": args.interface,
        "local_path_dir": args.local_path_dir,
        "gpu": args.gpu,
    }
    if args.ssh_key:
        node["ssh_key"] = args.ssh_key
    return {"nodes": [node]}


def main(argv):
    args = parse_args(argv)
    try:
        nodes = check_nodes(load_document(args), args.ssh_user, args.ingress_ip)
        if args.add_node:
            check_add_node(nodes, args.add_node, ssh_is_joined(args.ssh_params))
        name_nodes(nodes, ssh_hostname(args.ssh_params))
    except (Refused, OSError, yaml.YAMLError) as error:
        print(error, file=sys.stderr)
        return 2
    with open(args.inventory, "w", encoding="utf-8") as stream:
        stream.write(render_inventory(nodes))
    sys.stdout.write(summary(nodes))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
