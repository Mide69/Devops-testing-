# DEMO-FLAW #6 (IaC scanning -> checkov/tfsec):
# An S3 bucket with no encryption and no public-access block. checkov flags both.
# This file is NOT applied anywhere — it exists purely so the IaC scanner has
# realistic Terraform to inspect.

resource "aws_s3_bucket" "demo" {
  bucket = "tek-watch-devops-testing-demo"
}

# To clear the findings, add blocks like these:
#
# resource "aws_s3_bucket_server_side_encryption_configuration" "demo" {
#   bucket = aws_s3_bucket.demo.id
#   rule {
#     apply_server_side_encryption_by_default {
#       sse_algorithm = "aws:kms"
#     }
#   }
# }
#
# resource "aws_s3_bucket_public_access_block" "demo" {
#   bucket                  = aws_s3_bucket.demo.id
#   block_public_acls       = true
#   block_public_policy     = true
#   ignore_public_acls      = true
#   restrict_public_buckets = true
# }
