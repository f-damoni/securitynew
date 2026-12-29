# shellcheck shell=bash
# How the other scripts start Terragrunt. Used by lint.sh, plan.sh and apply.sh.
#   tg <folder> <command>   for example: tg envs/dev/network plan
export TG_NON_INTERACTIVE=true TG_NO_COLOR=true TG_TF_FORWARD_STDOUT=true TG_LOG_LEVEL=error
tg() {
  local folder=$1
  shift
  terragrunt --working-dir "$folder" "$@"
}
