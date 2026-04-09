terraform {
  backend "s3" {
    bucket         = "exemplar-terraform-state-<ACCOUNT_ID>"
    key            = "prod/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "exemplar-terraform-locks"
    encrypt        = true
  }
}
