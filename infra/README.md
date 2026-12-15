# EasyPick CD: Terraform + AWS

Jenkins (computer-centre Ubuntu machine) runs:

```
checks -> build -> test -> push :BUILD_NUMBER to Docker Hub
       -> terraform apply  (EC2 server, Elastic IP, security group, SSM role)
       -> deploy over AWS SSM: docker compose pull && up -d on the server
       -> public check of http://<elastic-ip>
```

The server never builds anything; it only pulls images. App URL: `http://<public_ip>`
(printed at the end of the "Deploy to AWS" stage and by `terraform output app_url`).

## One-time setup

1. **IAM user for Jenkins** (AWS console -> IAM -> Users -> Create user, e.g. `aws-terraform`).
   Attach: `AmazonEC2FullAccess`, `AmazonSSMFullAccess`, `IAMFullAccess` (Terraform creates the
   server's role), `AmazonS3FullAccess`. Fine for coursework; narrow these later.
   Then Security credentials -> Create access key -> "Application running outside AWS".

2. **S3 bucket for Terraform state** (region `ap-southeast-2`). Bucket names are global: if
   `easypick-tfstate-risapan07` is taken, pick another and change `TF_STATE_BUCKET` in the Jenkinsfile.
   ```bash
   # keys only for this shell; don't run `aws configure` on a shared machine
   export AWS_ACCESS_KEY_ID=... AWS_SECRET_ACCESS_KEY=... AWS_DEFAULT_REGION=ap-southeast-2
   aws s3api create-bucket --bucket easypick-tfstate-risapan07 \
       --create-bucket-configuration LocationConstraint=ap-southeast-2
   aws s3api put-bucket-versioning --bucket easypick-tfstate-risapan07 \
       --versioning-configuration Status=Enabled
   unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY
   ```

3. **Jenkins credential**: Manage Jenkins -> Plugins -> install **AWS Credentials**.
   Credentials -> Global -> Add -> Kind *AWS Credentials*, ID `aws-terraform`, paste the access key.

4. **Docker Hub**: `risapan07/easypick-frontend` and `risapan07/easypick-backend` must be public
   (the server pulls without logging in).

5. Commit and push. The first AWS deploy takes ~5 minutes (server boot + Docker install).
   After the first `terraform init`, commit `infra/.terraform.lock.hcl`.

## Day-to-day

- **Deploy**: push to GitHub; Jenkins polls every 5 minutes.
- **Shell on the server**: EC2 console -> instance `easypick-app` -> Connect -> Session Manager.
- **Rollback** to an earlier build (e.g. 41), in that shell:
  ```bash
  sudo bash -c 'cd /opt/easypick && set -a && . ./db.env && IMAGE_TAG=41 docker compose up -d'
  ```
- **Delete everything** (also deletes the database):
  ```bash
  terraform -chdir=infra init -backend-config="bucket=easypick-tfstate-risapan07"
  terraform -chdir=infra destroy
  ```

## Notes

- The DB password and JWT secret are generated on the server (`/opt/easypick/db.env`): they are
  never in Git, Jenkins or the Terraform state.
- `lifecycle.ignore_changes = [ami, user_data]` stops Terraform from replacing the server
  (and its database) when Ubuntu releases a new image.
- Only one Jenkins should hold `aws-terraform`. Docker Hub tags are build numbers, so two
  Jenkins servers pushing the same number overwrite each other's images.
- The old hand-built EC2 Jenkins VM is no longer needed for CD; stop it to save cost.
