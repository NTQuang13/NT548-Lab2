# NT548 Lab 2

## 1. Mô tả

Dự án triển khai hạ tầng AWS bằng Terraform:

- VPC `10.0.0.0/16`
- Một public subnet và một private subnet
- Internet Gateway và NAT Gateway
- Security groups
- Hai EC2 Ubuntu 24.04
- Public EC2 dùng làm bastion host
- Private EC2 không có public IP

Region mặc định là `us-east-1`.

NAT Gateway và EC2 có thể phát sinh chi phí. Hãy xóa tài nguyên sau khi kiểm tra.

## 2. Cài đặt môi trường

Hướng dẫn dưới đây dùng Ubuntu hoặc WSL2.

### 2.1. Cài công cụ cơ bản

```bash
sudo apt update
sudo apt install -y git curl unzip openssh-client   python3 python3-venv gnupg software-properties-common
```

### 2.2. Cài Terraform

```bash
wget -O- https://apt.releases.hashicorp.com/gpg | \
  gpg --dearmor | \
  sudo tee /usr/share/keyrings/hashicorp-archive-keyring.gpg >/dev/null

echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] \
https://apt.releases.hashicorp.com $(. /etc/os-release && echo "$VERSION_CODENAME") main" | \
  sudo tee /etc/apt/sources.list.d/hashicorp.list

sudo apt update
sudo apt install -y terraform
```

### 2.3. Cài AWS CLI v2

```bash
curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" \
  -o /tmp/awscliv2.zip
unzip -q /tmp/awscliv2.zip -d /tmp
sudo /tmp/aws/install --update
```

Kiểm tra công cụ:

```bash
terraform version
aws --version
git --version
ssh -V
```

## 3. Lấy mã nguồn và cấu hình AWS

Clone repository:

```bash
git clone <URL_REPOSITORY>
cd NT548-Lab2
```

Nếu mã nguồn đã có sẵn:

```bash
cd /home/ntquang/Downloads/NT548-Lab2
```

Kiểm tra AWS CLI:

```bash
aws sts get-caller-identity
aws configure get region
```

Nếu dùng AWS Academy VocLabs, credentials là temporary credentials. Có thể cấu hình bằng biến môi trường:

```bash
export AWS_ACCESS_KEY_ID="YOUR_ACCESS_KEY_ID"
export AWS_SECRET_ACCESS_KEY="YOUR_SECRET_ACCESS_KEY"
export AWS_SESSION_TOKEN="YOUR_SESSION_TOKEN"
export AWS_DEFAULT_REGION="us-east-1"
```

Kiểm tra lại:

```bash
aws sts get-caller-identity
```

Không commit các giá trị credentials vào repository.

## 4. Tạo SSH key

Nếu chưa có key:

```bash
ssh-keygen -t rsa -b 4096 -f ~/.ssh/id_rsa
chmod 600 ~/.ssh/id_rsa
chmod 644 ~/.ssh/id_rsa.pub
```

Kiểm tra public key:

```bash
cat ~/.ssh/id_rsa.pub
```

Terraform chỉ dùng file `id_rsa.pub`. Không đưa file `id_rsa` lên GitHub.

## 5. Chạy Terraform trên máy local

### 5.1. Tạo file biến

```bash
cd /home/ntquang/Downloads/NT548-Lab2/terraform
cp terraform.tfvars.example terraform.tfvars

MY_PUBLIC_IP=$(curl -4 -fsS https://ifconfig.me)
sed -i "s#203.0.113.10/32#${MY_PUBLIC_IP}/32#" terraform.tfvars
```

Kiểm tra file `terraform.tfvars`:

```hcl
admin_cidr      = "YOUR_PUBLIC_IP/32"
public_key_path = "~/.ssh/id_rsa.pub"
```

`admin_cidr` phải là public IP hiện tại của máy quản trị ở dạng `/32`.

### 5.2. Khởi tạo và kiểm tra

```bash
terraform init
terraform fmt -recursive
terraform validate
```

Nếu hợp lệ, Terraform sẽ trả về configuration valid.

### 5.3. Quét Checkov local

Tạo virtual environment:

```bash
python3 -m venv .venv-checkov
source .venv-checkov/bin/activate
python -m pip install --upgrade pip checkov
```

Chạy quét:

```bash
checkov -d . --framework terraform
```

Kết quả không được có mục `FAILED`. Các mục `SKIPPED` trong project là các ngoại lệ có chú thích cho public bastion, public subnet hoặc giới hạn quyền AWS Academy.

Thoát virtual environment:

```bash
deactivate
```

### 5.4. Xem plan và triển khai

Xem trước thay đổi:

```bash
terraform plan
```

Đọc kỹ các tài nguyên sẽ tạo, thay đổi hoặc xóa. Nếu đúng, triển khai:

```bash
terraform apply
```

Nhập `yes` khi được hỏi.

## 6. Kiểm tra kết quả triển khai

### 6.1. Xem output Terraform

```bash
terraform output
```

Một số output quan trọng:

```bash
terraform output -raw vpc_id
terraform output -raw public_instance_id
terraform output -raw public_instance_public_ip
terraform output -raw private_instance_id
terraform output -raw private_instance_private_ip
```

### 6.2. Chạy test tự động

```bash
chmod +x tests/test_infrastructure.sh
./tests/test_infrastructure.sh
```

Kết quả thành công:

```text
All infrastructure tests passed.
```

Test kiểm tra VPC, subnet, Internet Gateway, NAT Gateway, route table, security group, Key Pair và trạng thái EC2.

### 6.3. Kiểm tra EC2 bằng AWS CLI

