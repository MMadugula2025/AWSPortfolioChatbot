# Deployment Package

Everything needed to deploy the portfolio site + AI assistant to your AWS
account via CLI.

## Contents
```
index.html               the static site
about.md, resume.md,
  projects.md             content for the AI assistant's knowledge base
portfolio-backend/
  lambda_function.py      the RAG orchestrator Lambda
deploy.sh                 creates everything
teardown.sh                removes the AI pieces (keeps the site running)
```

## Before you run anything

1. **AWS CLI v2** installed and `aws configure` run with credentials for
   your $140-credit account.
2. **`jq`** installed (`brew install jq` on Mac, `apt install jq` on
   Debian/Ubuntu) — the script uses it to parse JSON responses.
3. **Enable Bedrock model access** (one-time, console-only step):
   Bedrock console → *Model access* → *Manage model access* → enable
   **Titan Text Embeddings V2** and **Claude 3.5 Haiku**. This can't be
   done cleanly via CLI, unfortunately — it's the one manual step in this
   whole process.
4. Put `deploy.sh`, `teardown.sh`, `index.html`, the three `.md` files, and
   the `portfolio-backend/` folder all in the same working directory
   (they already are, if you downloaded this whole package).
5. `chmod +x deploy.sh teardown.sh`

## Running it

Don't run the whole script blind — open `deploy.sh` in an editor and
copy/paste section by section into your terminal. Each numbered section
(`# 1.`, `# 2.`, etc.) is a logical stage; confirm each one succeeded
before moving to the next; a couple of stages (IAM role propagation,
Bedrock ingestion) need a few seconds to settle, and the script has
`sleep` calls for that, but it's still worth watching the output.

Rough order:
1. S3 bucket for the site
2. CloudFront distribution (takes 5-15 min to fully deploy — that's normal AWS behavior, not a hang)
3. S3 bucket for your resume/about/projects docs
4. S3 Vectors bucket + index (the cheap vector store)
5. IAM role for Bedrock
6. The Knowledge Base itself
7. Data source + ingestion job (embeds your docs — should finish in under 2 minutes for 3 small files)
8. IAM role for Lambda
9. The Lambda function + public Function URL
10. Wires the Function URL into `index.html` and redeploys to S3/CloudFront

At the end it prints your live CloudFront URL.

## Cost expectations

| Piece | Expected cost |
|---|---|
| S3 (site + docs bucket) | Pennies/month |
| CloudFront | Free tier covers low personal traffic |
| S3 Vectors | Fractions of a cent for a resume-sized KB |
| Lambda + Function URL | Free tier covers this easily |
| Bedrock (Titan embeddings + Claude Haiku generation) | A few cents per test session |

**The one thing to actively avoid**: don't let anything create an
OpenSearch Serverless collection (some Bedrock console "quick create" KB
flows default to it) — it has a background compute floor of roughly
$345/month even at zero traffic, which would wipe out your $140 balance
in under two weeks. This script uses S3 Vectors specifically to avoid that.

## Between work sessions

Run `teardown.sh` to remove the Lambda function, Knowledge Base, and S3
Vectors index/bucket (the pieces with any ongoing usage-based cost). It
leaves your S3 site bucket and CloudFront distribution running, since
those cost fractions of a cent and there's no reason to take the live
site down. Your source docs (`about.md`, `resume.md`, `projects.md`)
stay in the docs bucket too, so rebuilding later is just re-running
sections 4 through 10 of `deploy.sh`.

## After deploying

- Test the chat widget on the live site with a few questions.
- Check CloudWatch Logs for the Lambda function if anything errors.
- Check Billing → Budgets against your $140 balance periodically.
- Update the placeholder GitHub link in the Projects section of
  `index.html` once you've pushed this code somewhere.
