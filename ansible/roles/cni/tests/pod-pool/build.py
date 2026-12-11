"""Build a playbook running the role's pod pool and guard tasks against the
mocked cluster states of cases.yml, each checked against its expected outcome.

The tasks are taken from the role as they are, minus the ones that call the
cluster: each case supplies what those would have registered.
"""

import sys

import yaml

POOL_TASKS = {
    "Keep the running pod pool, or take the cluster's pod CIDR on a fresh install",
    "Refuse to guess the pool of a running Cilium whose configuration cannot be read",
    "Check that every node's pod range lies inside the range reserved for pods",
}
POD_CIDR_TASK = "Refuse a pod CIDR that is not an IPv4 network"
CLUSTER_MODULE = "kubernetes.core.k8s_info"


def tasks_under_test(main_path, cilium_path):
    with open(main_path) as main:
        tasks = [t for t in yaml.safe_load(main) if t.get("name") == POD_CIDR_TASK]
    with open(cilium_path) as cilium:
        for task in yaml.safe_load(cilium):
            if task.get("name") not in POOL_TASKS:
                continue
            if "block" in task:
                task["block"] = [t for t in task["block"] if CLUSTER_MODULE not in t]
            tasks.append(task)
    if len(tasks) != 1 + len(POOL_TASKS):
        sys.exit("a task under test was renamed or removed: update build.py")
    return tasks


def play(case, tasks):
    failure = (
        "{{ ansible_failed_result.msg }} "
        "{{ ansible_failed_result.results | default([])"
        " | selectattr('failed', 'defined') | selectattr('failed')"
        " | map(attribute='msg') | join(' ') }}"
    )
    expect = case["expect"]
    if expect == "pass":
        verdict = ["not case_failed | default(false)"]
        if "pool" in case:
            verdict.append(f"cni_cilium_pool == {case['pool']!r}")
    else:
        verdict = ["case_failed | default(false)", f"{expect!r} in case_msg"]
    return {
        "name": case["name"],
        "hosts": "localhost",
        "gather_facts": False,
        "vars": case["vars"],
        "tasks": [
            {
                "name": "Run the tasks under test",
                "block": tasks,
                "rescue": [
                    {
                        "name": "Record the failure",
                        "ansible.builtin.set_fact": {
                            "case_failed": True,
                            "case_msg": failure,
                        },
                    }
                ],
            },
            {
                "name": f"Expect: {expect}",
                "ansible.builtin.assert": {
                    "that": verdict,
                    "fail_msg": (
                        "unexpected outcome: {{ case_msg | default('passed') }}"
                    ),
                    "success_msg": "as expected",
                },
            },
        ],
    }


def main(main_path, cilium_path, cases_path, out_path):
    tasks = tasks_under_test(main_path, cilium_path)
    with open(cases_path) as cases:
        plays = [play(case, tasks) for case in yaml.safe_load(cases)]
    with open(out_path, "w") as out:
        yaml.safe_dump(plays, out, sort_keys=False, width=1000)


if __name__ == "__main__":
    main(*sys.argv[1:5])
