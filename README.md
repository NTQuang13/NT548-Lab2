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

Region mặc định là `ap-southeast-2`.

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

Với tài khoản AWS cá nhân, cấu hình AWS CLI bằng profile:

```bash
aws configure --profile nt548-personal
export AWS_PROFILE="nt548-personal"
export AWS_DEFAULT_REGION="ap-southeast-2"
```

Nhập Access Key và Secret Access Key của IAM user khi được hỏi. Không sử dụng root access key cho hoạt động hằng ngày.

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

Kết quả không được có mục `FAILED`. Các mục `SKIPPED` trong project là các ngoại lệ có chú thích cho public bastion, public subnet hoặc phạm vi của bài lab.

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
AWS_ROLE_ARN
TF_ADMIN_CIDR
TF_PUBLIC_KEY
```

Ý nghĩa:

- `AWS_ROLE_ARN`: ARN của IAM role cho GitHub Actions, ví dụ `arn:aws:iam::123456789012:role/nt548-github-actions`
- `TF_ADMIN_CIDR`: public IP dạng `x.x.x.x/32`
- `TF_PUBLIC_KEY`: toàn bộ nội dung của `~/.ssh/id_rsa.pub`

IAM role cần trust GitHub OIDC với điều kiện repository và branch `main`. Workflow đã bật `id-token: write` và dùng `role-to-assume`; không cần lưu Access Key trong GitHub Secrets.

Khi tạo trust relationship cho role, dùng OIDC provider:

```text
arn:aws:iam::<ACCOUNT_ID>:oidc-provider/token.actions.githubusercontent.com
```

với điều kiện:

```text
aud = sts.amazonaws.com
sub = repo:<GITHUB_OWNER>/<GITHUB_REPOSITORY>:ref:refs/heads/main
```

Role cũng cần quyền triển khai Terraform trong project. Chỉ giới hạn trust policy vào đúng repository của bạn, không dùng wildcard cho toàn bộ GitHub.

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

1. Kiểm tra IAM role OIDC và `AWS_ROLE_ARN` còn đúng.
2. Vào **Actions → Terraform → Run workflow**.
3. Chọn branch `main`.
4. Chọn action `destroy`.
5. Chạy workflow và đợi job **Terraform destroy** hoàn tất.

Không chạy local `terraform destroy` với state khác để xóa hạ tầng do GitHub Actions quản lý.

## 9. Kiểm tra CloudFormation bằng CodeBuild

Mã CloudFormation được kiểm tra bằng AWS CodeBuild với hai công cụ:

- `cfn-lint`: kiểm tra cú pháp, schema và các lỗi phổ biến của template.
- `Taskcat`: tạo stack kiểm thử trên AWS, kiểm tra stack có triển khai được hay không, sau đó xóa stack kiểm thử.

Các file liên quan:

```text
buildspec.yml
cloudformation/.taskcat.yml
cloudformation/*.yaml
```

Buildspec kiểm tra `cloudformation/*.yaml`, sau đó chạy Taskcat với template `standalone.yaml`. Taskcat dùng một SSH key tạm thời được tạo trong CodeBuild, vì vậy không cần lưu private key trong GitHub hoặc AWS Secrets Manager.

Taskcat cần một S3 bucket để upload template trước khi tạo stack. Hãy tạo bucket bằng AWS CLI và đặt biến môi trường CodeBuild:

```text
TASKCAT_S3_BUCKET=ten-bucket-da-ton-tai
```

Không ghi `s3://` và không ghi ARN, chỉ ghi tên bucket.

### 9.1. Chuẩn bị trước khi tạo CodeBuild project

CodeBuild chạy `buildspec.yml` ở thư mục gốc repository. Taskcat cần S3 để upload template, vì vậy cần chuẩn bị:

1. Một S3 bucket đã tồn tại tại region `ap-southeast-2`, ví dụ `nt548-taskcat-123456`.
2. Tên bucket, không có `s3://` và không có ARN.
3. Service role CodeBuild có quyền dùng bucket và tạo/xóa tài nguyên kiểm thử.

Service role CodeBuild phải có quyền sử dụng bucket. Nếu role bị `explicit deny` toàn bộ quyền S3, Taskcat không thể triển khai.

Các quyền tối thiểu cần có:

```text
s3:GetBucketLocation
s3:ListBucket
s3:PutObject
s3:GetObject
s3:DeleteObject
cloudformation:CreateStack
cloudformation:DescribeStacks
cloudformation:DescribeStackEvents
cloudformation:DeleteStack
ec2:Describe*
ec2:CreateTags
ec2:RunInstances
ec2:TerminateInstances
ec2:CreateKeyPair
ec2:ImportKeyPair
ec2:DeleteKeyPair
ec2:CreateVpc
ec2:DeleteVpc
ec2:CreateSubnet
ec2:DeleteSubnet
ec2:CreateRouteTable
ec2:DeleteRouteTable
ec2:CreateRoute
ec2:ReplaceRoute
ec2:DeleteRoute
ec2:CreateInternetGateway
ec2:AttachInternetGateway
ec2:DetachInternetGateway
ec2:DeleteInternetGateway
ec2:AllocateAddress
ec2:ReleaseAddress
ec2:CreateNatGateway
ec2:DeleteNatGateway
ssm:GetParameter
```

Trong tài khoản bị quản lý, dùng role được cấp sẵn và kiểm tra quyền thực tế thay vì tự tạo IAM role.

### 9.1.1. Tạo S3 bucket bằng AWS CLI

Đăng nhập AWS CLI bằng credentials hợp lệ trước, sau đó chạy:

```bash
export AWS_DEFAULT_REGION="ap-southeast-2"
export AWS_ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
export TASKCAT_S3_BUCKET="nt548-taskcat-${AWS_ACCOUNT_ID}-$(date +%s)"

aws s3api create-bucket \
  --bucket "$TASKCAT_S3_BUCKET" \
  --region "$AWS_DEFAULT_REGION" \
  --create-bucket-configuration LocationConstraint="$AWS_DEFAULT_REGION"

aws s3api put-public-access-block \
  --bucket "$TASKCAT_S3_BUCKET" \
  --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

aws s3api put-bucket-encryption \
  --bucket "$TASKCAT_S3_BUCKET" \
  --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'

echo "$TASKCAT_S3_BUCKET"
```

Với `us-east-1`, bỏ dòng `--create-bucket-configuration`. Các region khác, trong đó có `ap-southeast-2`, phải giữ dòng này.

Nếu lệnh trả về `AccessDenied` hoặc `explicit deny`, kiểm tra IAM policy, SCP và region của tài khoản:

```bash
export TASKCAT_S3_BUCKET="ten-bucket-duoc-cap"
```

### 9.1.2. Tạo IAM service role bằng Console

1. Vào **IAM → Roles → Create role**.
2. Chọn **AWS service → CodeBuild**.
3. Gắn các policy:

```text
AWSCloudFormationFullAccess
AmazonEC2FullAccess
AmazonSSMReadOnlyAccess
```

4. Tạo inline policy cho bucket Taskcat với các quyền `s3:GetBucketLocation`, `s3:ListBucket`, `s3:PutObject`, `s3:GetObject`, `s3:DeleteObject`.
5. Giới hạn resource policy vào bucket vừa tạo:

```text
arn:aws:s3:::TEN_BUCKET
arn:aws:s3:::TEN_BUCKET/*
```

6. Đặt tên role, ví dụ `nt548-lab2-codebuild-role`.

Nếu không tạo được role, kiểm tra quyền IAM của tài khoản hoặc dùng service role CodeBuild đã có sẵn. `explicit deny` không thể bị ghi đè bằng policy `Allow` thông thường.

### 9.2. Tạo CodeBuild project bằng Console

1. Vào **CodeBuild → Build projects → Create build project**.
2. Đặt tên: `nt548-lab2-cloudformation-check`.
3. Chọn repository GitHub và branch cần kiểm tra.
4. Chọn **Managed image → Ubuntu → Standard**.
5. Chọn image mới nhất có Python 3.
6. Tắt **Privileged mode**.
7. Chọn buildspec file: `buildspec.yml`.
8. Chọn service role vừa tạo.
9. Thêm environment variable:

```text
Name: TASKCAT_S3_BUCKET
Value: TEN_BUCKET
Type: Plaintext
```

10. Chọn **Create build project**.

CodeBuild tự dùng credentials của service role; không thêm AWS access key vào environment variables.

### 9.3. Chạy build bằng Console

1. Mở CodeBuild project.
2. Chọn **Start build**.
3. Chọn commit hoặc branch cần kiểm tra.
4. Chọn **Start build**.
5. Mở **Build logs → View entire log**.

Build thực hiện theo thứ tự:

```text
cfn-lint → tạo SSH key tạm → Taskcat tạo stack → kiểm tra → xóa stack
```

Kết quả thành công phải có:

```text
cfn-lint and Taskcat completed successfully.
BUILD State: SUCCEEDED
```

### 9.4. Xử lý lỗi thường gặp

- `TASKCAT_S3_BUCKET must be set`: chưa thêm biến môi trường `TASKCAT_S3_BUCKET`.
- `s3:CreateBucket explicit deny`: bucket chưa được cấu hình hoặc Taskcat vẫn đang cố tự tạo bucket. Kiểm tra đúng tên bucket và service role có quyền trên bucket.
- `s3:PutObject AccessDenied`: role được dùng bucket nhưng chưa được phép upload object.
- `CREATE_FAILED`: mở CloudFormation Events và xem resource lỗi đầu tiên.
- `cfn-lint` lỗi: sửa template theo file và số dòng được in trong log.

Nếu build bị dừng giữa chừng, vào **CloudFormation → Stacks**, tìm stack có tên bắt đầu bằng `tCaT-nt548-lab2-cfn`, rồi xóa stack sau khi đã xem lỗi. Taskcat sẽ tự xóa stack sau build thành công.

Taskcat tạo NAT Gateway, EC2 và tài nguyên mạng nên có thể phát sinh chi phí. Chỉ chạy khi cần kiểm thử và kiểm tra stack còn sót sau mỗi build.

### 9.3. Chạy kiểm tra local tương đương

```bash
cd /home/ntquang/Downloads/NT548-Lab2
python3 -m venv .venv-cfn
source .venv-cfn/bin/activate
python -m pip install --upgrade pip 'setuptools<81' cfn-lint junit-xml taskcat

cfn-lint --ignore-checks W3002 W3005 -t cloudformation/*.yaml

cp cloudformation/.taskcat.yml /tmp/nt548-taskcat.yml
PUBLIC_KEY_MATERIAL="$(cat ~/.ssh/id_rsa.pub)"
sed -i "s|__PUBLIC_KEY_MATERIAL__|${PUBLIC_KEY_MATERIAL}|" /tmp/nt548-taskcat.yml
(cd cloudformation && taskcat test run -i /tmp/nt548-taskcat.yml)

deactivate
```

Lệnh local cần AWS credentials hợp lệ. File `.taskcat.yml` dùng placeholder cho public key; các lệnh trên tạo bản cấu hình tạm trong `/tmp` và không thay đổi file trong repository. CodeBuild tự thực hiện bước thay thế này trong `buildspec.yml`.

## 10. CloudFormation

Template CloudFormation nằm ở `cloudformation/standalone.yaml`.

Triển khai:

```bash
cd cloudformation

MY_PUBLIC_IP=$(curl -4 -fsS https://ifconfig.me)

aws cloudformation deploy \
  --template-file standalone.yaml \
  --stack-name nt548-lab1-cfn \
  --region ap-southeast-2 \
  --parameter-overrides \
    AdminCidr="${MY_PUBLIC_IP}/32" \
    PublicKeyMaterial="$(cat ~/.ssh/id_rsa.pub)" \
  --no-fail-on-empty-changeset
```

Xóa stack:

```bash
aws cloudformation delete-stack \
  --stack-name nt548-lab1-cfn \
  --region ap-southeast-2
```

## 11. Cấu trúc thư mục

```text
.github/workflows/terraform.yml
buildspec.yml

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
├── main.yaml
├── network.yaml
├── security-groups.yaml
├── compute.yaml
├── standalone.yaml
├── .taskcat.yml
└── tests/test_infrastructure.sh
```
