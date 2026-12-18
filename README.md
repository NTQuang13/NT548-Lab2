# NT548 Lab 2

## Mô tả

Dự án triển khai hạ tầng AWS bằng Terraform. Hạ tầng gồm:

- VPC `10.0.0.0/16`
- Public subnet và private subnet
- Internet Gateway và NAT Gateway
- Security groups
- Hai EC2 Ubuntu 24.04

Region mặc định: `us-east-1`.

NAT Gateway và EC2 có thể phát sinh chi phí AWS. Hãy chạy `terraform destroy` sau khi kiểm tra.

## 1. Cài đặt

Cần cài:

- Terraform >= 1.6
- AWS CLI v2
- Git
- OpenSSH client

Kiểm tra:

```bash
terraform version
aws --version
git --version
ssh -V
```

## 2. Cấu hình AWS và SSH

Cấu hình AWS CLI:

```bash
aws configure
```

Chọn region `us-east-1`, sau đó kiểm tra:

```bash
aws sts get-caller-identity
```

Tạo SSH key nếu chưa có:

```bash
ssh-keygen -t rsa -b 4096 -f ~/.ssh/id_rsa
chmod 600 ~/.ssh/id_rsa
```

Không commit AWS credentials hoặc private key vào Git.

## 3. Chạy Terraform

Lấy public IP hiện tại:

```bash
MY_PUBLIC_IP=$(curl -4 -fsS https://ifconfig.me)
```

Tạo file biến:

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
sed -i "s#203.0.113.10/32#${MY_PUBLIC_IP}/32#" terraform.tfvars
```

Kiểm tra `terraform.tfvars`:

```hcl
admin_cidr      = "YOUR_PUBLIC_IP/32"
public_key_path = "~/.ssh/id_rsa.pub"
```

Khởi tạo và kiểm tra:

```bash
terraform init
terraform fmt -recursive
terraform validate
terraform plan
```

Quét bảo mật và tuân thủ bằng Checkov nếu đã cài local:

```bash
sudo apt install -y python3-venv
python3 -m venv .venv-checkov
source .venv-checkov/bin/activate
python -m pip install --upgrade pip checkov
checkov -d . --framework terraform
```

Thoát virtual environment sau khi quét:

```bash
deactivate
```

Triển khai:

```bash
terraform apply
```

Nhập `yes` khi được hỏi.

## 4. Kiểm tra kết quả

Xem thông tin tài nguyên:

```bash
terraform output
```

Chạy bộ kiểm thử:

```bash
chmod +x tests/test_infrastructure.sh
./tests/test_infrastructure.sh
```

Kết quả đúng sẽ kết thúc bằng:

```text
All infrastructure tests passed.
```

Đăng nhập public EC2:

```bash
ssh -i ~/.ssh/id_rsa -o IdentitiesOnly=yes \
  ubuntu@$(terraform output -raw public_instance_public_ip)
```

Đăng nhập private EC2 thông qua public EC2:

```bash
ssh -i ~/.ssh/id_rsa -o IdentitiesOnly=yes \
  -J ubuntu@$(terraform output -raw public_instance_public_ip) \
  ubuntu@$(terraform output -raw private_instance_private_ip)
```

## 5. Xóa tài nguyên

Sau khi kiểm tra xong:

```bash
terraform destroy
```

Nhập `yes` để xác nhận.

## 6. GitHub Actions

Workflow nằm tại [`.github/workflows/terraform.yml`](.github/workflows/terraform.yml).

- Pull request: chạy `fmt`, `validate` và `plan`
- Checkov: quét lỗi cấu hình bảo mật và tuân thủ trong `terraform/`
- Push vào `main`: chạy `terraform apply`
- Có thể chạy thủ công trên `main` với lựa chọn `apply` hoặc `destroy`

Workflow dùng `local` backend. File `terraform.tfstate` được lưu trong GitHub Actions Artifact, không dùng S3 hoặc Terraform Cloud. Do AWS Academy VocLabs không cho phép `iam:CreateRole`, cấu hình này không tạo IAM instance profile hoặc VPC Flow Logs.

### Secrets cần tạo

Tạo hai GitHub Environments: `terraform-plan` và `terraform-production`. Thêm các Secrets:

- `AWS_ACCESS_KEY_ID`: Access Key tạm thời từ AWS Academy VocLabs
- `AWS_SECRET_ACCESS_KEY`: Secret Key tạm thời từ AWS Academy VocLabs
- `AWS_SESSION_TOKEN`: Session Token tạm thời từ AWS Academy VocLabs
- `TF_ADMIN_CIDR`: public IP dạng `/32`
- `TF_PUBLIC_KEY`: nội dung file `~/.ssh/id_rsa.pub`

Xóa Secret `AWS_ROLE_ARN` nếu đã tạo trước đó. Các credentials VocLabs có thời hạn, nên phải cập nhật lại ba Secret AWS khi credentials hết hạn. Nên bật approval cho environment `terraform-production`.

Checkov sẽ làm workflow thất bại nếu phát hiện vi phạm. Báo cáo `checkov-report` có thể tải trong phần **Artifacts** của workflow.

### Xóa tài nguyên bằng GitHub Actions

1. Vào tab **Actions** và chọn workflow **Terraform**.
2. Chọn **Run workflow**, branch `main`.
3. Chọn action `destroy`.
4. Bấm **Run workflow** và chờ job **Terraform destroy** hoàn tất.

Đảm bảo ba AWS temporary credentials trong GitHub Secrets vẫn còn hạn trước khi chạy destroy.

## 7. CloudFormation

Template CloudFormation nằm trong thư mục `cloudformation/`. Có thể triển khai bằng:

```bash
cd cloudformation
aws cloudformation deploy \
  --template-file standalone.yaml \
  --stack-name nt548-lab1-cfn \
  --region us-east-1 \
  --parameter-overrides \
    AdminCidr="YOUR_PUBLIC_IP/32" \
    PublicKeyMaterial="$(cat ~/.ssh/id_rsa.pub)" \
  --no-fail-on-empty-changeset
```

Xóa stack:

```bash
aws cloudformation delete-stack \
  --stack-name nt548-lab1-cfn \
  --region us-east-1
```

## Cấu trúc chính

```text
terraform/
├── main.tf
├── variables.tf
├── outputs.tf
├── modules/
└── tests/test_infrastructure.sh

cloudformation/
└── standalone.yaml
```
