#!/bin/bash
# ============================================================================
# Deploy: Portfolio site (S3 + CloudFront) + AI assistant (Lambda + Bedrock KB)
# ============================================================================
#
# PREREQUISITES (do these once, manually, before running this script):
#   1. AWS CLI v2 installed and configured (`aws configure`)
#   2. `jq` installed (used to parse CLI JSON output)
#   3. In the Bedrock console, go to Model access > Manage model access, and
#      enable: "Titan Text Embeddings V2" and "Claude 3.5 Haiku"
#      (This is a one-time manual step -- Bedrock doesn't expose a clean CLI
#      call for granting model access.)
#   4. Run this from the same directory as: index.html, about.md, resume.md,
#      projects.md, and the portfolio-backend/ folder (lambda_function.py)
#
# COST NOTE: This deliberately uses Amazon S3 Vectors instead of OpenSearch
# Serverless for the Knowledge Base vector store. OpenSearch Serverless has a
# background compute floor (~$345/month even with zero traffic) that would
# wipe out a $140 credit balance in under two weeks. S3 Vectors has no
# standing compute cost -- you pay only for what you store and query.
#
# Run this script section by section (copy/paste), not all at once --
# some steps take a few seconds to propagate (IAM roles, ingestion jobs)
# and it's easier to confirm each stage worked before moving to the next.
# ============================================================================

set -e  # stop on first error

# ---------------------------------------------------------------------------
# 0. CONFIG -- edit these if you want different names, then export them
# ---------------------------------------------------------------------------
export AWS_REGION="us-east-1"
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

export SITE_BUCKET="sreenivas-portfolio-${ACCOUNT_ID}"
export DOCS_BUCKET="sreenivas-kb-docs-${ACCOUNT_ID}"
export VECTOR_BUCKET="sreenivas-kb-vectors-${ACCOUNT_ID}"
export VECTOR_INDEX="sreenivas-kb-index"
export KB_NAME="sreenivas-portfolio-kb"
export LAMBDA_FUNCTION_NAME="portfolio-assistant"

export EMBEDDING_MODEL_ARN="arn:aws:bedrock:${AWS_REGION}::foundation-model/amazon.titan-embed-text-v2:0"
export GEN_MODEL_ARN="arn:aws:bedrock:${AWS_REGION}::foundation-model/anthropic.claude-3-5-haiku-20241022-v1:0"

echo "Account: $ACCOUNT_ID | Region: $AWS_REGION"

# ---------------------------------------------------------------------------
# 1. S3 bucket for the static site (private -- CloudFront reads it via OAC)
# ---------------------------------------------------------------------------
aws s3api create-bucket --bucket "$SITE_BUCKET" --region "$AWS_REGION"

aws s3api put-public-access-block --bucket "$SITE_BUCKET" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

aws s3 cp index.html "s3://${SITE_BUCKET}/index.html" --content-type "text/html"

# ---------------------------------------------------------------------------
# 2. CloudFront distribution with Origin Access Control (OAC)
# ---------------------------------------------------------------------------
OAC_ID=$(aws cloudfront create-origin-access-control --origin-access-control-config \
  Name="portfolio-oac",Description="OAC for portfolio site",SigningProtocol=sigv4,SigningBehavior=always,OriginAccessControlOriginType=s3 \
  --query 'OriginAccessControl.Id' --output text)

cat > /tmp/cf-config.json <<EOF
{
  "CallerReference": "portfolio-$(date +%s)",
  "Comment": "Sreenivas portfolio site",
  "Enabled": true,
  "DefaultRootObject": "index.html",
  "Origins": {
    "Quantity": 1,
    "Items": [{
      "Id": "S3Origin",
      "DomainName": "${SITE_BUCKET}.s3.${AWS_REGION}.amazonaws.com",
      "OriginAccessControlId": "${OAC_ID}",
      "S3OriginConfig": { "OriginAccessIdentity": "" }
    }]
  },
  "DefaultCacheBehavior": {
    "TargetOriginId": "S3Origin",
    "ViewerProtocolPolicy": "redirect-to-https",
    "AllowedMethods": { "Quantity": 2, "Items": ["GET", "HEAD"] },
    "CachePolicyId": "658327ea-f89d-4fab-a63d-7e88639e58f6"
  }
}
EOF
# Note: CachePolicyId above is AWS's managed "CachingOptimized" policy -- a
# fixed, well-known ID, not something you need to create yourself.

DIST_OUTPUT=$(aws cloudfront create-distribution --distribution-config file:///tmp/cf-config.json)
export DIST_ID=$(echo "$DIST_OUTPUT" | jq -r '.Distribution.Id')
export DIST_ARN=$(echo "$DIST_OUTPUT" | jq -r '.Distribution.ARN')
export DIST_DOMAIN=$(echo "$DIST_OUTPUT" | jq -r '.Distribution.DomainName')

echo "CloudFront distribution created: https://${DIST_DOMAIN}"
echo "(It takes 5-15 minutes to fully deploy globally -- that's normal.)"

# Bucket policy: only this specific CloudFront distribution can read the bucket
cat > /tmp/bucket-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "AllowCloudFrontServicePrincipal",
    "Effect": "Allow",
    "Principal": { "Service": "cloudfront.amazonaws.com" },
    "Action": "s3:GetObject",
    "Resource": "arn:aws:s3:::${SITE_BUCKET}/*",
    "Condition": { "StringEquals": { "AWS:SourceArn": "${DIST_ARN}" } }
  }]
}
EOF
aws s3api put-bucket-policy --bucket "$SITE_BUCKET" --policy file:///tmp/bucket-policy.json

