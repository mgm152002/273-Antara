#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/env.sh"
TEAM_CIDR="${TEAM_CIDR:-$(curl -s https://checkip.amazonaws.com)/32}"
[ -f "$STATE_FILE" ] && { echo "Already created; see $STATE_FILE" >&2; exit 1; }

tag() { echo "ResourceType=$1,Tags=[{Key=Name,Value=$ANTARA_NAME},{Key=project,Value=antara}]"; }

vpc=$(aws ec2 create-vpc --cidr-block "$VPC_CIDR" --tag-specifications "$(tag vpc)" --query Vpc.VpcId --output text)
aws ec2 modify-vpc-attribute --vpc-id "$vpc" --enable-dns-hostnames
subnet=$(aws ec2 create-subnet --vpc-id "$vpc" --cidr-block "$SUBNET_CIDR" --tag-specifications "$(tag subnet)" \
  --query Subnet.SubnetId --output text)
aws ec2 modify-subnet-attribute --subnet-id "$subnet" --map-public-ip-on-launch
igw=$(aws ec2 create-internet-gateway --tag-specifications "$(tag internet-gateway)" \
  --query InternetGateway.InternetGatewayId --output text)
aws ec2 attach-internet-gateway --vpc-id "$vpc" --internet-gateway-id "$igw"
rtb=$(aws ec2 describe-route-tables --filters "Name=vpc-id,Values=$vpc" --query 'RouteTables[0].RouteTableId' --output text)
aws ec2 create-route --route-table-id "$rtb" --destination-cidr-block 0.0.0.0/0 --gateway-id "$igw" >/dev/null

sg=$(aws ec2 create-security-group --group-name "$ANTARA_NAME-nodes" --description "Antara nodes" --vpc-id "$vpc" \
  --query GroupId --output text)
open() { aws ec2 authorize-security-group-ingress --group-id "$sg" --protocol "$1" --port "$2" --cidr "$3" >/dev/null; }
open tcp 22 "$TEAM_CIDR"
open tcp 6443 "$TEAM_CIDR"
open tcp 80 0.0.0.0/0
open tcp 443 0.0.0.0/0
aws ec2 authorize-security-group-ingress --group-id "$sg" --protocol -1 --cidr "$VPC_CIDR" >/dev/null

if ! aws ec2 describe-key-pairs --key-names "$KEY_NAME" >/dev/null 2>&1; then
  aws ec2 create-key-pair --key-name "$KEY_NAME" --query KeyMaterial --output text > "$KEY_FILE"
  chmod 600 "$KEY_FILE"
fi

ami=$(aws ssm get-parameter --name /aws/service/canonical/ubuntu/server/24.04/stable/current/arm64/hvm/ebs-gp3/ami-id \
  --query Parameter.Value --output text)
launch() {
  aws ec2 run-instances --image-id "$ami" --instance-type "$NODE_TYPE" --key-name "$KEY_NAME" --subnet-id "$subnet" \
    --security-group-ids "$sg" --block-device-mappings "DeviceName=/dev/sda1,Ebs={VolumeSize=$DISK_GB,VolumeType=gp3}" \
    --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$1},{Key=project,Value=antara}]" \
    --query 'Instances[0].InstanceId' --output text
}
server=$(launch antara-server)
worker=$(launch antara-worker)
aws ec2 wait instance-running --instance-ids "$server" "$worker"

allocation=$(aws ec2 allocate-address --domain vpc --tag-specifications "$(tag elastic-ip)" --query AllocationId --output text)
aws ec2 associate-address --allocation-id "$allocation" --instance-id "$server" >/dev/null
public_ip=$(aws ec2 describe-addresses --allocation-ids "$allocation" --query 'Addresses[0].PublicIp' --output text)

cat > "$STATE_FILE" <<STATE
VPC_ID=$vpc
SUBNET_ID=$subnet
IGW_ID=$igw
SG_ID=$sg
SERVER_ID=$server
WORKER_ID=$worker
EIP_ALLOCATION=$allocation
PUBLIC_IP=$public_ip
HOST=${public_ip//./-}.sslip.io
STATE
cat "$STATE_FILE"
