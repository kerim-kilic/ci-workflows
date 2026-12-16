# ci-workflows

Reusable GitHub Actions workflows for my website and the lab repositories that go with my articles. They run static
checks only: no cloud credentials, nothing planned, applied or deployed. Deployments stay in each repository.

| Workflow | What it runs |
| --- | --- |
| [`terraform.yml`](.github/workflows/terraform.yml) | `terraform fmt`, `terraform validate` per root module, TFLint, Trivy |
| [`repo-checks.yml`](.github/workflows/repo-checks.yml) | actionlint and zizmor on the workflows, ShellCheck on the scripts |
| [`secrets.yml`](.github/workflows/secrets.yml) | gitleaks on the full git history, with findings redacted in the log |
| [`ansible.yml`](.github/workflows/ansible.yml) | ansible-lint on the playbooks and roles, after installing their Galaxy collections |

Tool versions are pinned in the workflows, so every repository that calls them lints with the same versions.

## Using them

Call them from a job with `uses:`, pinned to a release's full commit SHA, with the tag as a comment:

```yaml
permissions:
  contents: read

jobs:
  terraform:
    uses: kerim-kilic/ci-workflows/.github/workflows/terraform.yml@<commit-sha> # v1.3.0
    with:
      validate-directories: '["envs/dev", "envs/prod"]'

  repo:
    uses: kerim-kilic/ci-workflows/.github/workflows/repo-checks.yml@<commit-sha> # v1.3.0
    with:
      shellcheck-paths: scripts/*.sh

  secrets:
    uses: kerim-kilic/ci-workflows/.github/workflows/secrets.yml@<commit-sha> # v1.3.0

  ansible:
    uses: kerim-kilic/ci-workflows/.github/workflows/ansible.yml@<commit-sha> # v1.3.0
```

Dependabot's `github-actions` ecosystem bumps the SHA and the comment when a new release is tagged. Don't pass
`secrets: inherit`: these workflows need nothing beyond the default `GITHUB_TOKEN`, with read access to the contents.

Full callers are in [`examples/`](examples/).

### `terraform.yml` inputs

| Input | Default | Meaning |
| --- | --- | --- |
| `working-directory` | `terraform` | Directory with the Terraform code |
| `validate-directories` | `["."]` | JSON array of root modules to initialise and validate, relative to `working-directory` |
| `terraform-version` | `^1.11.0` | Version constraint for setup-terraform |
| `tflint-config` | `.tflint.hcl` | TFLint configuration, relative to `working-directory` |
| `tflint-recursive` | `false` | Lint every directory under `working-directory` as its own module |
| `trivy` | `true` | Scan with Trivy. Accept findings inline in the Terraform (`#trivy:ignore:<id>`) with a reason |

### `repo-checks.yml` inputs

| Input | Default | Meaning |
| --- | --- | --- |
| `shellcheck-paths` | empty (skipped) | Space-separated paths or globs, such as `scripts/*.sh`. Fails when nothing matches |
| `zizmor` | `true` | Audit the workflows with zizmor, using the caller's `.github/zizmor.yml` if there is one |

### `secrets.yml` inputs

| Input | Default | Meaning |
| --- | --- | --- |
| `scan-history` | `true` | Scan every commit (`true`) or only the checked-out files (`false`). Deleted secrets stay readable in the history, so keep it on |

gitleaks picks up a `.gitleaks.toml` (extra rules, allowlists) and a `.gitleaksignore` (fingerprints of accepted
findings, such as a test fixture) from the root of the calling repository. A real secret that is found must be rotated:
removing it from the code doesn't remove it from the history.

### `ansible.yml` inputs

| Input | Default | Meaning |
| --- | --- | --- |
| `working-directory` | `ansible` | Directory with the Ansible code. ansible-lint runs from here, so the caller's `ansible.cfg` (roles path) and `.ansible-lint` apply as on a real run |
| `galaxy-requirements` | `requirements.yml` | Galaxy requirements file with the collections the playbooks use, relative to `working-directory`. Empty skips the install |

No inventory, vault password or host is needed: nothing is run against a machine. Without the collections installed,
ansible-lint fails on every module it can't resolve.

## Check names

A called job reports as `<caller job> / <called job>`, for example `terraform / tflint`,
`terraform / validate (envs/dev)` or `ansible / ansible-lint`. When a repository switches to these workflows, update its required status checks
in the branch protection or ruleset at the same time, or pull requests will wait for checks that no longer report.

A job switched off by an input (`trivy: false`, empty `shellcheck-paths`) reports as skipped, which satisfies a required
check.

## Releases

1. Change the workflows on a branch. The [self-test](.github/workflows/self-test.yml) runs the workflows from that
   commit against the fixtures in `tests/`, and lints and audits this repository's own workflows.
2. Merge to `main` once it passes.
3. Tag the merge commit with a semantic version and publish a GitHub release with notes. A new required input, a removed
   input or a stricter check that can fail existing callers is a new major version.
4. Let Dependabot raise the bump in each calling repository, so every one of them runs the new version on its own branch
   before it reaches its `main`.

### Tool versions

Dependabot keeps the actions here current. It can't see the tool versions inside the workflows (the Docker image tags
in `run:` steps, TFLint's `tflint_version`, and the `pip install` pin for ansible-lint), so each one is also kept in
`tools/<tool>/`: a `Dockerfile` for container images, watched by Dependabot's `docker` ecosystem, or a
`requirements.txt` for Python packages, watched by its `pip` ecosystem. Those files are never built or installed: they
are only there for Dependabot.

When Dependabot bumps one, the self-test's `tool-versions` job ([`tools/check-tool-versions.sh`](tools/check-tool-versions.sh))
fails and names the workflow line that still has the old version. Change that line on the Dependabot branch, let the
self-test pass, merge, and release. To bump a tool by hand, change both places in the same commit.

No image is pulled from Docker Hub: on 2026-12-16 every pull from there failed on GitHub's runners with
`authentication required - incorrect username or password`, although the images are public and these workflows never
log in, while pulls from `ghcr.io` kept working. Images come from the project's own `ghcr.io` repository where there
is one. actionlint has none, so the workflow pulls it through Google's Docker Hub mirror
(`mirror.gcr.io/rhysd/actionlint`, the same image digest), while its `Dockerfile` keeps the Docker Hub name: the
mirror lists no tags, so Dependabot could not see new versions there. The version check treats both names as the
same image.

## Security

See [SECURITY.md](SECURITY.md) to report a problem privately.

## Licence

[MIT](LICENSE)
