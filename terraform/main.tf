resource "aws_s3_bucket" "insecure_bucket" {
  bucket = "my-insecure-assignment-bucket"
  acl    = "public-read"
}