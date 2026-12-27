#!/usr/bin/env bash
set -euo pipefail

name="${1:?usage: run_task.sh bootstrap|migrator|litellm-migrator|smoke [NAME=VALUE ...]}"
shift
manifest="${DEPLOYMENT_MANIFEST:?set DEPLOYMENT_MANIFEST to a saved terraform output -json deployment file}"

case "$name" in
  bootstrap) group=bootstrap logs=bootstrap ;;
  migrator) group=migrator logs=migrator ;;
  smoke) group=migrator logs=migrator ;;
  litellm-migrator) group=litellm logs=litellm-migrator ;;
  *) echo "Unknown one-off task: $name" >&2; exit 2 ;;
esac

cluster=$(jq -er .cluster "$manifest")
stack=$(jq -er .stack "$manifest")
definition=$(jq -er --arg n "$name" '.tasks[$n]' "$manifest")
subnets=$(jq -er '.subnets | join(",")' "$manifest")
security_group=$(jq -er --arg g "$group" '.security_groups[$g]' "$manifest")
overrides=$(jq -cn --arg n "$name" \
  '{containerOverrides: [{name: $n, environment: ($ARGS.positional | map(capture("^(?<name>[A-Za-z_][A-Za-z0-9_]*)=(?<value>.*)$"; "s")))}]}' \
  --args "$@")

task=$(aws ecs run-task --cluster "$cluster" --task-definition "$definition" \
  --launch-type FARGATE --platform-version 1.4.0 --started-by platform-release \
  --network-configuration "awsvpcConfiguration={subnets=[${subnets}],securityGroups=[${security_group}],assignPublicIp=DISABLED}" \
  --overrides "$overrides" --query 'tasks[0].taskArn' --output text)
if [ -z "$task" ] || [ "$task" = "None" ]; then
  echo "::error::The ${name} task did not start." >&2
  exit 1
fi
echo "Started ${name}: ${task##*/}"

stopped=false
for _ in 1 2; do
  if aws ecs wait tasks-stopped --cluster "$cluster" --tasks "$task"; then
    stopped=true
    break
  fi
done
if [ "$stopped" != true ]; then
  aws ecs stop-task --cluster "$cluster" --task "$task" --reason "Release step time limit" >/dev/null
  echo "::error::${name} did not finish within 20 minutes and was stopped. Logs: /platform/${stack}/${logs}" >&2
  exit 1
fi

result=$(aws ecs describe-tasks --cluster "$cluster" --tasks "$task" \
  --query "tasks[0].[containers[?name=='${name}'] | [0].exitCode, stoppedReason]" --output text)
read -r exit_code reason <<< "$result"
if [ "$exit_code" != "0" ]; then
  echo "::error::${name} failed (exit code ${exit_code}: ${reason}). Logs: /platform/${stack}/${logs}, stream ${name}/${name}/${task##*/}" >&2
  exit 1
fi
echo "${name} finished successfully."
