#!/usr/bin/env bash
set -euo pipefail

command -v aws >/dev/null || { echo "aws CLI is required" >&2; exit 1; }

region="${AWS_REGION:-ap-southeast-2}"
stack_name="${STACK_NAME:-nt548-lab1-cfn}"

output() {
  aws cloudformation describe-stacks --region "$region" --stack-name "$stack_name" \
    --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue" --output text
}
pass() { echo "PASS $1"; }
fail() { echo "FAIL $1: $2" >&2; exit 1; }

status="$(aws cloudformation describe-stacks --region "$region" --stack-name "$stack_name" --query 'Stacks[0].StackStatus' --output text)"
[[ "$status" == "CREATE_COMPLETE" || "$status" == "UPDATE_COMPLETE" ]] || fail "TC-00" "stack status=$status"

vpc_id="$(output VpcId)"
igw_id="$(output InternetGatewayId)"
nat_id="$(output NatGatewayId)"
public_subnet_id="$(output PublicSubnetId)"
private_subnet_id="$(output PrivateSubnetId)"
public_rt="$(output PublicRouteTableId)"
private_rt="$(output PrivateRouteTableId)"
default_sg="$(output DefaultSecurityGroupId)"
public_sg="$(output PublicSecurityGroupId)"
private_sg="$(output PrivateSecurityGroupId)"
key_pair="$(output KeyPairName)"
public_instance="$(output PublicInstanceId)"
private_instance="$(output PrivateInstanceId)"

vpc_cidr="$(aws ec2 describe-vpcs --region "$region" --vpc-ids "$vpc_id" --query 'Vpcs[0].CidrBlock' --output text)"
vpc_status="$(aws ec2 describe-vpcs --region "$region" --vpc-ids "$vpc_id" --query 'Vpcs[0].State' --output text)"
dns_hostnames="$(aws ec2 describe-vpc-attribute --region "$region" --vpc-id "$vpc_id" --attribute enableDnsHostnames --query 'EnableDnsHostnames.Value' --output text)"
[[ "$vpc_cidr" == "10.0.0.0/16" && "$vpc_status" == "available" && "$dns_hostnames" == "True" ]] || fail "TC-01" "cidr=$vpc_cidr status=$vpc_status dns_hostnames=$dns_hostnames"
pass "TC-01 VPC"

subnets="$(aws ec2 describe-subnets --region "$region" --subnet-ids "$public_subnet_id" "$private_subnet_id" --query 'Subnets[*].[SubnetId,CidrBlock,AvailabilityZone]' --output text)"
grep -q "$public_subnet_id.*10.0.1.0/24.*ap-southeast-2a" <<< "$subnets" || fail "TC-02" "$subnets"
grep -q "$private_subnet_id.*10.0.2.0/24.*ap-southeast-2a" <<< "$subnets" || fail "TC-02" "$subnets"
pass "TC-02 subnets"

igw_vpc="$(aws ec2 describe-internet-gateways --region "$region" --internet-gateway-ids "$igw_id" --query 'InternetGateways[0].Attachments[0].VpcId' --output text)"
igw_state="$(aws ec2 describe-internet-gateways --region "$region" --internet-gateway-ids "$igw_id" --query 'InternetGateways[0].Attachments[0].State' --output text)"
[[ "$igw_vpc" == "$vpc_id" && "$igw_state" == "available" ]] || fail "TC-03" "vpc=$igw_vpc state=$igw_state"
pass "TC-03 internet gateway"

nat_state="$(aws ec2 describe-nat-gateways --region "$region" --nat-gateway-ids "$nat_id" --query 'NatGateways[0].State' --output text)"
[[ "$nat_state" == "available" ]] || fail "TC-04" "$nat_state"
pass "TC-04 NAT gateway"

public_route="$(aws ec2 describe-route-tables --region "$region" --route-table-ids "$public_rt" --query 'RouteTables[0].Routes[?DestinationCidrBlock==`0.0.0.0/0`].GatewayId' --output text)"
private_route="$(aws ec2 describe-route-tables --region "$region" --route-table-ids "$private_rt" --query 'RouteTables[0].Routes[?DestinationCidrBlock==`0.0.0.0/0`].NatGatewayId' --output text)"
[[ "$public_route" == "$igw_id" && "$private_route" == "$nat_id" ]] || fail "TC-05" "public=$public_route private=$private_route"
pass "TC-05 route tables"

sg_vpcs="$(aws ec2 describe-security-groups --region "$region" --group-ids "$default_sg" "$public_sg" "$private_sg" --query 'SecurityGroups[*].VpcId' --output text)"
[[ "$(grep -o "$vpc_id" <<< "$sg_vpcs" | wc -l)" -eq 3 ]] || fail "TC-06" "$sg_vpcs"
pass "TC-06 security groups"

public_ssh="$(aws ec2 describe-security-groups --region "$region" --group-ids "$public_sg" --query 'SecurityGroups[0].IpPermissions[?FromPort==`22` && ToPort==`22`].IpRanges[].CidrIp' --output text)"
private_source="$(aws ec2 describe-security-groups --region "$region" --group-ids "$private_sg" --query 'SecurityGroups[0].IpPermissions[?FromPort==`22` && ToPort==`22`].UserIdGroupPairs[].GroupId' --output text)"
[[ "$public_ssh" != "" && "$private_source" == "$public_sg" ]] || fail "TC-07" "public=$public_ssh private-source=$private_source"
pass "TC-07 SSH security rules"

instances="$(aws ec2 describe-instances --region "$region" --instance-ids "$public_instance" "$private_instance" --query 'Reservations[].Instances[*].[InstanceId,State.Name,SubnetId,PublicIpAddress]' --output text)"
actual_key_pair="$(aws ec2 describe-key-pairs --region "$region" --key-names "$key_pair" --query 'KeyPairs[0].KeyName' --output text)"
grep -q "$public_instance.*running.*$public_subnet_id" <<< "$instances" || fail "TC-08" "$instances"
grep -q "$private_instance.*running.*$private_subnet_id" <<< "$instances" || fail "TC-08" "$instances"
[[ "$actual_key_pair" == "$key_pair" ]] || fail "TC-08" "key pair=$actual_key_pair"
pass "TC-08 key pair and EC2 instances"

public_ip="$(aws ec2 describe-instances --region "$region" --instance-ids "$public_instance" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)"
private_ip="$(aws ec2 describe-instances --region "$region" --instance-ids "$private_instance" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)"
[[ "$public_ip" != "None" && "$private_ip" == "None" ]] || fail "TC-09" "public=$public_ip private=$private_ip"
pass "TC-09 public/private addressing"

echo "All CloudFormation infrastructure tests passed."
