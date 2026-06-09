terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "us-east-1" # Changes this if you use a different region
}

# 1. S3 Bucket
resource "aws_s3_bucket" "image_bucket" {
  bucket        = "image-pipeline-bucket-ts-2026" 
  force_destroy = true # Allows terraform to easily delete it later
}

# 2. DynamoDB Table
resource "aws_dynamodb_table" "image_table" {
  name         = "TerraformImageLabelsTable"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "ImageName"

  attribute {
    name = "ImageName"
    type = "S"
  }
}

# 3. SNS Topic & Email Subscription
resource "aws_sns_topic" "pipeline_alerts" {
  name = "TerraformImagePipelineAlerts"
}

resource "aws_sns_topic_subscription" "email_sub" {
  topic_arn = aws_sns_topic.pipeline_alerts.arn
  protocol  = "email"
  endpoint  = "tyrel4512@gmail.com"
}

# 4. SSM Parameter Store (Decoupled Configuration)
resource "aws_ssm_parameter" "db_table_param" {
  name      = "/image_pipeline/dynamodb_table"
  type      = "String"
  value     = aws_dynamodb_table.image_table.name
  overwrite = true
}

resource "aws_ssm_parameter" "sns_arn_param" {
  name      = "/image_pipeline/sns_arn"
  type      = "String"
  value     = aws_sns_topic.pipeline_alerts.arn
  overwrite = true 

}

# 5. SQS Queue
resource "aws_sqs_queue" "pipeline_queue" {
  name = "terraform-image-processing-queue"
}

# SQS Policy allowing S3 to send messages to it
resource "aws_sqs_queue_policy" "queue_policy" {
  queue_url = aws_sqs_queue.pipeline_queue.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Service = "s3.amazonaws.com" }
        Action    = "SQS:SendMessage"
        Resource  = aws_sqs_queue.pipeline_queue.arn
        Condition = {
          ArnLike = { "aws:SourceArn" = aws_s3_bucket.image_bucket.arn }
        }
      }
    ]
  })
}

# 6. S3 Event Notification triggering SQS
resource "aws_s3_bucket_notification" "bucket_notification" {
  bucket = aws_s3_bucket.image_bucket.id

  queue {
    queue_arn = aws_sqs_queue.pipeline_queue.arn
    events    = ["s3:ObjectCreated:*"]
  } # ⬅️ Closes the queue section

  # 🔄 This forces the SQS queue's security policy to deploy FIRST!
  depends_on = [aws_sqs_queue_policy.queue_policy] 
} # ⬅️ Closes the resource block}

# 7. IAM Execution Role for Lambda
resource "aws_iam_role" "lambda_role" {
  name = "terraform_lambda_execution_role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

# Attach Least Privilege policies to the IAM Role
resource "aws_iam_role_policy_attachment" "s3_read" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"
}

resource "aws_iam_role_policy_attachment" "ssm_read" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMReadOnlyAccess"
}

resource "aws_iam_role_policy_attachment" "rekognition" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonRekognitionFullAccess"
}

resource "aws_iam_role_policy_attachment" "dynamodb" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonDynamoDBFullAccess"
}

resource "aws_iam_role_policy_attachment" "sns" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSNSFullAccess"
}

resource "aws_iam_role_policy_attachment" "sqs" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaSQSQueueExecutionRole"
}

# 8. AWS Lambda Function
resource "aws_lambda_function" "image_lambda" {
  filename         = data.archive_file.lambda_zip.output_path
  function_name    = "TerraformImageAnalysisFunction"
  role             = aws_iam_role.lambda_role.arn
  handler          = "lambda_function.lambda_handler"
  runtime          = "python3.12"
  timeout          = 15
  
  # ✅ Keep this line HERE inside the Lambda Function block!
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256

  depends_on = [data.archive_file.lambda_zip]
} # ⬅️ This closes the Lambda function completely.

# 9. SQS Event Source Mapping (Telling Lambda to poll SQS)
resource "aws_lambda_event_source_mapping" "sqs_trigger" {
  event_source_arn = aws_sqs_queue.pipeline_queue.arn
  function_name    = aws_lambda_function.image_lambda.arn
  batch_size       = 1
}

# This block tells Terraform to automatically zip your Python script
data "archive_file" "lambda_zip" {
  type        = "zip"
  source_file = "lambda_function.py"
  output_path = "lambda_function.zip"
}