# NT548 – Bài thực hành 01

Mã nguồn triển khai hạ tầng AWS bằng Terraform và CloudFormation. Tài liệu này hướng dẫn hoàn thành phần Terraform và GitHub Actions trước; phần CloudFormation được đặt ở cuối để thực hiện sau.

Hạ tầng Terraform tạo:

- VPC `10.0.0.0/16`.
- Một public subnet và một private subnet tại `ap-southeast-1a`.
- Internet Gateway, NAT Gateway, Elastic IP và route tables.
- Security groups cho public/private EC2.
- Một public EC2 và một private EC2 chạy Ubuntu Server 24.04 LTS.

NAT Gateway và EC2 có thể phát sinh chi phí AWS. Hãy xóa tài nguyên sau khi kiểm tra.

## 1. Cài đặt môi trường

Cần chuẩn bị:

- Tài khoản AWS và quyền tạo/xóa VPC, EC2, NAT Gateway, Elastic IP, security group và S3.
- AWS CLI.
- Terraform phiên bản `>= 1.6.0`.
- Python 3 và `venv` để chạy Checkov local.
- Git.

Kiểm tra AWS CLI và Terraform:

```bash
aws --version
terraform version
aws sts get-caller-identity
```

Nếu chưa cấu hình AWS CLI:

```bash
aws configure
```

Chọn region mặc định là `ap-southeast-1`.

Tạo SSH key nếu máy chưa có:

```bash
ssh-keygen -t rsa -b 4096 -f ~/.ssh/id_rsa
```

Chỉ sử dụng file `~/.ssh/id_rsa.pub` trong Terraform. Không đưa private key `~/.ssh/id_rsa` lên GitHub.

## 2. Cấu hình Terraform local

Từ thư mục gốc của repository:

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
```

Mở `terraform.tfvars` và thay `admin_cidr` bằng địa chỉ IPv4 public hiện tại, thêm `/32`:

```bash
curl -4 ifconfig.me
```

Ví dụ:

```hcl
admin_cidr      = "203.0.113.10/32"
public_key_path = "~/.ssh/id_rsa.pub"
```

## 3. Tạo S3 bucket lưu Terraform state

Tạo bucket một lần. Tên bucket phải duy nhất trên toàn AWS:

```bash
aws s3api create-bucket \
  --bucket YOUR_UNIQUE_TF_STATE_BUCKET \
  --region ap-southeast-1 \
  --create-bucket-configuration LocationConstraint=ap-southeast-1
```

Khởi tạo Terraform và trỏ state về bucket:

```bash
terraform init \
  -reconfigure \
  -backend-config="bucket=YOUR_UNIQUE_TF_STATE_BUCKET" \
  -backend-config="key=nt548-lab1/terraform.tfstate" \
  -backend-config="region=ap-southeast-1"
```

## 4. Kiểm tra mã Terraform bằng Checkov

Cài Checkov local:

```bash
cd ..
python3 -m venv .checkov-venv
source .checkov-venv/bin/activate
python -m pip install --upgrade pip checkov
```

Chạy kiểm tra từ thư mục gốc repository:

```bash
checkov -d terraform --framework terraform
```

Thoát môi trường Python sau khi kiểm tra:

```bash
deactivate
```

## 5. Chạy Terraform local

Quay lại thư mục Terraform:

```bash
cd terraform
terraform fmt -recursive
terraform validate
terraform plan
terraform apply
```

Khi được hỏi xác nhận, nhập `yes`.

Xem các output sau khi triển khai:

```bash
terraform output
terraform output public_instance_public_ip
terraform output private_instance_private_ip
```

Kết nối SSH vào public EC2:

```bash
ssh -i ~/.ssh/id_rsa -o IdentitiesOnly=yes \
  ubuntu@$(terraform output -raw public_instance_public_ip)
```

Kết nối đến private EC2 thông qua public EC2:

```bash
ssh -i ~/.ssh/id_rsa -o IdentitiesOnly=yes \
  -J ubuntu@$(terraform output -raw public_instance_public_ip) \
  ubuntu@$(terraform output -raw private_instance_private_ip)
