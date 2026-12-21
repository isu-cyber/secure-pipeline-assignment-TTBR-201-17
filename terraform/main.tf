data "aws_caller_identity" "current" {}

provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "replica"
  region = "us-west-2"
}

# KMS encryption keys

resource "aws_kms_key" "bucket_key" {
  description             = "KMS key for secure S3 buckets"
  deletion_window_in_days = 10
  enable_key_rotation     = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "EnableAccountAdministration"
      Effect = "Allow"
      Principal = {
        AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
      }
      Action   = "kms:*"
      Resource = "*"
    }]
  })
}

resource "aws_kms_key" "replica_key" {
  provider                = aws.replica
  description             = "KMS key for replica bucket"
  deletion_window_in_days = 10
  enable_key_rotation     = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "EnableAccountAdministration"
      Effect = "Allow"
      Principal = {
        AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
      }
      Action   = "kms:*"
      Resource = "*"
    }]
  })
}

# Main secure bucket

resource "aws_s3_bucket" "secure_bucket" {
  bucket = "my-secure-assignment-bucket"
}

resource "aws_s3_bucket_public_access_block" "secure_bucket" {
  bucket                  = aws_s3_bucket.secure_bucket.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "secure_bucket" {
  bucket = aws_s3_bucket.secure_bucket.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "secure_bucket" {
  bucket = aws_s3_bucket.secure_bucket.id

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = aws_kms_key.bucket_key.arn
      sse_algorithm     = "aws:kms"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "secure_bucket" {
  bucket = aws_s3_bucket.secure_bucket.id

  rule {
    id     = "expire-old-objects"
    status = "Enabled"
    filter {}

    expiration {
      days = 365
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

# Logging bucket

resource "aws_s3_bucket" "logs_bucket" {
  bucket = "my-secure-assignment-logs-bucket"
}

resource "aws_s3_bucket_public_access_block" "logs_bucket" {
  bucket                  = aws_s3_bucket.logs_bucket.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "logs_bucket" {
  bucket = aws_s3_bucket.logs_bucket.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "logs_bucket" {
  bucket = aws_s3_bucket.logs_bucket.id

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = aws_kms_key.bucket_key.arn
      sse_algorithm     = "aws:kms"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "logs_bucket" {
  bucket = aws_s3_bucket.logs_bucket.id

  rule {
    id     = "expire-old-logs"
    status = "Enabled"
    filter {}

    expiration {
      days = 365
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

resource "aws_s3_bucket_logging" "secure_bucket" {
  bucket        = aws_s3_bucket.secure_bucket.id
  target_bucket = aws_s3_bucket.logs_bucket.id
  target_prefix = "access-logs/"
}

# Replica bucket

resource "aws_s3_bucket" "replica_bucket" {
  provider = aws.replica
  bucket   = "my-secure-assignment-replica-bucket"
}

resource "aws_s3_bucket_public_access_block" "replica_bucket" {
  provider                = aws.replica
  bucket                  = aws_s3_bucket.replica_bucket.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "replica_bucket" {
  provider = aws.replica
  bucket   = aws_s3_bucket.replica_bucket.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "replica_bucket" {
  provider = aws.replica
  bucket   = aws_s3_bucket.replica_bucket.id

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = aws_kms_key.replica_key.arn
      sse_algorithm     = "aws:kms"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "replica_bucket" {
  provider = aws.replica
  bucket   = aws_s3_bucket.replica_bucket.id

  rule {
    id     = "expire-replica-objects"
    status = "Enabled"
    filter {}

    expiration {
      days = 365
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

resource "aws_s3_bucket_logging" "replica_bucket" {
  provider      = aws.replica
  bucket        = aws_s3_bucket.replica_bucket.id
  target_bucket = aws_s3_bucket.logs_bucket.id
  target_prefix = "replica-access-logs/"
}

# Event notifications

resource "aws_sns_topic" "bucket_events" {
  name              = "secure-bucket-events"
  kms_master_key_id = "alias/aws/sns"
}

resource "aws_sns_topic_policy" "bucket_events" {
  arn = aws_sns_topic.bucket_events.arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "s3.amazonaws.com"
      }
      Action   = "SNS:Publish"
      Resource = aws_sns_topic.bucket_events.arn
      Condition = {
        ArnLike = {
          "aws:SourceArn" = [
            aws_s3_bucket.secure_bucket.arn,
            aws_s3_bucket.logs_bucket.arn
          ]
        }
      }
    }]
  })
}

resource "aws_s3_bucket_notification" "secure_bucket" {
  bucket = aws_s3_bucket.secure_bucket.id

  topic {
    topic_arn = aws_sns_topic.bucket_events.arn
    events    = ["s3:ObjectCreated:*"]
  }

  depends_on = [aws_sns_topic_policy.bucket_events]
}

resource "aws_s3_bucket_notification" "logs_bucket" {
  bucket = aws_s3_bucket.logs_bucket.id

  topic {
    topic_arn = aws_sns_topic.bucket_events.arn
    events    = ["s3:ObjectCreated:*"]
  }

  depends_on = [aws_sns_topic_policy.bucket_events]
}

resource "aws_sns_topic" "replica_events" {
  provider          = aws.replica
  name              = "replica-bucket-events"
  kms_master_key_id = "alias/aws/sns"
}

resource "aws_sns_topic_policy" "replica_events" {
  provider = aws.replica
  arn      = aws_sns_topic.replica_events.arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "s3.amazonaws.com"
      }
      Action   = "SNS:Publish"
      Resource = aws_sns_topic.replica_events.arn
      Condition = {
        ArnLike = {
          "aws:SourceArn" = aws_s3_bucket.replica_bucket.arn
        }
      }
    }]
  })
}

resource "aws_s3_bucket_notification" "replica_bucket" {
  provider = aws.replica
  bucket   = aws_s3_bucket.replica_bucket.id

  topic {
    topic_arn = aws_sns_topic.replica_events.arn
    events    = ["s3:ObjectCreated:*"]
  }

  depends_on = [aws_sns_topic_policy.replica_events]
}

# Replication permissions

resource "aws_iam_role" "replication" {
  name = "secure-bucket-replication-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "s3.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_policy" "replication" {
  name = "secure-bucket-replication-policy"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetReplicationConfiguration",
          "s3:ListBucket"
        ]
        Resource = [
          aws_s3_bucket.secure_bucket.arn,
          aws_s3_bucket.logs_bucket.arn
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObjectVersionForReplication",
          "s3:GetObjectVersionAcl",
          "s3:GetObjectVersionTagging"
        ]
        Resource = [
          "${aws_s3_bucket.secure_bucket.arn}/*",
          "${aws_s3_bucket.logs_bucket.arn}/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "s3:ReplicateObject",
          "s3:ReplicateDelete",
          "s3:ReplicateTags"
        ]
        Resource = "${aws_s3_bucket.replica_bucket.arn}/*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "replication" {
  role       = aws_iam_role.replication.name
  policy_arn = aws_iam_policy.replication.arn
}

# Replicate the main bucket

resource "aws_s3_bucket_replication_configuration" "secure_bucket" {
  bucket = aws_s3_bucket.secure_bucket.id
  role   = aws_iam_role.replication.arn

  rule {
    id     = "replicate-main-bucket"
    status = "Enabled"
    filter {}

    destination {
      bucket        = aws_s3_bucket.replica_bucket.arn
      storage_class = "STANDARD"

      encryption_configuration {
        replica_kms_key_id = aws_kms_key.replica_key.arn
      }
    }

    source_selection_criteria {
      sse_kms_encrypted_objects {
        status = "Enabled"
      }
    }
  }

  depends_on = [
    aws_s3_bucket_versioning.secure_bucket,
    aws_s3_bucket_versioning.replica_bucket,
    aws_iam_role_policy_attachment.replication
  ]
}

# Replicate the logs bucket

resource "aws_s3_bucket_replication_configuration" "logs_bucket" {
  bucket = aws_s3_bucket.logs_bucket.id
  role   = aws_iam_role.replication.arn

  rule {
    id     = "replicate-logs-bucket"
    status = "Enabled"
    filter {}

    destination {
      bucket        = aws_s3_bucket.replica_bucket.arn
      storage_class = "STANDARD"

      encryption_configuration {
        replica_kms_key_id = aws_kms_key.replica_key.arn
      }
    }

    source_selection_criteria {
      sse_kms_encrypted_objects {
        status = "Enabled"
      }
    }
  }

  depends_on = [
    aws_s3_bucket_versioning.logs_bucket,
    aws_s3_bucket_versioning.replica_bucket,
    aws_iam_role_policy_attachment.replication
  ]
}