terraform {
  backend "s3" {
    bucket       = "my-tf-state-file-vaibhav-bucket" # This bucket must be already exist in your aws account
    key          = "day22/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}