##
## Remote state backend.
## Fill in the bucket name output from bootstrap/main.tf.
##

terraform {
  backend "s3" {
    bucket         = "exemplar-terraform-state-<ACCOUNT_ID>"
    key            = "dev/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "exemplar-terraform-locks"
    encrypt        = true
  }
}
