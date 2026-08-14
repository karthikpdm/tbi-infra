terraform {
  backend "s3" {
    bucket         = "tbi-prod-s3-terraform-file"
    key            = "project_tbi/prod/terraform.tfstate"
    region         = "us-west-2"
    dynamodb_table = "tbi_prod_lock"
    # use_lockfile   = true 
    encrypt = true
  }
}