```

## 6. Kiểm tra kết quả triển khai

Chạy test có sẵn:

```bash
./tests/test_infrastructure.sh
```

Test kiểm tra VPC, subnet, Internet Gateway, NAT Gateway, route tables, security groups, key pair và trạng thái hai EC2.

Có thể kiểm tra nhanh các output:

```bash
terraform output vpc_id
terraform output public_instance_public_ip
terraform output private_instance_private_ip
```

## 7. Tự động kiểm tra và triển khai bằng GitHub Actions

Workflow [`.github/workflows/terraform.yml`](.github/workflows/terraform.yml) chạy theo thứ tự:

1. Checkov kiểm tra bảo mật và tuân thủ mã Terraform.
2. `terraform init`.
3. `terraform fmt -check`.
4. `terraform validate`.
5. `terraform plan`.
6. `terraform apply` khi push vào `main` hoặc chạy workflow thủ công.

Workflow chạy khi:

- Tạo hoặc cập nhật Pull Request có thay đổi trong `terraform/`.
- Push vào nhánh `main`.
- Chọn **Run workflow** trong tab **Actions**.

### GitHub Secrets

Vào **Repository → Settings → Secrets and variables → Actions** và tạo các Repository secrets:

- `AWS_ACCESS_KEY_ID`: AWS access key.
- `AWS_SECRET_ACCESS_KEY`: AWS secret access key.
- `TF_STATE_BUCKET`: tên S3 bucket lưu state.
- `TF_ADMIN_CIDR`: IPv4 public của bạn dạng `/32`, ví dụ `203.0.113.10/32`.
- `TF_PUBLIC_KEY`: nội dung file `~/.ssh/id_rsa.pub`.

Không lưu private key hoặc `terraform.tfstate` vào repository.

### Đưa workflow lên GitHub lần đầu

Nếu các file Terraform hoặc workflow chưa có trên GitHub, push một lần từ thư mục gốc repository:

```bash
git add .
git commit -m "Add Terraform deployment and security checks"
git push origin main
```

Sau đó vào **GitHub → Actions → Terraform** để xem kết quả các bước **Checkov security scan**, **Terraform validate**, **Terraform plan** và **Terraform apply**.

### Chạy lại workflow khi không có thay đổi

Nếu code và workflow đã có sẵn trên GitHub, không cần push lại. Chọn:

`Actions → Terraform → Run workflow → Run workflow`

Hoặc mở lần chạy trước và chọn **Re-run all jobs**.

Cách này dùng khi muốn chạy lại Checkov/Terraform, triển khai lại sau khi sửa GitHub Secrets hoặc khi workflow trước đó bị lỗi tạm thời.

Sau khi workflow thành công, có thể kiểm tra lại từ máy local bằng `terraform output` và `./tests/test_infrastructure.sh`. Máy local phải được khởi tạo cùng S3 backend ở mục 3.

## 8. Xóa tài nguyên Terraform

Sau khi hoàn tất kiểm tra:

```bash
cd terraform
terraform destroy
```

Nhập `yes` khi được hỏi xác nhận.

## 9. Phần tiếp theo: CloudFormation

Sau khi hoàn thành phần Terraform, có thể kiểm tra và triển khai CloudFormation bằng template đơn [cloudformation/standalone.yaml](cloudformation/standalone.yaml). Phần này không dùng Terraform state.

### Cài đặt công cụ kiểm tra local

```bash
python3.11 -m venv .cfn-venv
source .cfn-venv/bin/activate
python -m pip install --upgrade pip 'setuptools<81' cfn-lint taskcat
```

Kiểm tra cú pháp và schema CloudFormation:

```bash
cfn-lint cloudformation/standalone.yaml
```

`cfn-lint` trả về thành công khi template không có lỗi. Chạy Taskcat cần AWS credentials, vì Taskcat sẽ tạo một stack kiểm thử rồi xóa stack sau khi kiểm tra:

```bash
cd cloudformation
cat > .taskcat_overrides.yml <<EOF
AdminCidr: "$(curl -4 ifconfig.me)/32"
PublicKeyMaterial: "$(cat ~/.ssh/id_rsa.pub)"
EOF
```

Chạy Taskcat:

```bash
taskcat test run
```

Kết quả được ghi trong thư mục `taskcat_outputs/`. Xóa môi trường Python sau khi kiểm tra:

```bash
cd ..
deactivate
```

### Chạy cfn-lint và Taskcat bằng AWS CodeBuild

File [buildspec.yml](buildspec.yml) cài `cfn-lint` và `taskcat`, kiểm tra template, sau đó chạy Taskcat cho `cloudformation/standalone.yaml`. Taskcat tạo stack kiểm thử tại `ap-southeast-1` với tên key pair riêng cho mỗi lần chạy và tự xóa stack sau khi test thành công.

1. Push `buildspec.yml`, `cloudformation/.taskcat.yml` và mã nguồn lên GitHub.
2. Mở **AWS CodeBuild → Create build project**.
3. Chọn source là repository GitHub và branch `main`.
4. Chọn managed image Ubuntu/Standard, runtime Docker và dùng buildspec ở thư mục gốc (`buildspec.yml`).
5. Tạo hoặc chọn CodeBuild service role có quyền chạy CloudFormation và tạo/xóa các tài nguyên EC2, VPC, security group, Elastic IP, NAT Gateway và S3.

Taskcat cần tạo bucket tạm có tên bắt đầu bằng `tcat-`. Nếu build báo `s3:CreateBucket AccessDenied`, thêm inline policy sau vào CodeBuild service role:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "s3:CreateBucket",
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "s3:ListBucket",
        "s3:GetBucketLocation",
        "s3:PutBucketVersioning",
        "s3:PutBucketAcl",
        "s3:PutBucketTagging",
        "s3:PutBucketPolicy",
        "s3:DeleteBucketPolicy",
        "s3:DeleteBucket"
      ],
      "Resource": "arn:aws:s3:::tcat-*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "s3:PutObject",
        "s3:GetObject",
        "s3:DeleteObject"
      ],
      "Resource": "arn:aws:s3:::tcat-*/*"
    }
  ]
}
```