# ---------------------------------------------------------------------------
# 3. S3 bucket for Knowledge Base source documents (private, Bedrock-only read)
# ---------------------------------------------------------------------------
aws s3api create-bucket --bucket "$DOCS_BUCKET" --region "$AWS_REGION"

aws s3api put-public-access-block --bucket "$DOCS_BUCKET" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

aws s3 cp about.md "s3://${DOCS_BUCKET}/about.md"
aws s3 cp resume.md "s3://${DOCS_BUCKET}/resume.md"
aws s3 cp projects.md "s3://${DOCS_BUCKET}/projects.md"

# ---------------------------------------------------------------------------
# 4. S3 Vectors bucket + index (the cheap vector store for the Knowledge Base)
# ---------------------------------------------------------------------------
aws s3vectors create-vector-bucket --vector-bucket-name "$VECTOR_BUCKET" --region "$AWS_REGION"

aws s3vectors create-index \
  --vector-bucket-name "$VECTOR_BUCKET" \
  --index-name "$VECTOR_INDEX" \
  --dimension 1024 \
  --distance-metric cosine \
  --data-type float32 \
  --region "$AWS_REGION"

export VECTOR_BUCKET_ARN="arn:aws:s3vectors:${AWS_REGION}:${ACCOUNT_ID}:bucket/${VECTOR_BUCKET}"
export VECTOR_INDEX_ARN="${VECTOR_BUCKET_ARN}/index/${VECTOR_INDEX}"

# ---------------------------------------------------------------------------
# 5. IAM role Bedrock will assume to build/query the Knowledge Base
# ---------------------------------------------------------------------------
cat > /tmp/kb-trust-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "Service": "bedrock.amazonaws.com" },
    "Action": "sts:AssumeRole",
    "Condition": {
      "StringEquals": { "aws:SourceAccount": "${ACCOUNT_ID}" },
      "ArnLike": { "aws:SourceArn": "arn:aws:bedrock:${AWS_REGION}:${ACCOUNT_ID}:knowledge-base/*" }
    }
  }]
}
EOF

aws iam create-role --role-name PortfolioKBRole --assume-role-policy-document file:///tmp/kb-trust-policy.json

cat > /tmp/kb-permissions-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:ListBucket"],
      "Resource": ["arn:aws:s3:::${DOCS_BUCKET}", "arn:aws:s3:::${DOCS_BUCKET}/*"]
    },
    {
      "Effect": "Allow",
      "Action": ["s3vectors:*"],
      "Resource": [
        "${VECTOR_BUCKET_ARN}",
        "${VECTOR_BUCKET_ARN}/*"
      ]
    },
    {
      "Effect": "Allow",
      "Action": "bedrock:InvokeModel",
      "Resource": "${EMBEDDING_MODEL_ARN}"
    }
  ]
}
EOF

aws iam put-role-policy --role-name PortfolioKBRole \
  --policy-name PortfolioKBPolicy \
  --policy-document file:///tmp/kb-permissions-policy.json

export KB_ROLE_ARN=$(aws iam get-role --role-name PortfolioKBRole --query 'Role.Arn' --output text)

echo "Waiting 15s for IAM role to propagate..."
sleep 15

# ---------------------------------------------------------------------------
# 6. Create the Knowledge Base (S3 Vectors as the storage backend)
# ---------------------------------------------------------------------------
KB_OUTPUT=$(aws bedrock-agent create-knowledge-base \
  --name "$KB_NAME" \
  --description "Knowledge base for Sreenivas portfolio AI assistant" \
  --role-arn "$KB_ROLE_ARN" \
  --knowledge-base-configuration "{
    \"type\": \"VECTOR\",
    \"vectorKnowledgeBaseConfiguration\": {
      \"embeddingModelArn\": \"${EMBEDDING_MODEL_ARN}\"
    }
  }" \
  --storage-configuration "{
    \"type\": \"S3_VECTORS\",
    \"s3VectorsConfiguration\": {
      \"vectorBucketArn\": \"${VECTOR_BUCKET_ARN}\",
      \"indexArn\": \"${VECTOR_INDEX_ARN}\"
    }
  }" \
  --region "$AWS_REGION")

export KB_ID=$(echo "$KB_OUTPUT" | jq -r '.knowledgeBase.knowledgeBaseId')
echo "Knowledge Base ID: $KB_ID"

