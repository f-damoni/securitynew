# Azure storage and network with Terraform, Terragrunt and GitHub Actions

Change code, open a pull request, check the results, merge, approve. GitHub then updates Azure.

## How it works

```
1. Open a pull request
      Lint     -> is the code formatted, valid and clean?
      Security -> list of security problems in the part you changed
      Plan     -> list of changes (nothing is changed yet)
2. Merge it
      Lint, security and plan run again on main
3. Approve            (GitHub -> Actions -> the run -> Review deployments)
      Terraform apply -> Azure is updated
```

- A pull request checks only the parts you changed, all on **one page**. A lint or plan problem blocks the merge. Only a test? Start the title with `TEST`, then nobody can merge it. Check the lint yourself first with `bash scripts/lint.sh`.
- If you change a workflow or a script, the pull request also checks them for mistakes (actionlint and ShellCheck). A mistake blocks the merge. Try it yourself: `bash scripts/lint-pipeline.sh`.
- After the merge, each deploy workflow checks **its own part only** (its folder and module). A lint problem stops the deploy. A HIGH or CRITICAL security problem turns **Check security** red, and you decide if you approve.
- The security check runs on a pull request for the part you changed. A HIGH or CRITICAL problem turns **Check security** red, but it does not block the merge or the deploy. The list is on the **Summary** page of the run. After a merge, the deploy sends the problems of its own part to the Security tab. Every Monday the **whole repo** is scanned. The Monday run fails on a HIGH or CRITICAL problem. To run it now: Actions -> Security scan -> Run workflow.
- If the plan has no changes, the deploy stops there and nobody has to approve.
- The deploy runs only for the part you changed:

| You change | Workflow that runs after the merge |
|---|---|
| `envs/dev/storage` or `modules/storage-account` | Deploy dev storage |
| `envs/dev/network` or `modules/network` | Deploy dev network |
| `envs/root.hcl` or `envs/dev/env.hcl` | Both, because both use these settings |

- Every Monday **Azure check** compares Azure with the code. It turns red if somebody changed something by hand.
- **SBOM** lists all packages of the example apps (`apps/demo-app` in Python, `apps/demo-node` in Node.js) and checks them for known vulnerabilities. It runs when an app changes and every Monday. A HIGH or CRITICAL problem turns the check red (it does not block the merge). To see it: Actions -> SBOM -> open the run -> **Summary**. The SBOM files are there too, under **Artifacts**.
- **Helm** checks the example chart (`charts/demo-app`) and its container image when it changes and every Monday. A lint mistake or a HIGH or CRITICAL problem turns it red (it does not block the merge). It does not deploy, because this example has no Kubernetes cluster. Try it yourself: `bash scripts/helm.sh charts/demo-app`.
- Every security check also looks for **secrets** (passwords, keys, tokens) in its own files. If you change a file that is not Terraform or Helm, for example in `apps/` or `scripts/`, the check **Other files** does this. A find turns the check red (it does not block the merge). Found one? First make a new password, then remove the old one from the code. Try it yourself: `bash scripts/scan.sh --other`.
- **Cost** shows what the changed part costs per month, on the **Summary** page (tool: Infracost, free plan: 1000 runs a month). It only informs. To turn it on, create a free account at https://dashboard.infracost.io, create a token there, and run `gh secret set INFRACOST_TOKEN`. Without the token it does nothing.
- To see everything on one page: pull request -> **Checks** -> **Pull request** -> open the run -> **Summary**.
- The findings of the whole repo scan are listed under **Security -> Code scanning**.

## Folders

| Path | What it is |
|---|---|
| `envs/root.hcl` | Written once, used by every folder: where the state is and the Azure login |
| `envs/dev/env.hcl` | The settings of dev: resource group, region, tags |
| `envs/dev/storage/` | The dev storage account: only its name |
| `envs/dev/network/` | The dev network: only its name and IP range |
| `modules/storage-account/`, `modules/network/` | Reusable templates with the secure settings |
| `.github/workflows/pull-request.yml` | All checks of a pull request, on one page |
| `.github/workflows/scan.yml` | Security scan of the whole repo, every Monday |
| `.github/workflows/deploy-dev-storage.yml` | When to deploy dev storage |
| `.github/workflows/deploy-dev-network.yml` | When to deploy dev network |
| `.github/workflows/reusable-terraform.yml` | Reusable steps for every pull request and deploy: lint, security, plan, approval, apply |
| `.github/workflows/azure-check.yml` | Weekly check: is Azure still the same as the code? |
| `.github/workflows/reusable-plan.yml` | Reusable plan steps |
| `.github/workflows/reusable-apply.yml` | Reusable apply steps, after your approval |
| `.github/workflows/reusable-lint.yml` | Reusable lint steps |
| `.github/workflows/reusable-cost.yml` | Reusable cost steps |
| `.github/workflows/reusable-security.yml` | Reusable security steps |
| `.github/actions/setup-terraform/` | Reusable step: install Terraform and Terragrunt |
| `.github/actions/report-findings/` | Reusable step for every security check: Summary page, Security tab, red on a serious problem |
| `apps/demo-app/` | Tiny example app in Python, only there to show the SBOM |
| `apps/demo-node/` | The same idea in Node.js: a tiny web server |
| `.github/workflows/sbom.yml` | Makes and checks the SBOM of the example apps |
| `charts/demo-app/` | Tiny example Helm chart: a web server with secure settings |
| `.github/workflows/helm.yml` | Checks the Helm chart: lint, security settings and the container image |
| `scripts/tools.sh` | The versions of the tools (Trivy, TFLint, Helm, crane, actionlint, ShellCheck), in one place |
| `scripts/newest-image.sh` | Finds the newest version of a container image |
| `scripts/lint-pipeline.sh` | Checks the workflows and the scripts for mistakes |
| `trivy-secret.yaml` | Our own extra rules to find simple passwords |
| `SECURITY.md` | How to report a security problem in private |
| `scripts/` | The commands the workflows run, and the first-time setup |

## Words to know

- **Module**: Terraform code you write once and use many times.
- **Plan**: a preview of the changes. **Apply**: makes the changes.
- **State**: Terraform's record of what it created, kept in its own storage account.
- **SBOM**: the list of all packages inside an app, like the ingredients on food.
- **Terragrunt**: a tool on top of Terraform, so many folders do not repeat the same code.
- **Helm chart**: a package that installs an app in Kubernetes.
- **OIDC**: GitHub logs in to Azure with a short-lived token, so no password is stored.

## First-time setup

Run once, with `az login` and `gh auth login` done. You need to be Owner of the subscription:

```bash
bash scripts/setup.sh
```

## Add another storage account

1. Copy `envs/dev/storage` to a new folder, for example `envs/dev/storage-logs`.
2. In its `terragrunt.hcl`, change the account name (for example `stlogsdev`).
3. Copy `deploy-dev-storage.yml` to `deploy-dev-storage-logs.yml`. Change its `name:` and the lines marked `# <- folder`.
4. Open a pull request.

## Cost

Terraform, Trivy and GitHub Actions are free here (the repo must be public).
Azure charges only for stored data, which is close to zero for this example.

The network is free.

The storage account is closed to the internet, so you can see it in the Azure portal but not open its files from your computer.
