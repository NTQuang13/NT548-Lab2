# NT548 – Bài thực hành 01

Mã nguồn triển khai hạ tầng AWS bằng Terraform và CloudFormation. Cả hai cách đều dùng region `ap-southeast-1`, Ubuntu Server 24.04 LTS x86_64, một public subnet và một private subnet.

Hạ tầng gồm VPC `10.0.0.0/16`, Internet Gateway, NAT Gateway, Elastic IP, public/private route table, security groups và hai EC2. Public EC2 nhận SSH từ IP quản trị. Private EC2 chỉ nhận SSH từ public EC2 và không có public IP.

NAT Gateway và EC2 có thể phát sinh chi phí AWS. Xóa tài nguyên sau khi kiểm tra.

## Chuẩn bị chung

- AWS CLI đã cấu hình credentials.
- Terraform >= 1.6 nếu chạy bản Terraform.
- Quyền AWS phù hợp để tạo và xóa VPC, EC2, NAT Gateway, Elastic IP, security groups và CloudFormation.
- Cặp khóa RSA. Nếu chưa có:

```bash
ssh-keygen -t rsa -b 4096 -f ~/.ssh/id_rsa
```

Không đưa private key lên GitHub.

## Chạy bằng Terraform

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
```

Mở `terraform.tfvars` và thay `admin_cidr` bằng IPv4 public hiện tại của bạn ở dạng `/32`. Có thể xem IP bằng:

```bash
curl -4 ifconfig.me
```

Kiểm tra `public_key_path`, sau đó chạy:

```bash
terraform init
terraform fmt -recursive
terraform validate
terraform plan
terraform apply
```

Xem IP và SSH:

```bash
terraform output public_instance_public_ip
terraform output private_instance_private_ip

ssh -i ~/.ssh/id_rsa -o IdentitiesOnly=yes \
  ubuntu@$(terraform output -raw public_instance_public_ip)

ssh -i ~/.ssh/id_rsa -o IdentitiesOnly=yes \
  -J ubuntu@$(terraform output -raw public_instance_public_ip) \
  ubuntu@$(terraform output -raw private_instance_private_ip)
```

Chạy test sau khi `terraform apply` hoàn tất:

```bash
./tests/test_infrastructure.sh
```

Test kiểm tra VPC, subnet, Internet Gateway, NAT Gateway, route table, security groups, key pair và hai EC2.

Xóa tài nguyên:

```bash
terraform destroy
```

## Chạy bằng CloudFormation

CloudFormation dùng template đơn [cloudformation/standalone.yaml](cloudformation/standalone.yaml), nên không cần S3.

```bash
cd cloudformation
export AWS_REGION=ap-southeast-1
export STACK_NAME=nt548-lab1-cfn-single
export ADMIN_CIDR=YOUR_PUBLIC_IP/32
export PUBLIC_KEY_MATERIAL="$(cat ~/.ssh/id_rsa.pub)"
```

Triển khai:

```bash
aws cloudformation deploy \
  --template-file standalone.yaml \
  --stack-name "$STACK_NAME" \
  --region "$AWS_REGION" \
  --parameter-overrides \
    AdminCidr="$ADMIN_CIDR" \
    PublicKeyMaterial="$PUBLIC_KEY_MATERIAL" \
  --no-fail-on-empty-changeset
```

Xem output và chạy test:

```bash
aws cloudformation describe-stacks \
  --stack-name "$STACK_NAME" \
  --region "$AWS_REGION" \
  --query 'Stacks[0].Outputs[*].[OutputKey,OutputValue]' \
  --output table

STACK_NAME="$STACK_NAME" AWS_REGION="$AWS_REGION" \
  ./tests/test_infrastructure.sh
```

Lấy IP và SSH:

```bash
PUBLIC_IP=$(aws cloudformation describe-stacks \
  --stack-name "$STACK_NAME" --region "$AWS_REGION" \
  --query "Stacks[0].Outputs[?OutputKey=='PublicInstancePublicIp'].OutputValue" \
  --output text)

PRIVATE_IP=$(aws cloudformation describe-stacks \
  --stack-name "$STACK_NAME" --region "$AWS_REGION" \
  --query "Stacks[0].Outputs[?OutputKey=='PrivateInstancePrivateIp'].OutputValue" \
  --output text)

ssh -i ~/.ssh/id_rsa -o IdentitiesOnly=yes ubuntu@"$PUBLIC_IP"

ssh -i ~/.ssh/id_rsa -o IdentitiesOnly=yes \
  -J ubuntu@"$PUBLIC_IP" ubuntu@"$PRIVATE_IP"
```

Xóa stack:

```bash
aws cloudformation delete-stack \
  --stack-name "$STACK_NAME" \
  --region "$AWS_REGION"

aws cloudformation wait stack-delete-complete \
  --stack-name "$STACK_NAME" \
  --region "$AWS_REGION"
```

## Cấu trúc thư mục

```text
terraform/
├── modules/
├── tests/test_infrastructure.sh
└── terraform.tfvars.example

cloudformation/
├── standalone.yaml
├── main.yaml
├── network.yaml
├── security-groups.yaml
├── compute.yaml
└── tests/test_infrastructure.sh
```

Các file `main.yaml`, `network.yaml`, `security-groups.yaml` và `compute.yaml` của CloudFormation được giữ lại làm phiên bản nested stack. Quy trình chính trong tài liệu này dùng `standalone.yaml`.
