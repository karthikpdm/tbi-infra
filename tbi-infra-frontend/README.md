

# TBI DEMS — Frontend Infrastructure (`tbi-infra-frontend`)

Terraform infrastructure for the **Digital Evidence Management System (DEMS)** frontend stack.
Manages Amplify hosting, Cognito authentication, S3 storage, WAF protection, KMS encryption, and IAM roles.

---

## Table of Contents

- [Architecture Overview](#architecture-overview)
- [Prerequisites](#prerequisites)
- [Repository Structure](#repository-structure)
- [Module Overview](#module-overview)
- [Deployment Order](#deployment-order)
- [How to Deploy](#how-to-deploy)
- [Environment Variables](#environment-variables)
- [Known Patterns and Design Decisions](#known-patterns-and-design-decisions)
- [Switching Between Windows and Linux](#switching-between-windows-and-linux)
- [Adding a Custom Domain](#adding-a-custom-domain)
- [Troubleshooting](#troubleshooting)

---


## Architecture Overview




**SSO Login Flow:**

Browser → Amplify → Cognito Hosted UI → Azure AD → Cognito → PreSignUp Lambda → App


---

## Prerequisites

| Tool | Version | Purpose |
|------|---------|---------|
| Terraform | >= 1.6.0 | Infrastructure provisioning |
| AWS CLI | >= 2.x | CLI commands in provisioners |
| PowerShell | >= 5.1 | Local provisioner scripts (Windows) |
| Python | >= 3.x | Optional — boto3 scripts |

**AWS Secrets Manager — pre-create these secrets before running Terraform:**

| Secret Name | Format | Purpose |
|-------------|--------|---------|
| `amplify_github_token_secret_test` | Plain string | GitHub OAuth token for Amplify repo access |
| `tbi_dems_azure_ad_secret_test` | JSON `{"client_id":"...","client_secret":"...","tenant_id":"..."}` | Azure AD OIDC credentials for Cognito SSO |

**Backend repo (`github-tbi-backend-infra`) must be deployed first:**
- Pre/post signup Lambdas must exist in `us-east-1`
- Lambda triggers are attached to the Cognito User Pool created here

---

## Repository Structure

tbi-infra-frontend/

├── main.tf                    # Root module — all resources and module calls

├── variables.tf               # Root variable declarations

├── outputs.tf                 # Root outputs (Cognito IDs, Amplify URL etc)

├── versions.tf                # Provider configuration

├── buildspec.yml              # Amplify build spec with placeholders

├── env/

│   └── dev/

│       └── dev.tfvars         # Environment-specific variable values

└── modules/

├── kms/                   # KMS key for S3 encryption

│   ├── main.tf

│   ├── outputs.tf

│   └── variables.tf

├── s3/                    # Amplify storage bucket

│   ├── main.tf

│   ├── outputs.tf

│   └── variables.tf

├── cognito/               # User Pool + Azure AD OIDC provider

│   ├── main.tf

│   ├── outputs.tf

│   └── variables.tf

├── iam/                   # Amplify role + Cognito auth/unauth roles

│   ├── main.tf

│   ├── outputs.tf

│   └── variables.tf

├── amplify/               # SSM parameters for Amplify Hosting Secrets

│   ├── main.tf

│   ├── outputs.tf

│   └── variables.tf

└── waf/                   # Cognito WAF (REGIONAL) + Amplify WAF (CLOUDFRONT)

├── main.tf

├── variables.tf

└── versions.tf




---

## Module Overview

### `modules/kms`
Creates a customer-managed KMS key for S3 bucket encryption.
- Key policy scoped to this account only via `kms:CallerAccount`
- Usage restricted to S3 service via `kms:ViaService`
- Auto key rotation enabled
- 30-day deletion window

### `modules/s3`
Creates the Amplify storage S3 bucket.
- KMS encrypted at rest
- HTTPS-only via bucket policy (`aws:SecureTransport`)
- Versioning enabled — protects evidence files
- Lifecycle: objects expire after 365 days, old versions after 30 days
- CORS configured with static origins from tfvars
- Amplify URL added dynamically after deploy via `null_resource.update_s3_cors`

### `modules/cognito`
Creates the Cognito User Pool and Azure AD OIDC identity provider.
- Users log in with email
- Custom attributes: `custom:azure_sub` (links Azure ID), `custom:roles` (user role)
- Azure AD OIDC provider named `PROVIDER-AZUREAD`
- Hosted UI domain for SSO redirects

### `modules/iam`
Creates IAM roles for Amplify and Cognito.
- **Amplify service role** — CloudWatch logging + SSM secrets read + AmplifyBackendDeployFullAccess
- **Cognito auth role** — S3 public/* access for authenticated users
- **Cognito unauth role** — S3 public/* read-only for guest users
- Placeholder identity pool ID used initially to break the IAM → Identity Pool cycle
- Trust policies updated with real pool ID via `terraform_data.update_cognito_trust_policy`

### `modules/amplify`
Manages SSM parameters for Amplify Hosting Secrets.
- Stores `API_CLIENT_ID` and `API_CLIENT_SECRET` under `/amplify/shared/{appId}/`
- Called twice: once with placeholder app ID, once with real app ID after Amplify is created
- `github_token` output passes the GitHub OAuth token to `aws_amplify_app.main`

### `modules/waf`
Creates WAF protection for both Cognito and Amplify.

| | Cognito WAF | Amplify WAF |
|--|-------------|-------------|
| Scope | REGIONAL | CLOUDFRONT |
| Provider | default | aws.WAF (us-east-1) |
| Rate limit | 100 req/5min | 500 req/min |
| Rules | RateLimit, GeoBlock, CommonRules, BadInputs, AnonymousIP, IPReputation, BotControl | Same rules |

---

## Deployment Order

Terraform resolves most dependencies automatically. The key ordering within `main.tf`:



module.kms_key                             → KMS key
module.s3                                  → S3 bucket (uses KMS key)
module.iam                                 → IAM roles (uses S3 bucket ARN)
module.cognito                             → Cognito User Pool + Azure AD OIDC
module.amplify_ssm                         → SSM params (placeholder app ID)
aws_amplify_app.main                       → Amplify app (uses IAM role + GitHub token)
aws_amplify_branch.main                    → Amplify branch
module.amplify_ssm_update                  → SSM params (real app ID)
aws_iam_role_policy                        → SSM read policy for Amplify role
aws_cognito_user_pool_client.app_client    → App client (uses Amplify app ID for callbacks)
aws_cognito_identity_pool.this             → Identity pool (uses app client)
aws_cognito_identity_pool_roles_attachment → Attach auth/unauth roles
module.waf                                 → WAF for Cognito + Amplify
null_resource.update_s3_cors               → Add Amplify URL to S3 CORS
terraform_data.update_buildspec            → Replace placeholders + trigger Amplify build
terraform_data.update_cognito_trust_policy → Update IAM trust with real pool ID



---

## How to Deploy

**1. Clone the repository:**
```powershell
git clone https://github.com/Karthik-TBI/tbi-infra-frontend
cd tbi-infra-frontend
```

**2. Configure AWS credentials:**
```powershell
aws configure
# or
aws sso login --profile your-profile
```

**3. Initialize Terraform:**
```powershell
terraform init
```

**4. Plan:**
```powershell
terraform plan -var-file="env/dev/dev.tfvars"
```

**5. Apply:**
```powershell
terraform apply -var-file="env/dev/dev.tfvars" --auto-approve
```

**6. Verify outputs:**
```powershell
terraform output
```

---

## Environment Variables

All values set in `env/dev/dev.tfvars`:

| Variable | Example | Description |
|----------|---------|-------------|
| `region` | `us-east-1` | AWS deployment region |
| `account_id` | `822426641065` | AWS account ID |
| `company` | `tbi` | Used in resource naming |
| `project` | `dems` | Used in resource naming |
| `environment` | `test` | Environment suffix |
| `env` | `test` | Environment name for Amplify |
| `amplify_app_name` | `tbi_dems_amplify_test` | Amplify app name |
| `repository_url` | `https://github.com/...` | GitHub repo URL |
| `amplify_branch` | `feature/github-actions` | Branch to deploy |
| `amplify_github_token_secret_name` | `amplify_github_token_secret_test` | Secrets Manager secret for GitHub token |
| `azure_ad_secret_name` | `tbi_dems_azure_ad_secret_test` | Secrets Manager secret for Azure AD |
| `cognito_waf_name` | `tbi-dems-cognito-waf-test` | Cognito WAF name |
| `amplify_waf_name` | `tbi-dems-amplify-waf-test` | Amplify WAF name |
| `bucket_name` | `tbi-dems-amplify-storage-test1` | S3 bucket name |
| `cors_custom_domains` | `["https://*.amplifyapp.com", "http://localhost:5173"]` | Static CORS origins |
| `user_pool_name` | `tbi_dems_amplify_userpool_test` | Cognito User Pool name |
| `cognito_domain` | `tbi-dems-auth-domain-test` | Cognito hosted UI domain prefix — must be globally unique |
| `identity_pool_name` | `tbi_dems_amplify_identitypool_test` | Cognito Identity Pool name |
| `cognito_app_client_name` | `tbi_dems_app_client_test` | Cognito app client name |
| `amplify_role_name` | `tbi_dems_amplify_role_test` | Amplify service IAM role name |
| `amplify_policy_name` | `tbi_dems_amplify_role_policy_test` | Amplify IAM policy name |
| `cognito_auth_role_name` | `tbi_dems_cognito_auth_role_test` | Cognito auth IAM role name |

---

## Known Patterns and Design Decisions

### 1. IAM → Identity Pool Cycle Break
**Problem:** IAM role trust policy needs the Identity Pool ID. Identity Pool needs the Cognito App Client. App Client needs the Amplify App ID. Amplify App needs the IAM role ARN — creating a cycle.

**Solution:**
- IAM module uses a placeholder pool ID `us-east-2:00000000-...` in trust policies
- `lifecycle { ignore_changes = [assume_role_policy] }` prevents Terraform from reverting
- After Identity Pool is created, `terraform_data.update_cognito_trust_policy` updates the trust policy via AWS CLI with the real pool ID

### 2. S3 CORS Cycle Break
**Problem:** S3 CORS needs the Amplify URL. Amplify App needs the IAM role. IAM role needs the S3 bucket ARN — cycle.

**Solution:**
- `module.s3` only gets static CORS origins from `cors_custom_domains` in tfvars
- `null_resource.update_s3_cors` runs after both S3 and Amplify are created and adds the real Amplify URL via `aws s3api put-bucket-cors`

### 3. Amplify SSM Two-Phase Pattern
**Problem:** Amplify Hosting Secrets SSM path needs the real Amplify App ID. Amplify App needs the GitHub token from SSM.

**Solution:**
- `module.amplify_ssm` — called first with placeholder app ID, provides GitHub token output
- `aws_amplify_app.main` — created using the GitHub token
- `module.amplify_ssm_update` — called second with real app ID, writes correct SSM paths

### 4. Buildspec Placeholder Replacement
The `buildspec.yml` file contains placeholders for Cognito/S3 values:

| Placeholder | Replaced With |
|-------------|---------------|
| `__USER_POOL_ID__` | `module.cognito.user_pool_id` |
| `__USER_POOL_CLIENT_ID__` | `aws_cognito_user_pool_client.app_client.id` |
| `__IDENTITY_POOL_ID__` | `aws_cognito_identity_pool.this.id` |
| `__COGNITO_DOMAIN__` | `module.cognito.cognito_domain_only` |
| `__BUCKET_NAME__` | `module.s3.bucket_name` |
| `__REGION__` | `var.region` |

`terraform_data.update_buildspec` replaces all placeholders and triggers a new Amplify build automatically on every `terraform apply`.

### 5. WAF Provider Alias
CLOUDFRONT scope WAF must be created in `us-east-1` regardless of deployment region.

```hcl
# versions.tf (root)
provider "aws" {
  alias  = "WAF"
  region = "us-east-1"
}

# WAF module call in main.tf
module "waf" {
  providers = {
    aws     = aws        # default provider (deployment region)
    aws.WAF = aws.WAF    # us-east-1 for Amplify CLOUDFRONT WAF
  }
}
```

---

## Switching Between Windows and Linux

All provisioners have both Windows (PowerShell) and Linux (bash) versions. Only one can be active at a time.

**Resources with dual provisioners:**

| Resource | Location |
|----------|----------|
| `terraform_data.update_buildspec` | `main.tf` |
| `terraform_data.update_cognito_trust_policy` | `main.tf` |
| `null_resource.update_s3_cors` | `main.tf` |

**To switch to Linux (GitHub Actions CI/CD):**
1. Comment out the PowerShell `provisioner "local-exec"` block (marked `# WINDOWS`)
2. Uncomment the bash `provisioner "local-exec"` block (marked `# LINUX`)
3. Repeat for all three resources above

**Current state:** PowerShell active, bash commented — for local Windows development.

---

## Adding a Custom Domain

When a custom domain is confirmed, add it in two places:

**1. `env/dev/dev.tfvars` — add to CORS:**
```hcl
cors_custom_domains = [
  "https://*.amplifyapp.com",
  "http://localhost:5173",
  "https://yourdomain.com"      # add here
]
```

**2. Cognito App Client callback URLs — update `main.tf`:**
```hcl
resource "aws_cognito_user_pool_client" "app_client" {
  callback_urls = [
    "http://localhost:5173/personal",
    "https://${local.amplify_branch_subdomain}.${aws_amplify_app.main.id}.amplifyapp.com/personal",
    "https://yourdomain.com/personal"    # add here
  ]

  logout_urls = [
    "http://localhost:5173/",
    "https://${local.amplify_branch_subdomain}.${aws_amplify_app.main.id}.amplifyapp.com/login",
    "https://yourdomain.com/login"       # add here
  ]
}
```

**3. Run apply:**
```powershell
terraform apply -var-file="env/dev/dev.tfvars" --auto-approve
```

---

## Troubleshooting

### Cognito User Pool not found (Terraform data source error)

data.aws_cognito_user_pools.amplify_user_pool.ids is empty list

**Cause:** The backend repo deploys its own Cognito data source reference. The pool name in `cognito_user_pool_name` in the backend tfvars must match the pool created by this repo.
**Fix:** Ensure `user_pool_name` in this repo's tfvars matches `cognito_user_pool_name` in the backend repo's tfvars.

### Pre-signup Lambda rejects SSO login

Exception: "Please register using email/password before logging in with SSO"

**Cause:** No local Cognito user exists with the same email as the Azure AD user.
**Fix:** Create a local Cognito user manually:
```powershell
aws cognito-idp admin-create-user `
  --user-pool-id <pool-id> `
  --region us-east-1 `
  --username "user@tbidempoc.onmicrosoft.com" `
  --user-attributes Name=email,Value="user@tbidempoc.onmicrosoft.com" Name=email_verified,Value=true `
  --message-action SUPPRESS

aws cognito-idp admin-set-user-password `
  --user-pool-id <pool-id> `
  --region us-east-1 `
  --username "user@tbidempoc.onmicrosoft.com" `
  --password "TempPass@123!" `
  --permanent
```

### KMS AccessDenied on S3 upload
