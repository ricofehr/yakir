## Context

`ansible/ansible-lint@v26.11.1` lets ansible-lint install `requirements.yml` through
`ansible-galaxy`, which needs `galaxy.ansible.com`. Galaxy has returned 503 for days. The four pinned
collections (`community.general` 12.2.0, `ansible.posix` 2.1.0, `kubernetes.core` 6.4.0,
`community.crypto` 3.1.0) are released from `github.com/ansible-collections/<name>`, and each release
tag's `galaxy.yml` carries the pinned version. `requirements.txt` already pins `ansible-core` and
`ansible-lint` for local runs. The cluster runners use GitHub's stock runner image: git, curl and
sudo, no python3, no shellcheck.

## Goals / Non-Goals

**Goals:** a green check means ansible-lint ran and passed; Galaxy outages don't turn it red; CI and
local runs use one command; both jobs on `yakir`.

**Non-Goals:** moving the verbatim release/archive workflow copies (they follow the shared files);
caching collections between runs; vendoring the collections into the repository.

## Decisions

- **Drop the action, run the tools directly.** `pip install -r requirements.txt` gives the same
  ansible-core/ansible-lint pair as a local venv, and `cd ansible && ansible-lint --offline` uses
  `ansible.cfg` (`collections_path`) like a local run. The copy of `.ansible-lint` and
  `requirements.yml` to the root goes away. Alternative kept out: keeping the action with a pre-step —
  it still runs its own install unless offline is forced through config, and keeps two code paths.
- **Fallback by commit SHA, not by tag.** Tags can move; `git+https://…,<sha>` cannot. The SHA table
  lives in `.github/scripts/install-collections.sh` next to the install logic.
- **Two version checks.** Each fallback line carries the version of its commit, and every run
  compares that table with `requirements.yml` before installing, so a bumped pin without a bumped
  commit fails while Galaxy is still up, not at the next outage. After either install path the
  version in `ansible/collections/.../MANIFEST.json` is compared with the pin (not
  `ansible-galaxy collection list`, which also searches other collection paths). Dependabot does
  not cover Galaxy collections, so bumps are manual.
- **Galaxy first, with a timeout.** Galaxy stays the primary source (it is what `requirements.yml`
  names); `--timeout 30` keeps a hanging Galaxy from holding the runner.
- **Runners.** `runs-on: yakir`, python 3.13 from `actions/setup-python` pinned by SHA (as in
  ai-factory), shellcheck v0.12.0 from its release tarball checked by sha256 (same pin as
  ai-factory). `timeout-minutes` on both jobs.

## Risks / Trade-offs

- [GitHub down as well] → the job fails red, which is right: nothing was linted.
- [Source tree differs from the Galaxy artifact (e.g. build-ignored files)] → only lint metadata and
  module argspecs matter to ansible-lint; the version check guards the version.
- [pip resolves unpinned transitive dependencies] → same as before (the action did the same); the
  direct tools are pinned.

## Follow-ups

- **Tag commits checked on every run.** The version column alone does not prove the commit; `git ls-remote --tags` of `refs/tags/<version>` (and its peeled `^{}` line) must equal the fallback commit, so a mistyped commit fails on every run instead of at the next Galaxy outage. It costs one request per collection to GitHub, which the fallback needs anyway.
- **Unreachable GitHub is reported as such.** The tag lookup retries twice (5 s, 10 s); when GitHub still cannot be reached, the error says so instead of reporting the tag as missing.
