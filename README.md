# NT548 – Bài thực hành 01

Mã nguồn triển khai hạ tầng AWS bằng Terraform và CloudFormation. Thực hiện lần lượt: triển khai bằng Terraform, tự động hóa bằng GitHub Actions, rồi kiểm tra bảo mật bằng Checkov. Phần CloudFormation nằm ở cuối.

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
- Python 3 và `venv` để chạy Checkov local; Python 3.11 để chạy Taskcat local.
- Git.
- `curl` để lấy IPv4 public cho quy tắc SSH.

Trên Ubuntu, cài các công cụ hệ thống:

```bash
sudo apt update
sudo apt install -y git curl python3-venv
```

Cài [AWS CLI v2](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) và [Terraform](https://developer.hashicorp.com/terraform/install) theo hệ điều hành của bạn. Phần CloudFormation cần Python 3.11; nếu máy chưa có `python3.11`, cài bản này trước khi tạo `.cfn-venv`. Kiểm tra công cụ:

```bash
git --version
python3 --version
python3.11 --version
curl --version
```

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

Chọn region mặc định là `ap-southeast-1`. Kiểm tra tài khoản và region trước khi triển khai:

```bash
aws configure get region
aws sts get-caller-identity --query Account --output text
```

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

## 4. Triển khai bằng Terraform local

Trong thư mục `terraform` sau bước 3, chạy:

```bash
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

## 5. Kiểm tra kết quả triển khai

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

## 6. Tự động triển khai bằng GitHub Actions

Workflow [`.github/workflows/terraform.yml`](.github/workflows/terraform.yml) tự chạy Terraform theo thứ tự:

1. `terraform init`.
2. `terraform fmt -check`.
3. `terraform validate`.
4. `terraform plan`.
5. `terraform apply` khi push vào `main` hoặc chạy workflow thủ công.

Workflow còn chạy Checkov trước các lệnh Terraform; xem mục 7.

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

## 7. Tích hợp Checkov để kiểm tra Terraform

Workflow ở mục 6 đã có bước **Checkov security scan** chạy trước `terraform init`. Bước này kiểm tra mã trong `terraform/`; cấu hình `soft_fail: true` nên kết quả Checkov được báo trong log nhưng không làm dừng bước triển khai.

Để kiểm tra tương tự trên máy local, chạy từ thư mục gốc repository:

```bash
python3 -m venv .checkov-venv
source .checkov-venv/bin/activate
python -m pip install --upgrade pip checkov
checkov -d terraform --framework terraform
deactivate
```

Xem kết quả trên GitHub tại **Actions → Terraform → lần chạy mới nhất → Checkov security scan**.

## 8. Xóa tài nguyên Terraform

Sau khi hoàn tất kiểm tra:

```bash
cd terraform
terraform destroy
```

Nhập `yes` khi được hỏi xác nhận.

## 9. Phần tiếp theo: CloudFormation

Sau khi hoàn thành phần Terraform, thực hiện lần lượt: triển khai CloudFormation thủ công, kiểm tra bằng CodeBuild với cfn-lint và Taskcat, rồi tự động hóa bằng CodePipeline từ CodeCommit. Phần này dùng template đơn [cloudformation/standalone.yaml](cloudformation/standalone.yaml) và không dùng Terraform state.

### Bước 1. Triển khai CloudFormation thủ công

Từ thư mục gốc repository, chuẩn bị thông số:

```bash
cd cloudformation
export AWS_REGION=ap-southeast-1
export STACK_NAME=nt548-lab1-cfn-single
export ADMIN_CIDR="$(curl -4 ifconfig.me)/32"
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
    KeyPairName=nt548-lab1-cfn-manual-rsa \
  --no-fail-on-empty-changeset
```

Kiểm tra kết quả triển khai:

```bash
aws cloudformation describe-stacks --stack-name "$STACK_NAME" --region "$AWS_REGION" \
  --query 'Stacks[0].[StackStatus,Outputs]' --output json
./tests/test_infrastructure.sh
cd ..
```

Stack thành công có trạng thái `CREATE_COMPLETE` hoặc `UPDATE_COMPLETE`; script kiểm tra VPC, mạng, security groups, key pair và EC2. Stack thủ công có tên riêng với stack do CodePipeline triển khai ở bước 3.

### Bước 2. Kiểm tra bằng AWS CodeBuild với cfn-lint và Taskcat

Nếu muốn thử hai công cụ trên máy local trước, từ thư mục gốc repository chạy:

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

Template không có Lambda, nên [cloudformation/.taskcat.yml](cloudformation/.taskcat.yml) đặt `package_lambda: false`; Taskcat không cần kết nối Docker. Cảnh báo `pkg_resources is deprecated` không làm lệnh thất bại.

Kết quả được ghi trong thư mục `taskcat_outputs/`. Xóa môi trường Python sau khi kiểm tra:

```bash
cd ..
deactivate
```

#### Chạy cfn-lint và Taskcat bằng AWS CodeBuild

File [buildspec.yml](buildspec.yml) cài `cfn-lint` và `taskcat`, kiểm tra template, sau đó chạy Taskcat cho `cloudformation/standalone.yaml`. Taskcat tạo stack kiểm thử tại `ap-southeast-1` với tên key pair riêng cho mỗi lần chạy và tự xóa stack sau khi test thành công.

1. Push `buildspec.yml`, `cloudformation/.taskcat.yml` và mã nguồn lên GitHub.
2. Mở **AWS CodeBuild → Create build project**.
3. Chọn source là repository GitHub và branch `main`.
4. Chọn managed image Ubuntu/Standard, runtime Docker và dùng buildspec ở thư mục gốc (`buildspec.yml`).
5. Tạo hoặc chọn **CodeBuild service role** (ví dụ `codebuild-lab2-service-role`). Trong **IAM → Roles → role này → Add permissions → Attach policies**, gắn bốn managed policies cho bài lab: `AWSCloudFormationFullAccess`, `AmazonEC2FullAccess`, `AmazonSSMFullAccess` và `AmazonS3FullAccess`. Các quyền này phục vụ tạo/xóa stack, EC2/VPC, đọc AMI từ SSM và bucket tạm `tcat-*` của Taskcat. Giữ policy mặc định của CodeBuild để ghi log và đọc artifact. Kiểm tra đúng tên role trong cấu hình CodeBuild; đây là các quyền rộng dành cho role bài lab.

Nếu build cũ để lại stack `DELETE_FAILED`, xem **CloudFormation → Stacks → Events**, xử lý quyền còn thiếu rồi xóa lại stack đó trước khi chạy build mới.

6. Thêm environment variables trong CodeBuild:

   - `CFN_ADMIN_CIDR`: IPv4 quản trị dạng `/32`, ví dụ `203.0.113.10/32`.
   - `CFN_PUBLIC_KEY`: nội dung `~/.ssh/id_rsa.pub`.

7. Chọn **Start build**.

Xem kết quả tại **CodeBuild → Build projects → tên project → Build history → Build logs**. Build thành công khi hai bước `cfn-lint` và `taskcat test run` đều thành công. `cfn-lint` kiểm tra template; Taskcat kiểm tra khả năng tạo stack thực tế.

### Bước 3. Tự động build và deploy bằng CodePipeline từ CodeCommit

Pipeline dùng `buildspec.yml` để chạy cfn-lint và Taskcat, rồi dùng [deployspec.yml](deployspec.yml) để triển khai `cloudformation/standalone.yaml`. Dùng cùng một CodeBuild project cho hai stage.

1. Trong **CodeCommit** (region `ap-southeast-1`), tạo repository `NT548-Lab2`. Để dùng `git push` qua HTTPS từ máy local, Git cần một cặp **username/password riêng cho CodeCommit** do IAM cấp; đây không phải AWS access key hay mật khẩu đăng nhập AWS. CodePipeline dùng service role riêng để đọc repository, không dùng cặp Git credentials này.

   - Vào **IAM → Users**, chọn IAM user bạn dùng để đẩy mã (hoặc tạo user mới). Ở **Permissions → Add permissions**, gắn `AWSCodeCommitPowerUser` cho user này để có quyền tạo repository và `GitPush`. Không gắn policy này vào CodeBuild service role.
   - Mở tab **Security credentials** của user, tìm **HTTPS Git credentials for AWS CodeCommit** rồi chọn **Generate credentials** (một số giao diện hiển thị **Generate API key → AWS CodeCommit**). Sao chép hoặc tải username/password vừa tạo và cất giữ; IAM chỉ hiển thị password khi tạo.
   - Nếu bạn đăng nhập AWS bằng SSO, role tạm thời hoặc root, cách tạo Git credentials cho IAM user này không áp dụng. Dùng [git-remote-codecommit](https://docs.aws.amazon.com/codecommit/latest/userguide/setting-up-git-remote-codecommit.html) với AWS CLI thay thế.

   Sau đó push branch `main` từ thư mục dự án:

   ```bash
   git add README.md buildspec.yml deployspec.yml cloudformation/
   git commit -m "Add CodePipeline deployment"
   git remote add codecommit https://git-codecommit.ap-southeast-1.amazonaws.com/v1/repos/NT548-Lab2
   git push codecommit main
   ```

   Nếu remote `codecommit` đã có, bỏ qua lệnh `git remote add`. Nếu đã commit các file, bỏ qua `git add` và `git commit`. Khi `git push` hỏi **Username** và **Password**, nhập cặp Git credentials vừa tạo. Kiểm tra repository `NT548-Lab2` trên CodeCommit có branch `main` và các file mã nguồn; không đưa credentials vào Git hoặc README.

2. Vào **CodePipeline → Create pipeline → Build custom pipeline** tại `ap-southeast-1`. Đặt tên pipeline, tạo service role mặc định và dùng S3 artifact bucket mặc định. Ở **Source**, chọn **AWS CodeCommit**, repository `NT548-Lab2`, branch `main`, output artifact `SourceArtifact` (định dạng ZIP mặc định).
3. Ở **Build**, chọn **AWS CodeBuild** rồi chọn CodeBuild project đã có hoặc **Create project**. Project dùng `buildspec.yml`, role và hai environment variables `CFN_ADMIN_CIDR` (IPv4 `/32`) và `CFN_PUBLIC_KEY` (nội dung `~/.ssh/id_rsa.pub`) như mục CodeBuild ở trên. Input artifact là `SourceArtifact`; không cần output artifact. Mục **Source: CodePipeline** của project có nghĩa là CodeBuild nhận mã từ stage Source của pipeline. Nếu dùng project có webhook GitHub, tắt webhook để tránh build trùng.
4. Chọn **Skip test stage**, sau đó **Skip deploy stage** và **Create pipeline**. Nút Skip deploy xuất hiện khi đã thêm Build. Mở pipeline vừa tạo → **Edit → Add stage**, đặt tên `Deploy`. Thêm action loại **Build**, provider **AWS CodeBuild**: đặt tên `DeployCloudFormation`, chọn cùng project ở bước 3, input `SourceArtifact`, không cần output, đặt **Buildspec override** là `deployspec.yml`. Lưu action và pipeline, rồi chọn **Release change**.

CodePipeline có service role riêng để đọc CodeCommit và gọi CodeBuild; bốn managed policies ở trên thuộc **CodeBuild service role**. Nếu action Build hoặc Deploy có **Service role override** và báo thiếu `iam:PassRole`, bỏ override để dùng role mặc định của CodeBuild project. Nếu cần giữ override, vào **IAM → Roles → CodePipeline service role → Add permissions → Create inline policy** và cho phép pass đúng CodeBuild role (thay `YOUR_ACCOUNT_ID` và tên/path role bằng giá trị trong thông báo lỗi):

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Action": "iam:PassRole",
    "Resource": "arn:aws:iam::YOUR_ACCOUNT_ID:role/service-role/codebuild-lab2-service-role",
    "Condition": { "StringEquals": { "iam:PassedToService": "codebuild.amazonaws.com" } }
  }]
}
```

### Kiểm tra kết quả CodePipeline

Trong **CodePipeline → pipeline vừa tạo**, cả ba stage **Source → Build → Deploy** phải hiện **Succeeded**. Chọn **Details** ở Build hoặc Deploy để xem CodeBuild logs: Build phải qua cfn-lint và Taskcat; Deploy phải chạy `aws cloudformation deploy` thành công. Kiểm tra stack bằng AWS Console tại **CloudFormation → Stacks → nt548-lab1-cfn-pipeline → Outputs** hoặc từ thư mục gốc repository:

```bash
aws cloudformation describe-stacks --stack-name nt548-lab1-cfn-pipeline \
  --region ap-southeast-1 --query 'Stacks[0].[StackStatus,Outputs]' --output json
STACK_NAME=nt548-lab1-cfn-pipeline AWS_REGION=ap-southeast-1 \
  ./cloudformation/tests/test_infrastructure.sh
```

Stack thành công có trạng thái `CREATE_COMPLETE` hoặc `UPDATE_COMPLETE`; script in các dòng `PASS` và kết thúc bằng `All CloudFormation infrastructure tests passed.`. Mỗi commit mới được push lên `main` của CodeCommit sẽ tự kích hoạt pipeline. Nếu không đổi mã, chọn **Release change** để chạy lại.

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
deployspec.yml
```