Vào **IAM → Roles → codebuild-lab2-service-role → Add permissions → Create inline policy**, chọn **JSON**, dán policy trên và lưu lại. Sau đó chạy lại build. Role cũng cần các quyền CloudFormation/EC2/VPC tương ứng để Taskcat tạo stack kiểm thử.

Nếu build báo thiếu `cloudformation:CreateStack`, `cloudformation:DeleteStack` hoặc `cloudformation:ListStacks`, gắn thêm managed policy `AWSCloudFormationFullAccess` cho role. Vì template tạo EC2, VPC, NAT Gateway và security groups, gắn thêm `AmazonEC2FullAccess` cho bài lab để CloudFormation có quyền tạo các tài nguyên này.

Template sử dụng public SSM Parameter để lấy AMI Ubuntu. Nếu build báo thiếu `ssm:GetParameters`, thêm inline policy sau:

```json
{
  "Effect": "Allow",
  "Action": [
    "ssm:GetParameters",
    "ssm:DeleteParameter"
  ],
  "Resource": [
    "arn:aws:ssm:ap-southeast-1::parameter/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id",
    "arn:aws:ssm:ap-southeast-1:680780727991:parameter/ec2/keypair/*"
  ]
}
```

Hoặc gắn managed policy `AmazonSSMFullAccess` cho `codebuild-lab2-service-role` (quyền rộng hơn).

Nếu Taskcat đã để lại stack ở trạng thái `DELETE_FAILED`, sau khi cập nhật quyền hãy xóa lại stack đó trước khi chạy build mới:

```bash
aws cloudformation delete-stack \
  --stack-name tCaT-nt548-lab1-cfn-default-2916e64e17db496ca176230785cfe79b \
  --region ap-southeast-1
```

Kiểm tra stack đã được xóa bằng `aws cloudformation wait stack-delete-complete --stack-name <tên-stack> --region ap-southeast-1`. Nếu xóa vẫn lỗi, xem mục **Events** của stack trong CloudFormation để biết tài nguyên và quyền còn thiếu.

6. Thêm environment variables trong CodeBuild:

   - `CFN_ADMIN_CIDR`: IPv4 quản trị dạng `/32`, ví dụ `203.0.113.10/32`.
   - `CFN_PUBLIC_KEY`: nội dung `~/.ssh/id_rsa.pub`.

7. Chọn **Start build**.

Xem kết quả tại **CodeBuild → Build projects → tên project → Build history → Build logs**. Build thành công khi hai bước `cfn-lint` và `taskcat test run` đều thành công. `cfn-lint` kiểm tra template; Taskcat kiểm tra khả năng tạo stack thực tế.

### Triển khai CloudFormation thủ công

Nếu muốn triển khai stack thật bằng AWS CLI:

```bash
cd cloudformation
export AWS_REGION=ap-southeast-1
export STACK_NAME=nt548-lab1-cfn-single
export ADMIN_CIDR=YOUR_PUBLIC_IP/32
export PUBLIC_KEY_MATERIAL="$(cat ~/.ssh/id_rsa.pub)"
```

Triển khai stack:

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

## Cấu trúc thư mục

```text
terraform/
├── modules/
├── tests/test_infrastructure.sh
├── backend.tf
└── terraform.tfvars.example

cloudformation/
├── standalone.yaml
├── .taskcat.yml
├── main.yaml
├── network.yaml
├── security-groups.yaml
├── compute.yaml
└── tests/test_infrastructure.sh

.github/workflows/
└── terraform.yml

buildspec.yml
```