```bash
REGION=$(terraform output -raw aws_region)
PUBLIC_INSTANCE=$(terraform output -raw public_instance_id)
PRIVATE_INSTANCE=$(terraform output -raw private_instance_id)

aws ec2 describe-instances \
  --region "$REGION" \
  --instance-ids "$PUBLIC_INSTANCE" "$PRIVATE_INSTANCE" \
  --query 'Reservations[].Instances[*].[InstanceId,State.Name,PrivateIpAddress,PublicIpAddress]' \
  --output table
```

Public EC2 phải có public IP. Private EC2 phải không có public IP.

### 6.4. Kiểm tra SSH

Đăng nhập public EC2:

```bash
ssh -i ~/.ssh/id_rsa -o IdentitiesOnly=yes \
  ubuntu@$(terraform output -raw public_instance_public_ip)
```

Đăng nhập private EC2 qua public EC2:

```bash
ssh -i ~/.ssh/id_rsa -o IdentitiesOnly=yes \
  -J ubuntu@$(terraform output -raw public_instance_public_ip) \
  ubuntu@$(terraform output -raw private_instance_private_ip)
```

Nếu SSH lỗi, kiểm tra:

- `admin_cidr` có đúng public IP hiện tại không
- private key có đúng cặp với public key không
- EC2 đã ở trạng thái `running` chưa
- security group có cho phép SSH không

## 7. GitHub Actions

Workflow nằm tại [`.github/workflows/terraform.yml`](.github/workflows/terraform.yml).

Workflow thực hiện:

- Pull Request: chạy Checkov, `fmt`, `validate` và `plan`
- Push vào `main`: chạy Checkov và `terraform apply`
- Chạy thủ công trên `main`: chọn `apply` hoặc `destroy`
- Lưu Terraform state trong GitHub Actions Artifact
- Tự import Key Pair `nt548-lab1-rsa` nếu Key Pair tồn tại trên AWS nhưng thiếu trong state

Workflow không sử dụng S3 hoặc Terraform Cloud.

### 7.1. Tạo GitHub Environments

Vào:

```text
Settings → Environments
```

Tạo hai environment:

```text
terraform-plan
terraform-production
```

Nên bật approval cho `terraform-production`.

### 7.2. Tạo GitHub Secrets

Thêm các Secrets vào cả hai environment:

```text
AWS_ACCESS_KEY_ID
AWS_SECRET_ACCESS_KEY
AWS_SESSION_TOKEN
TF_ADMIN_CIDR
TF_PUBLIC_KEY
```

Ý nghĩa:

- `AWS_ACCESS_KEY_ID`: Access Key tạm thời từ AWS Academy
- `AWS_SECRET_ACCESS_KEY`: Secret Key tạm thời
- `AWS_SESSION_TOKEN`: Session Token tạm thời
- `TF_ADMIN_CIDR`: public IP dạng `x.x.x.x/32`
- `TF_PUBLIC_KEY`: toàn bộ nội dung của `~/.ssh/id_rsa.pub`

Credentials AWS Academy có thời hạn. Khi hết hạn, phải lấy lại và cập nhật cả ba Secret AWS.

Nếu trước đây đã tạo `AWS_ROLE_ARN`, có thể xóa vì workflow hiện tại không dùng OIDC IAM Role.

### 7.3. Chạy workflow

Tạo branch và push code:

```bash
git checkout -b terraform-update
git add .
git commit -m "Update Terraform configuration"
git push origin terraform-update
```

Mở Pull Request. Job Checkov và Terraform plan sẽ chạy tự động.

Sau khi plan hợp lệ, merge Pull Request vào `main`. Job Terraform apply sẽ chạy.

Để chạy thủ công:

1. Vào **Actions**.
2. Chọn workflow **Terraform**.
3. Chọn **Run workflow**.
4. Chọn branch `main`.
5. Chọn action `apply` hoặc `destroy`.
6. Bấm **Run workflow**.

Không cần chạy `terraform apply` local trước khi chạy GitHub Actions. Local state và state Artifact của GitHub Actions là hai state khác nhau; nên chọn một nơi quản lý deployment.

## 8. Xóa tài nguyên

### Xóa local

Nếu triển khai bằng local Terraform:

```bash
cd terraform
terraform destroy
```

Nhập `yes`.

### Xóa bằng GitHub Actions

Nếu triển khai bằng GitHub Actions:

1. Cập nhật temporary credentials nếu đã hết hạn.
2. Vào **Actions → Terraform → Run workflow**.
3. Chọn branch `main`.
4. Chọn action `destroy`.
5. Chạy workflow và đợi job **Terraform destroy** hoàn tất.

Không chạy local `terraform destroy` với state khác để xóa hạ tầng do GitHub Actions quản lý.

## 9. CloudFormation

Template CloudFormation nằm ở `cloudformation/standalone.yaml`.

Triển khai:

```bash
cd cloudformation

MY_PUBLIC_IP=$(curl -4 -fsS https://ifconfig.me)

aws cloudformation deploy \
  --template-file standalone.yaml \
  --stack-name nt548-lab1-cfn \
  --region us-east-1 \
  --parameter-overrides \
    AdminCidr="${MY_PUBLIC_IP}/32" \
    PublicKeyMaterial="$(cat ~/.ssh/id_rsa.pub)" \
  --no-fail-on-empty-changeset
```

Xóa stack:

```bash
aws cloudformation delete-stack \
  --stack-name nt548-lab1-cfn \
  --region us-east-1
```

## 10. Cấu trúc thư mục

```text
.github/workflows/terraform.yml

terraform/
├── main.tf
├── variables.tf
├── outputs.tf
├── versions.tf
├── modules/
│   ├── compute/
│   ├── network/
│   └── security-groups/
└── tests/test_infrastructure.sh

cloudformation/
└── standalone.yaml
```
