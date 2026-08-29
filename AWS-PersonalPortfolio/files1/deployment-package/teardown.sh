#!/bin/bash
# ============================================================================
# Teardown: removes the AI assistant pieces (Lambda, Knowledge Base, S3
# Vectors) to stop any ongoing cost. Leaves the S3 site bucket + CloudFront
# distribution in place, since those cost pennies and there's no reason to
# tear the site itself down between work sessions.
#
# Run this if you're taking a break from active development and want to be
# extra safe with the remaining credit balance. Re-run deploy.sh's relevant
# sections to recreate everything later -- the markdown source docs and
# Lambda code aren't deleted by this script, just the deployed AWS resources.
# ============================================================================

set -e

# Re-export the same variables used in deploy.sh (edit if you changed names)
export AWS_REGION="us-east-1"
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export DOCS_BUCKET="sreenivas-kb-docs-${ACCOUNT_ID}"
export VECTOR_BUCKET="sreenivas-kb-vectors-${ACCOUNT_ID}"
export VECTOR_INDEX="sreenivas-kb-index"
export KB_NAME="sreenivas-portfolio-kb"
export LAMBDA_FUNCTION_NAME="portfolio-assistant"

# ---------------------------------------------------------------------------
# 1. Delete the Lambda function
# ---------------------------------------------------------------------------
aws lambda delete-function --function-name "$LAMBDA_FUNCTION_NAME" --region "$AWS_REGION" || true

# ---------------------------------------------------------------------------
# 2. Find and delete the Knowledge Base (and its data source)
# ---------------------------------------------------------------------------
KB_ID=$(aws bedrock-agent list-knowledge-bases --region "$AWS_REGION" \
  --query "knowledgeBaseSummaries[?name=='${KB_NAME}'].knowledgeBaseId" --output text)

if [ -n "$KB_ID" ]; then
  DATA_SOURCE_ID=$(aws bedrock-agent list-data-sources --knowledge-base-id "$KB_ID" --region "$AWS_REGION" \
    --query 'dataSourceSummaries[0].dataSourceId' --output text)

  if [ -n "$DATA_SOURCE_ID" ] && [ "$DATA_SOURCE_ID" != "None" ]; then
    aws bedrock-agent delete-data-source --knowledge-base-id "$KB_ID" --data-source-id "$DATA_SOURCE_ID" --region "$AWS_REGION" || true
  fi

  aws bedrock-agent delete-knowledge-base --knowledge-base-id "$KB_ID" --region "$AWS_REGION" || true
  echo "Deleted Knowledge Base: $KB_ID"
else
  echo "No Knowledge Base found named ${KB_NAME} -- skipping"
fi

# ---------------------------------------------------------------------------
# 3. Delete the S3 Vectors index and bucket
# ---------------------------------------------------------------------------
aws s3vectors delete-index --vector-bucket-name "$VECTOR_BUCKET" --index-name "$VECTOR_INDEX" --region "$AWS_REGION" || true
aws s3vectors delete-vector-bucket --vector-bucket-name "$VECTOR_BUCKET" --region "$AWS_REGION" || true

# ---------------------------------------------------------------------------
# 4. IAM roles (safe to remove, cost nothing but good hygiene)
# ---------------------------------------------------------------------------
aws iam delete-role-policy --role-name PortfolioKBRole --policy-name PortfolioKBPolicy || true
aws iam delete-role --role-name PortfolioKBRole || true

aws iam detach-role-policy --role-name PortfolioLambdaRole \
  --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole || true
aws iam delete-role-policy --role-name PortfolioLambdaRole --policy-name InvokeBedrockKB || true
aws iam delete-role --role-name PortfolioLambdaRole || true

echo ""
echo "============================================================"
echo "Teardown complete. Lambda, Knowledge Base, and S3 Vectors"
echo "are removed. The site bucket and CloudFront distribution"
echo "were left running (negligible cost)."
echo ""
echo "NOTE: the docs bucket (${DOCS_BUCKET}) with your resume/about/"
echo "projects markdown files was NOT deleted -- it's just sitting"
echo "there for when you rebuild the Knowledge Base later."
echo "============================================================"