# ---------------------------------------------------------------------------
# 7. Connect the docs bucket as a data source, then ingest (embed + index)
# ---------------------------------------------------------------------------
DS_OUTPUT=$(aws bedrock-agent create-data-source \
  --knowledge-base-id "$KB_ID" \
  --name "portfolio-docs" \
  --data-source-configuration "{
    \"type\": \"S3\",
    \"s3Configuration\": {
      \"bucketArn\": \"arn:aws:s3:::${DOCS_BUCKET}\"
    }
  }" \
  --region "$AWS_REGION")

export DATA_SOURCE_ID=$(echo "$DS_OUTPUT" | jq -r '.dataSource.dataSourceId')

INGEST_OUTPUT=$(aws bedrock-agent start-ingestion-job \
  --knowledge-base-id "$KB_ID" \
  --data-source-id "$DATA_SOURCE_ID" \
  --region "$AWS_REGION")

export INGESTION_JOB_ID=$(echo "$INGEST_OUTPUT" | jq -r '.ingestionJob.ingestionJobId')

echo "Ingestion started. Checking status (should say COMPLETE within ~1-2 min for 3 small files)..."
sleep 20
aws bedrock-agent get-ingestion-job \
  --knowledge-base-id "$KB_ID" \
  --data-source-id "$DATA_SOURCE_ID" \
  --ingestion-job-id "$INGESTION_JOB_ID" \
  --region "$AWS_REGION" \
  --query 'ingestionJob.status' --output text

# If it doesn't say COMPLETE yet, re-run the command above after a minute.

# ---------------------------------------------------------------------------
# 8. IAM role for the Lambda function
# ---------------------------------------------------------------------------
cat > /tmp/lambda-trust-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "Service": "lambda.amazonaws.com" },
    "Action": "sts:AssumeRole"
  }]
}
EOF

aws iam create-role --role-name PortfolioLambdaRole \
  --assume-role-policy-document file:///tmp/lambda-trust-policy.json

aws iam attach-role-policy --role-name PortfolioLambdaRole \
  --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole

cat > /tmp/lambda-bedrock-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Action": "bedrock:RetrieveAndGenerate",
    "Resource": "*"
  }]
}
EOF

aws iam put-role-policy --role-name PortfolioLambdaRole \
  --policy-name InvokeBedrockKB \
  --policy-document file:///tmp/lambda-bedrock-policy.json

export LAMBDA_ROLE_ARN=$(aws iam get-role --role-name PortfolioLambdaRole --query 'Role.Arn' --output text)

echo "Waiting 15s for IAM role to propagate..."
sleep 15

# ---------------------------------------------------------------------------
# 9. Package and deploy the Lambda function
# ---------------------------------------------------------------------------
cd portfolio-backend
zip -q function.zip lambda_function.py
cd ..

aws lambda create-function \
  --function-name "$LAMBDA_FUNCTION_NAME" \
  --runtime python3.12 \
  --role "$LAMBDA_ROLE_ARN" \
  --handler lambda_function.handler \
  --zip-file fileb://portfolio-backend/function.zip \
  --timeout 30 \
  --memory-size 256 \
  --environment "Variables={KNOWLEDGE_BASE_ID=${KB_ID},MODEL_ARN=${GEN_MODEL_ARN},ALLOWED_ORIGIN=https://${DIST_DOMAIN}}" \
  --region "$AWS_REGION"

# Public Function URL -- fine here since this endpoint only does read-only
# Q&A with no sensitive data or write access.
aws lambda create-function-url-config \
  --function-name "$LAMBDA_FUNCTION_NAME" \
  --auth-type NONE \
  --cors "{\"AllowOrigins\":[\"https://${DIST_DOMAIN}\"],\"AllowMethods\":[\"POST\"],\"AllowHeaders\":[\"content-type\"]}" \
  --region "$AWS_REGION"

aws lambda add-permission \
  --function-name "$LAMBDA_FUNCTION_NAME" \
  --statement-id FunctionURLAllowPublicAccess \
  --action lambda:InvokeFunctionUrl \
  --principal "*" \
  --function-url-auth-type NONE \
  --region "$AWS_REGION"

export FUNCTION_URL=$(aws lambda get-function-url-config \
  --function-name "$LAMBDA_FUNCTION_NAME" \
  --query 'FunctionUrl' --output text --region "$AWS_REGION")

echo "Lambda Function URL: $FUNCTION_URL"

# ---------------------------------------------------------------------------
# 10. Wire the Function URL into the front end and redeploy
# ---------------------------------------------------------------------------
sed -i.bak "s|const API_ENDPOINT = \"\";|const API_ENDPOINT = \"${FUNCTION_URL}\";|" index.html

aws s3 cp index.html "s3://${SITE_BUCKET}/index.html" --content-type "text/html"

aws cloudfront create-invalidation --distribution-id "$DIST_ID" --paths "/*"

echo ""
echo "============================================================"
echo "Done. Your site: https://${DIST_DOMAIN}"
echo "(Give CloudFront a few minutes to finish deploying if the"
echo "site doesn't load immediately.)"
echo "============================================================"
