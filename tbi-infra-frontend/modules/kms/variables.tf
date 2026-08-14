
variable "company" {
  description = "Company name — used in KMS alias naming convention {company}-{project}-amplify-s3-kmskey-{env}"
  type        = string
}

variable "project" {
  description = "Project name — used in KMS alias naming convention"
  type        = string
}

variable "environment" {
  description = "Environment name e.g. test, dev — used in KMS alias naming convention"
  type        = string
}

variable "account_id" {
  description = "AWS account ID — used in KMS key policy to scope KeyAdministration and AllowS3Usage to this account only"
  type        = string
}

variable "region" {
  description = "AWS region — used in kms:ViaService condition to restrict key usage to S3 in this specific region"
  type        = string
}

variable "tags" {
  description = "Resource tags applied to KMS key"
  type        = map(string)
}