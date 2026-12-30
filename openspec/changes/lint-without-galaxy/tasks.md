## 1. Collections without Galaxy

- [x] 1.1 Add `.github/scripts/install-collections.sh`: Galaxy install of `ansible/requirements.yml` into `ansible/collections` with a timeout, fallback to `git+https://github.com/ansible-collections/<name>.git,<sha>` per collection (`--no-deps`), then compare installed versions with `requirements.yml` and fail naming the collection and both versions
- [x] 1.2 Check the script locally: the fallback path alone installs the four pinned versions; a pin changed in a scratch copy of `requirements.yml` makes it fail; shellcheck clean

## 2. Workflows on yakir

- [x] 2.1 Rewrite `.github/workflows/ansible-lint.yml` (job `build`, name `Ansible Lint`): `runs-on: yakir`, timeout, checkout pinned, setup-python pinned, `pip install -r requirements.txt`, the install script, `cd ansible && ansible-lint --offline`
- [x] 2.2 `.github/workflows/lint.yml`: `runs-on: yakir`, install shellcheck v0.12.0 by sha256, include the new script in the shell lint
- [x] 2.3 Add `.github/actionlint.yaml` declaring the `yakir` label; actionlint clean on all workflows

## 3. Docs

- [x] 3.1 Update the CI paragraph of `CLAUDE.md` (no more copy to the root; same command as local; Galaxy fallback; runners) and the README contributing table

## 4. Live check

- [x] 4.1 On the PR: `Ansible Lint` and `lint` run on `yakir-yakir` runner pods and pass while Galaxy is down (the log shows the fallback path). Done on the PR: both runs of `Ansible Lint` on `yakir-yakir` runner pods logged the Galaxy failure warning, installed the four pinned collections from GitHub and passed profile `production`; `lint` passed on a `yakir-yakir` pod too.

## 5. Follow-ups asked during review

- [x] 5.1 Check on every run that each fallback commit is the commit its release tag points to (`git ls-remote`, annotated tags peeled); a mistyped commit fails at once. Verified locally: the real table passes, a commit with one changed character fails naming both commits
- [x] 5.2 Retry the tag lookup twice and report an unreachable GitHub separately from a wrong tag. Verified: with github.com redirected to an invalid host, every collection fails with "could not reach GitHub"; the real table passes
