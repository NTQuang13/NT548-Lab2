# NT548 – Bài thực hành 02

Quản lý và triển khai hạ tầng AWS và ứng dụng microservices bằng Terraform, CloudFormation, GitHub Actions, AWS CodeBuild/CodePipeline và Jenkins. README này hướng dẫn cài môi trường, chạy mã nguồn và kiểm tra kết quả cho cả ba phần của đề bài.

| Phần thực hành | Mã nguồn và công cụ | Hướng dẫn |
| --- | --- | --- |
| 1. Terraform, GitHub Actions, Checkov | [`terraform/`](terraform/), [workflow](.github/workflows/terraform.yml) | [Mục 1–8](#1-cài-đặt-môi-trường) |
| 2. CloudFormation, CodeBuild, CodePipeline | [`cloudformation/`](cloudformation/), [`buildspec.yml`](buildspec.yml), [`deployspec.yml`](deployspec.yml) | [Mục 9](#9-cloudformation-codebuild-và-codepipeline) |
| 3. Jenkins, Docker, Kubernetes, SonarQube | [`microservices/`](microservices/), [`Jenkinsfile`](Jenkinsfile), [`k8s/`](k8s/) | [Mục 10](#10-jenkins-build-test-và-deploy-microservices) |

Hạ tầng AWS ở phần 1 và 2 tạo cùng kiểu tài nguyên:

- VPC `10.0.0.0/16`.
- Một public subnet và một private subnet tại `ap-southeast-1a`.
- Internet Gateway, NAT Gateway, Elastic IP và route tables.
- Security groups cho public/private EC2.
- Một public EC2 và một private EC2 chạy Ubuntu Server 24.04 LTS.

Tên tài nguyên và S3 state key trong mã nguồn vẫn dùng tiền tố `nt548-lab1` vì tái sử dụng hạ tầng của Bài thực hành 01 theo yêu cầu đề bài. Giữ nguyên các tên này khi chạy lệnh trong README để khớp cấu hình hiện có. Terraform và CloudFormation tạo **hai bộ tài nguyên riêng** nếu chạy cả hai; NAT Gateway, EC2 và các tài nguyên AWS liên quan có thể phát sinh chi phí. Xóa tài nguyên sau khi kiểm tra theo mục 8 và mục 9.

## 1. Cài đặt môi trường

Cần chuẩn bị:

- Tài khoản AWS và quyền tạo/xóa VPC, EC2, NAT Gateway, Elastic IP, security group, S3, CloudFormation, CodeBuild, CodePipeline, CodeCommit và các IAM role liên quan. Chỉ cần quyền tương ứng với phần bạn thực hiện.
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

- Tạo hoặc cập nhật Pull Request có thay đổi trong `terraform/` hoặc `.github/workflows/terraform.yml`.
- Push vào nhánh `main` có thay đổi trong `terraform/` hoặc `.github/workflows/terraform.yml`.
- Chọn **Run workflow** trong tab **Actions**.

Với Pull Request, workflow chỉ chạy đến `terraform plan`; `terraform apply` chạy khi push đủ điều kiện lên `main` hoặc khi chạy thủ công. Checkov hiện có `soft_fail: true`, vì vậy cần đọc kết quả scan trong log ngay cả khi job hiển thị thành công.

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

## 9. CloudFormation, CodeBuild và CodePipeline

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

### Xóa tài nguyên CloudFormation sau khi kiểm tra

Từ thư mục gốc repository, xóa các stack đã triển khai (chỉ chạy lệnh tương ứng với stack bạn đã tạo):

```bash
aws cloudformation delete-stack --stack-name nt548-lab1-cfn-single --region ap-southeast-1
aws cloudformation wait stack-delete-complete --stack-name nt548-lab1-cfn-single --region ap-southeast-1

aws cloudformation delete-stack --stack-name nt548-lab1-cfn-pipeline --region ap-southeast-1
aws cloudformation wait stack-delete-complete --stack-name nt548-lab1-cfn-pipeline --region ap-southeast-1
```

Kiểm tra tại **CloudFormation → Stacks**: hai stack không còn trong danh sách stack đang hoạt động; có thể chọn bộ lọc **Deleted** để thấy trạng thái `DELETE_COMPLETE`. Taskcat thường tự xóa stack kiểm thử. Nếu còn stack tên bắt đầu bằng `tCaT-` ở trạng thái `DELETE_FAILED`, mở **Events** để xem tài nguyên gây lỗi, xử lý nguyên nhân rồi xóa lại stack đó. CodePipeline và CodeBuild vẫn tồn tại để chạy lại; lần chạy Deploy tiếp theo sẽ tạo lại stack pipeline.

## 10. Jenkins: build, test và deploy microservices

Ví dụ có hai service HTTP độc lập: `catalog` trả về `/items`, `orders` trả về `/orders`; cả hai có `/health`. [Jenkinsfile](Jenkinsfile) chạy theo thứ tự **Test → SonarQube → Build → Push → Deploy**. Mỗi Dockerfile chạy unit test trong stage `test`; SonarQube kiểm tra mã Python trước khi push image; image dùng trên Kubernetes được tạo từ stage `runtime`.

### Bước 1. Cài môi trường trên Ubuntu

Ví dụ sau dùng **Jenkins và Minikube trên cùng một máy Ubuntu x86-64**. Nếu đã có Kubernetes cluster, dùng cluster đó và bỏ qua phần cài Minikube. Trên máy chạy Jenkins cần Git, Docker Engine và `kubectl`.

Cài Docker Engine từ [kho gói chính thức cho Ubuntu](https://docs.docker.com/engine/install/ubuntu/):

```bash
sudo apt update
sudo apt install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
sudo tee /etc/apt/sources.list.d/docker.sources > /dev/null <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF
sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
```

Khởi động Docker và cho tài khoản hiện tại dùng Docker để chạy Minikube:

```bash
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"
```

Đăng xuất rồi đăng nhập lại, sau đó chạy `docker info`. Nếu Docker báo không kết nối được daemon, kiểm tra `sudo systemctl status docker`. Nếu trước đó dùng Docker Desktop và CLI vẫn trỏ tới socket Desktop, chạy `docker context use default` để dùng Docker Engine vừa cài. Jenkins sẽ chạy bằng tài khoản `jenkins`; sau khi cài Jenkins ở dưới, tài khoản này cũng cần quyền dùng Docker.

Cài `kubectl` cho Linux x86-64 theo [hướng dẫn Kubernetes](https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/):

```bash
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
kubectl version --client
```

Cài [Minikube](https://minikube.sigs.k8s.io/docs/start/) và tạo cluster local:

```bash
curl -LO https://storage.googleapis.com/minikube/releases/latest/minikube_latest_amd64.deb
sudo dpkg -i minikube_latest_amd64.deb
minikube start --driver=docker
kubectl get nodes
```

Node phải ở trạng thái `Ready`. Trường hợp dùng cluster khác, kiểm tra `kubectl config current-context` và `kubectl get nodes` trước khi triển khai.

Cài [Jenkins LTS trên Ubuntu](https://www.jenkins.io/doc/book/installing/linux/) với Java 21:

```bash
sudo apt update
sudo apt install -y fontconfig openjdk-21-jre wget git
sudo mkdir -p /etc/apt/keyrings
sudo wget -O /etc/apt/keyrings/jenkins-keyring.asc https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key
echo 'deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/' | sudo tee /etc/apt/sources.list.d/jenkins.list
sudo apt update
sudo apt install -y jenkins
sudo usermod -aG docker jenkins
sudo systemctl enable --now jenkins
sudo systemctl restart jenkins
```

Mở `http://localhost:8080`, lấy mật khẩu mở khóa bằng `sudo cat /var/lib/jenkins/secrets/initialAdminPassword`, chọn **Install suggested plugins** và tạo tài khoản quản trị. Kiểm tra trong **Manage Jenkins → Plugins** có **Pipeline**, **Git** và **Credentials Binding**. Máy khác truy cập Jenkins qua địa chỉ IP của máy cài Jenkins; máy này phải cho phép kết nối tới cổng 8080.

### Bước 2. Chạy mã nguồn trên máy local

Từ thư mục gốc repository, build stage `test` để chạy unit test bên trong Docker, sau đó build và chạy hai service:

```bash
docker build --target test -t nt548-catalog-test microservices/catalog
docker build --target test -t nt548-orders-test microservices/orders
docker build --target runtime -t nt548-catalog:local microservices/catalog
docker build --target runtime -t nt548-orders:local microservices/orders
docker run --rm -d --name nt548-catalog -p 8081:8080 nt548-catalog:local
docker run --rm -d --name nt548-orders -p 8082:8080 nt548-orders:local
curl http://localhost:8081/items
curl http://localhost:8082/orders
docker stop nt548-catalog nt548-orders
```

Hai lệnh `docker build --target test` phải kết thúc thành công. `curl` lần lượt trả về JSON chứa `"items":["book","pen"]` và `"orders":[{"id":1,"item":"book"}]`.

### Bước 3. Chuẩn bị SonarQube

Trên cùng máy Ubuntu chạy Jenkins, khởi động SonarQube Community Build để kiểm tra mã nguồn. SonarQube dùng cổng `9000`; nếu container không khởi động do cấu hình hệ thống, xem `docker logs nt548-sonarqube` và [yêu cầu Docker host của SonarQube](https://hub.docker.com/_/sonarqube).

```bash
sudo sysctl -w vm.max_map_count=524288
docker run -d --name nt548-sonarqube -p 127.0.0.1:9000:9000 sonarqube:community
```

Chờ trang `http://localhost:9000` mở được, đăng nhập lần đầu bằng `admin` / `admin` và đổi mật khẩu. Tại **Projects → Create Project → Local Project**, tạo project với key `nt548-microservices` (khớp [sonar-project.properties](sonar-project.properties)). Vào **My Account → Security**, tạo **Project Analysis Token** cho project này và sao chép token. SonarScanner chạy bằng Docker trên cùng host nên tự kết nối tới `http://127.0.0.1:9000`; không cần cài SonarScanner hay plugin SonarQube trong Jenkins.

### Bước 4. Cấu hình Jenkins và chạy pipeline

1. Trên Docker Hub, tạo hai repository **public** `nt548-catalog` và `nt548-orders`. Vào **Docker Home → ảnh đại diện → Account settings → Personal access tokens → Generate new token**, tạo token với quyền **Repo Read & Write** và sao chép giá trị token lúc tạo. Trong [Jenkinsfile](Jenkinsfile), kiểm tra `DOCKER_NAMESPACE = 'ntquang13'` có đúng là **Docker ID** sở hữu hai repository này; nếu Docker ID khác, sửa giá trị đó và push Jenkinsfile mới. Docker ID có thể khác tên tài khoản GitHub.
2. Tạo file kubeconfig cho đúng cluster đang được `kubectl` chọn. Lệnh `--flatten` đưa chứng chỉ vào cùng một file để Jenkins đọc được:

   ```bash
   umask 077
   kubectl config view --raw --flatten --minify > /tmp/nt548-jenkins-kubeconfig
   kubectl --kubeconfig=/tmp/nt548-jenkins-kubeconfig get nodes
   ```

   Trong **Jenkins → Manage Jenkins → Credentials → System → Global credentials → Add Credentials**, tạo ba credentials:

   - **Username with password**, ID `dockerhub`: username Docker Hub và access token ở ô password.
   - **Secret file**, ID `kubeconfig`: tải file `/tmp/nt548-jenkins-kubeconfig` vừa tạo. Giữ file này ngoài repository vì nó chứa quyền truy cập cluster; sau khi tải lên Jenkins, xóa file tạm bằng `rm /tmp/nt548-jenkins-kubeconfig`.
   - **Secret text**, ID `sonarqube-token`: token SonarQube vừa tạo ở bước 3.

3. Đưa `Jenkinsfile`, `sonar-project.properties`, `microservices/`, `k8s/`, `.gitignore` và `README.md` lên Git repository mà Jenkins sẽ đọc. Nếu đã có đúng các file trên branch `main` thì bỏ qua bước push:

   ```bash
   git add Jenkinsfile sonar-project.properties microservices/ k8s/ .gitignore README.md
   git commit -m "Add SonarQube quality check"
   git push origin main
   ```

4. Trong Jenkins, chọn **New Item → Pipeline**. Ở mục **Pipeline**, chọn **Definition: Pipeline script from SCM**, **SCM: Git**, **Repository URL** là URL repository đã push ở bước 3, **Branch Specifier** là `*/main`, **Script Path** là `Jenkinsfile`. Nếu repository private, thêm Git credential để Jenkins đọc mã nguồn. Chọn **Save → Build Now**.
5. Để tự chạy khi có commit mới, vào **Configure → Build Triggers → Poll SCM**, nhập `H/5 * * * *` rồi **Save**. Jenkins sẽ kiểm tra thay đổi khoảng mỗi 5 phút và chỉ chạy build khi có commit mới. Không có thay đổi mã thì dùng **Build Now** để chạy lại.

Stage **Test** chạy unit test trong Docker; **SonarQube** phân tích mã nguồn và chờ Quality Gate; **Build** tạo hai image với tag là số build Jenkins; **Push** đẩy image lên Docker Hub; **Deploy** áp dụng [k8s/microservices.yaml](k8s/microservices.yaml) và chờ hai Deployment sẵn sàng trong namespace `default`. Nếu Quality Gate thất bại, pipeline dừng trước Build/Push/Deploy.

Nếu SonarQube báo `AccessDeniedException: /tmp/.scannerwork/.sonartmp`, cập nhật `Jenkinsfile` trên Git repository rồi chạy lại **Build Now**. Stage SonarQube dùng `/tmp` riêng cho mỗi container để scanner có quyền tạo và xóa file tạm; không cần đổi quyền thư mục `/tmp` của máy Jenkins.

Nếu stage **Push** báo `unauthorized: incorrect username or password` ngay tại `docker login`, mở credential ID `dockerhub` trong Jenkins và kiểm tra **Username là Docker ID**, **Password là giá trị access token** vừa tạo, không phải tên GitHub, email hoặc tên token. Token có thể đã hết hạn hoặc bị thu hồi; khi đó tạo token mới và cập nhật credential này. Có thể thử trên máy local bằng `docker login -u TEN_DOCKER_ID` rồi nhập token khi Docker hỏi Password; không ghi token vào lệnh hoặc repository. Nếu đăng nhập thành công ở local nhưng Jenkins vẫn lỗi, cập nhật lại credential `dockerhub` mà job đang dùng rồi chọn **Build Now**. Nếu đăng nhập thành công nhưng `docker push` bị từ chối, kiểm tra quyền **Repo Read & Write** và namespace của hai image.

Nếu stage **Deploy** báo `127.0.0.1:<port>: connect: connection refused`, kiểm tra Minikube trên **cùng máy chạy Jenkins** rồi tạo lại kubeconfig vì cổng API có thể đã đổi sau khi khởi động lại cluster:

```bash
minikube status
minikube start --driver=docker  # chỉ chạy nếu cluster đang dừng
minikube update-context
kubectl get nodes
umask 077
kubectl config view --raw --flatten --minify > /tmp/nt548-jenkins-kubeconfig
kubectl --kubeconfig=/tmp/nt548-jenkins-kubeconfig get nodes
```

Trong **Jenkins → Manage Jenkins → Credentials → System → Global credentials**, cập nhật **Secret file** ID `kubeconfig` bằng file mới `/tmp/nt548-jenkins-kubeconfig`, rồi chọn **Build Now**. Nếu chỉ thay credential thì không cần push mã nguồn. Không dùng `kubectl apply --validate=false`: tùy chọn đó chỉ bỏ kiểm tra dữ liệu, không khôi phục kết nối tới cluster. Nếu Jenkins chạy trên máy khác, địa chỉ `127.0.0.1` trong kubeconfig sẽ trỏ sai máy; cần dùng API server có thể truy cập từ máy Jenkins.

### Bước 5. Kiểm tra kết quả triển khai

Trong **Jenkins → job → Build History → chọn build → Console Output**, cả năm stage phải thành công. Stage **Test** in `OK` cho unit test; **SonarQube** in kết quả phân tích và Quality Gate; **Push** in tên và tag của hai image; **Deploy** in `successfully rolled out` cho cả hai Deployment. Mở **SonarQube → Projects → NT548 Microservices** để xem Quality Gate và các vấn đề chất lượng trong `app.py` của hai service. Trên máy có `kubectl` kết nối cùng cluster, chạy:

```bash
kubectl config current-context
kubectl get deployments,services -l app=nt548-catalog
kubectl get deployments,services -l app=nt548-orders
kubectl get pods -l app=nt548-catalog
kubectl get pods -l app=nt548-orders
```

Hai Deployment phải có `READY` là `1/1`, hai Pod là `Running`. Kiểm tra HTTP của từng service bằng cách chạy `port-forward` trong một terminal:

```bash
kubectl port-forward service/nt548-catalog 8081:80
```

Mở terminal khác và chạy `curl http://localhost:8081/items`. Dừng `port-forward` bằng `Ctrl+C`, rồi lặp lại cho `orders`:

```bash
kubectl port-forward service/nt548-orders 8082:80
```

Ở terminal khác chạy `curl http://localhost:8082/orders`. Kết quả JSON phải giống phần chạy local. Có thể xem tag image đã triển khai bằng `kubectl get deployments -o wide`.

Sau khi kiểm tra, xóa hai service và deployment do ví dụ tạo:

```bash
kubectl delete deployment nt548-catalog nt548-orders
kubectl delete service nt548-catalog nt548-orders
```

Nếu kết thúc bài lab và không cần xem kết quả SonarQube nữa, chạy `docker stop nt548-sonarqube` để dừng server.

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

microservices/
├── catalog/ (app.py, test_app.py, Dockerfile)
└── orders/ (app.py, test_app.py, Dockerfile)
k8s/microservices.yaml
Jenkinsfile
sonar-project.properties
buildspec.yml
deployspec.yml
```
