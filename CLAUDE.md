# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

A teaching example for beginners: Azure storage and network deployed with Terragrunt/Terraform through GitHub Actions, plus an SBOM example (`apps/`) and a Helm chart check (`charts/`). Keep it simple: plain English comments, clear names, free tools only.

## Commands

All scripts run the same locally and in the pipeline, from the repo root in Bash (Git Bash on Windows). They need Docker, `jq`, Terraform and Terragrunt (versions: `.github/actions/setup-terraform/action.yml`).

```bash
bash scripts/lint.sh                                   # format, validate, TFLint for everything (no Azure login)
bash scripts/lint.sh envs/dev/network modules/network  # only one part
bash scripts/scan.sh [folders...]                      # Trivy; folders only filter what is listed -> scan.md
bash scripts/sbom.sh apps/demo-node                    # SBOM and vulnerabilities -> sbom.md
bash scripts/helm.sh charts/demo-app                   # chart lint, settings, images, newest versions -> helm.md
terragrunt hcl fmt --working-dir envs                  # fix the format of the .hcl files
terraform fmt -recursive modules                       # fix the format of the .tf files
```

`scripts/plan.sh <folder>` needs an Azure login and `STATE_ACCOUNT`, `ARM_SUBSCRIPTION_ID`; normally let the pull request run it. `scripts/setup.sh` is the one-time setup of Azure, the logins and the GitHub settings.

There are no unit tests. After changing a workflow or script, run `bash scripts/lint-pipeline.sh` (actionlint and ShellCheck; also blocks the merge).

## Architecture

**Terragrunt.** `envs/<env>/<part>/terragrunt.hcl` holds only what is special for a part and points to one module in `modules/`. `envs/root.hcl` generates the backend and provider, `envs/<env>/env.hcl` holds the resource group, region and tags. The state key is the folder path (`envs/dev/network.tfstate`), so **renaming a folder means a new, empty state**.

**Pull request.** `pull-request.yml` runs on every pull request. `scripts/changed-parts.sh` finds the changed parts (folder, its module, or the shared `.hcl` files) and starts `reusable-terraform.yml` once for each. The job `Ready to merge` collects the results and is the only check that the merge rule of `main` requires; keep its name.

**Deploy.** `deploy-dev-<part>.yml` only decides *when* (a push to `main` with `paths`) and calls the same `reusable-terraform.yml`: plan, lint and security, then apply. Apply waits for approval in the GitHub environment `dev`, plans again and applies that plan. It is skipped when the plan has no changes (`changes` output of `scripts/plan.sh`).

**Two Azure logins (OIDC, no passwords).** The plan login is read-only and trusted only from pull requests and `main`. The deploy login is trusted only from the environment `dev`. So:
- A deploy or Azure check started by hand from another branch fails at the plan. That is by design.
- Plans use `-lock=false`, because the plan login can't lock the state.
- The first plan of a new folder logs a 403 and then plans from an empty state (`FIRST_PLAN`). That is normal.

**Security only warns, lint and plan block.** HIGH or CRITICAL problems turn the job red through the shared step `.github/actions/report-findings` (Summary, Security tab, red), but the job has `continue-on-error`, so nothing is blocked except on the Monday runs. The step looks for table rows that start with `| HIGH ` or `| CRITICAL `; keep that format in `scan.md`, `sbom.md` and `helm.md`. Secrets are part of `scan.sh` (own rules in `trivy-secret.yaml`); on a pull request `scan.sh --other` covers all other files (the same list is in `changed-parts.sh`, keep both equal). The SBOM and Helm workflows are separate and never block a merge. Every Monday `scan.yml`, `sbom.yml` and `helm.yml` turn red on such problems, and `azure-check.yml` turns red if Azure differs from the code.

**Security tab.** A deploy uploads only its own part (`trivy-dev-storage`, made from the folder path); the Monday `scan.yml` uploads the whole repo (`trivy`). An alert closes only when no category reports it any more, so after fixing one that Monday also found, run `scan.yml` by hand. Results are uploaded only outside pull requests, each with its own `category` (`trivy`, `sbom`, `sbom-demo-node`, `helm-image`). Keep the categories and the job id `scan` in `reusable-security.yml`: GitHub uses them to match alerts. Alerts close by themselves after a new scan; do not dismiss them by hand.

**Cost only informs.** `reusable-cost.yml` runs Infracost through `scripts/cost.sh` (Linux only) and needs the secret `INFRACOST_TOKEN`; without it the job does nothing. The "guess" column is Infracost's default usage, not the real cost.

## Conventions

- `main` changes only through a pull request. Start the title with `TEST` for a test: `Ready to merge` then stays red.
- Actions must be pinned to a commit SHA (the repo setting rejects others). Docker tools are pinned by digest in `scripts/tools.sh`.
- `# <-` marks the lines to change when a file is copied for a new part.
- Update `README.md` (the beginner guide) when a workflow, folder or script changes.
