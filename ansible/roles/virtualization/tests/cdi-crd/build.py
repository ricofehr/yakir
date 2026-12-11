"""Build a playbook running the role's CDI CRD filter and its assert against
the operator manifests of cases.yml, each checked against its expected outcome.

The tasks are taken from the role as they are. Each case gives the documents of
an operator manifest, the retired versions, and what the run must do.
"""

import sys

import yaml

TASKS = {
    "Leave out the CDI CRD versions the operator retires",
    "Refuse a CDI operator manifest whose CRD is not the expected one",
}


def tasks_under_test(tasks_path):
    with open(tasks_path) as source:
        tasks = [t for t in yaml.safe_load(source) if t.get("name") in TASKS]
    if len(tasks) != len(TASKS):
        sys.exit("a task under test was renamed or removed: update build.py")
    return tasks


def verdict(case):
    if case["expect"] != "pass":
        return ["case_failed | default(false)", f"{case['expect']!r} in case_msg"]
    applied = "virtualization_cdi_operator_documents"
    return [
        "not case_failed | default(false)",
        f"{applied} | length == {case['documents']}",
        f"({applied} | first).kind == 'CustomResourceDefinition'",
        f"({applied} | first).spec.versions | map(attribute='name') | list"
        f" == {case['versions']!r}",
    ]


def play(case, tasks, vars_path):
    failure = "{{ ansible_failed_result.msg }}"
    return {
        "name": case["name"],
        "hosts": "localhost",
        "gather_facts": False,
        "vars_files": [vars_path],
        "tasks": [
            {
                "name": "Run the tasks under test",
                # Block variables outrank the role's vars file, play variables do not.
                "vars": dict(
                    case.get("vars", {}),
                    virtualization_manifest={
                        "cdi_operator": yaml.safe_dump_all(
                            case["manifest"], sort_keys=False
                        )
                    },
                ),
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
                "name": f"Expect: {case['expect']}",
                "ansible.builtin.assert": {
                    "that": verdict(case),
                    "fail_msg": (
                        "unexpected outcome: {{ case_msg | default('passed') }}"
                    ),
                    "success_msg": "as expected",
                },
            },
        ],
    }


def main(tasks_path, vars_path, cases_path, out_path):
    tasks = tasks_under_test(tasks_path)
    with open(cases_path) as cases:
        plays = [play(case, tasks, vars_path) for case in yaml.safe_load(cases)]
    with open(out_path, "w") as out:
        yaml.safe_dump(plays, out, sort_keys=False, width=1000)


if __name__ == "__main__":
    main(*sys.argv[1:5])
