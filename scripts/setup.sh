#!/usr/bin/env bash
# Run ONCE by an admin (needs az and gh logged in). Safe to run again.
# Creates what the pipeline itself needs: GitHub repo settings, Terraform state
# storage and two Azure identities. No passwords are created or stored.
set -euo pipefail
shopt -s inherit_errexit # also stop on errors inside $(...)
export MSYS_NO_PATHCONV=1 # Git Bash: leave /subscriptions/... alone

REPO_NAME=${1:-securitynew}
LOCATION=northeurope
APP_RG=rg-simple-storage-dev
STATE_RG=rg-simple-storage-tfstate

azq() { az "$@" -o tsv --only-show-errors | tr -d '\r'; }

SUB=$(azq account show --query id)
TENANT=$(azq account show --query tenantId)
STATE_ACCOUNT="sttfsimple$(printf %s "$SUB" | sha1sum | cut -c1-8)"
REPO="$(gh api user --jq .login)/$REPO_NAME"

echo "== GitHub repo $REPO"
# Public: approvals and the Security tab are free only for public repos.
gh repo view "$REPO" > /dev/null 2>&1 || gh repo create "$REPO" --public

echo "== Azure resource groups and state storage"
az group create -n "$APP_RG" -l "$LOCATION" -o none
az group create -n "$STATE_RG" -l "$LOCATION" -o none
az storage account show -n "$STATE_ACCOUNT" -g "$STATE_RG" -o none 2> /dev/null ||
  az storage account create -n "$STATE_ACCOUNT" -g "$STATE_RG" -l "$LOCATION" \
    --sku Standard_LRS --min-tls-version TLS1_2 --allow-blob-public-access false \
    --allow-shared-key-access false -o none
az storage account blob-service-properties update --account-name "$STATE_ACCOUNT" -g "$STATE_RG" \
  --enable-versioning true --enable-delete-retention true --delete-retention-days 7 -o none
az storage container-rm create --storage-account "$STATE_ACCOUNT" -g "$STATE_RG" -n tfstate -o none

APP_SCOPE="/subscriptions/$SUB/resourceGroups/$APP_RG"
STATE_SCOPE="/subscriptions/$SUB/resourceGroups/$STATE_RG/providers/Microsoft.Storage/storageAccounts/$STATE_ACCOUNT/blobServices/default/containers/tfstate"

# GitHub's login subject for repos created after July 2026 includes the numeric IDs.
SUBJECT=$(gh api "repos/$REPO" --jq '"repo:\(.owner.login)@\(.owner.id)/\(.name)@\(.id)"')

# identity <name> <role on app group> <role on state> <github context>...   -> prints client id
identity() {
  local name=$1 app_role=$2 state_role=$3 client sp ctx cred
  shift 3
  client=$(azq ad app list --filter "displayName eq '$name'" --query '[0].appId')
  [ -n "$client" ] || client=$(azq ad app create --display-name "$name" --query appId)
  sp=$(azq ad sp list --filter "appId eq '$client'" --query '[0].id')
  [ -n "$sp" ] || sp=$(azq ad sp create --id "$client" --query id)
  for ctx in "$@"; do
    cred=$(printf %s "$ctx" | tr -c 'a-zA-Z0-9' '-')
    [ -n "$(azq ad app federated-credential list --id "$client" --query "[?name=='$cred'].name")" ] ||
      az ad app federated-credential create --id "$client" -o none --parameters \
        "{\"name\":\"$cred\",\"issuer\":\"https://token.actions.githubusercontent.com\",\"subject\":\"$SUBJECT:$ctx\",\"audiences\":[\"api://AzureADTokenExchange\"]}"
  done
  az role assignment create --assignee-object-id "$sp" --assignee-principal-type ServicePrincipal \
    --role "$app_role" --scope "$APP_SCOPE" -o none
  az role assignment create --assignee-object-id "$sp" --assignee-principal-type ServicePrincipal \
    --role "$state_role" --scope "$STATE_SCOPE" -o none
  echo "$client"
}

echo "== Identities (plan = read-only, deploy = only after approval)"
PLAN_ID=$(identity github-simple-storage-plan Reader "Storage Blob Data Reader" \
  pull_request ref:refs/heads/main)
DEPLOY_ID=$(identity github-simple-storage-deploy Contributor "Storage Blob Data Contributor" \
  environment:dev)

echo "== GitHub variables (IDs, not secrets)"
gh variable set AZURE_TENANT_ID --repo "$REPO" --body "$TENANT"
gh variable set AZURE_SUBSCRIPTION_ID --repo "$REPO" --body "$SUB"
gh variable set AZURE_PLAN_CLIENT_ID --repo "$REPO" --body "$PLAN_ID"
gh variable set AZURE_DEPLOY_CLIENT_ID --repo "$REPO" --body "$DEPLOY_ID"
gh variable set TFSTATE_ACCOUNT --repo "$REPO" --body "$STATE_ACCOUNT"

echo "== Approval: environment 'dev' needs your click, main only, admins can't skip it"
gh api -X PUT "repos/$REPO/environments/dev" --input - > /dev/null << JSON
{"reviewers": [{"type": "User", "id": $(gh api user --jq .id)}],
 "can_admins_bypass": false,
 "deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}}
JSON
[ -n "$(gh api "repos/$REPO/environments/dev/deployment-branch-policies" --jq '.branch_policies[] | select(.name == "main") | .name')" ] ||
  gh api -X POST "repos/$REPO/environments/dev/deployment-branch-policies" -f name=main > /dev/null

echo "== Only actions with a pinned version may run"
gh api -X PUT "repos/$REPO/actions/permissions" -F enabled=true -f allowed_actions=all -F sha_pinning_required=true > /dev/null

echo "== Workflows of people from outside wait for your OK"
gh api -X PUT "repos/$REPO/actions/permissions/fork-pr-contributor-approval" -f approval_policy=all_external_contributors > /dev/null

echo "== People can report a security problem in private (see SECURITY.md)"
gh api -X PUT "repos/$REPO/private-vulnerability-reporting" > /dev/null

echo "== Rule: main changes only through a pull request with a passed lint"
[ -n "$(gh api "repos/$REPO/rulesets" --jq '.[] | select(.name == "main") | .name')" ] ||
  gh api -X POST "repos/$REPO/rulesets" --input - > /dev/null << 'JSON'
{"name": "main", "target": "branch", "enforcement": "active",
 "conditions": {"ref_name": {"include": ["refs/heads/main"], "exclude": []}},
 "rules": [
   {"type": "deletion"},
   {"type": "non_fast_forward"},
   {"type": "pull_request", "parameters": {"required_approving_review_count": 0,
     "dismiss_stale_reviews_on_push": false, "require_code_owner_review": false,
     "require_last_push_approval": false, "required_review_thread_resolution": false}},
   {"type": "required_status_checks", "parameters": {"strict_required_status_checks_policy": true,
     "required_status_checks": [{"context": "Ready to merge"}]}}]}
JSON
# Last, because GitHub refuses it until it has seen code in these languages.
echo "== CodeQL checks the workflows and the example apps for insecure code"
gh api -X PATCH "repos/$REPO/code-scanning/default-setup" --input - > /dev/null 2>&1 << 'JSON' ||
{"state": "configured", "query_suite": "default", "languages": ["actions", "python", "javascript-typescript"]}
JSON
  echo "Not possible yet. Push the code, wait a day and run this script again."
echo "Done."
