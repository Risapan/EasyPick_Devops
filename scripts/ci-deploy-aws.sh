#!/bin/bash
# Deploys this build's Docker Hub images to the Terraform-made EC2 server.
# Run by Jenkins after "terraform apply". Needs AWS credentials in the environment.
# Image tag: DEPLOY_TAG if set (rollback), otherwise BUILD_NUMBER.
set -euo pipefail
cd "$(dirname "$0")/.."

ID=$(terraform -chdir=infra output -raw instance_id)
IP=$(terraform -chdir=infra output -raw public_ip)
export AWS_DEFAULT_REGION=$(terraform -chdir=infra output -raw region)
TAG=${DEPLOY_TAG:-${BUILD_NUMBER:?BUILD_NUMBER or DEPLOY_TAG is required}}
COMMIT=$(git rev-parse HEAD)

# A new server needs a minute or two before SSM can reach it
echo "Waiting for $ID to come online in SSM..."
status=
for _ in $(seq 1 60); do
    status=$(aws ssm describe-instance-information --filters "Key=InstanceIds,Values=$ID" \
        --query 'InstanceInformationList[0].PingStatus' --output text 2>/dev/null || true)
    [ "$status" = Online ] && break
    sleep 10
done
[ "$status" = Online ] || { echo "ERROR: $ID is not online in SSM (status: $status)"; exit 1; }

CMD="curl -fsSL https://raw.githubusercontent.com/Risapan/EasyPick_Devops/$COMMIT/scripts/ec2-deploy.sh -o /tmp/ec2-deploy.sh && bash /tmp/ec2-deploy.sh $TAG $COMMIT"
CID=$(aws ssm send-command --instance-ids "$ID" --document-name AWS-RunShellScript \
    --comment "EasyPick deploy $TAG" \
    --parameters "$(printf '{"commands":["%s"]}' "$CMD")" \
    --query Command.CommandId --output text)
echo "Deploying image tag $TAG (commit ${COMMIT:0:7}), SSM command $CID"

result=Pending
for _ in $(seq 1 90); do
    result=$(aws ssm get-command-invocation --command-id "$CID" --instance-id "$ID" \
        --query Status --output text 2>/dev/null || echo Pending)
    case $result in
        Pending|InProgress|Delayed) sleep 10 ;;
        *) break ;;
    esac
done
aws ssm get-command-invocation --command-id "$CID" --instance-id "$ID" \
    --query StandardOutputContent --output text || true
if [ "$result" != Success ]; then
    aws ssm get-command-invocation --command-id "$CID" --instance-id "$ID" \
        --query StandardErrorContent --output text || true
    echo "ERROR: deploy finished with status $result"
    exit 1
fi

# Check from outside AWS, the way a user reaches it
web=$(curl -s -m 10 -o /dev/null -w '%{http_code}' "http://$IP/" || true)
api=$(curl -s -m 10 -o /dev/null -w '%{http_code}' "http://$IP/api/health" || true)
echo "public check: frontend=$web health=$api (want 200 and 200)"
[ "$web" = 200 ] && [ "$api" = 200 ] || { echo 'ERROR: app is not reachable from outside'; exit 1; }
echo "EasyPick is live at http://$IP"
