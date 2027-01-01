# AWS Portfolio Chatbot

A portfolio website with a built-in AI chatbot. Visitors such as recruiters and hiring managers can ask about the resume and projects in plain language instead of searching through the pages themselves.

## What it does

- Answers questions about experience, skills, certifications and projects
- Bases its answers on the resume and project write-ups instead of relying only on what the model already knows
- Shows the chat directly on the portfolio site
- Runs on a serverless back end, with no servers to manage

## AI model

The chatbot uses **Anthropic's Claude Haiku 4.5** on **Amazon Bedrock**, through a US cross-region inference profile (`us.anthropic.claude-haiku-4-5-20251001-v1:0`). Haiku is Anthropic's lightweight model tier, built for speed and efficiency, which suits short question-and-answer chat.

## How it answers a question

The chatbot uses retrieval-augmented generation (RAG):

1. A visitor types a question on the website.
2. The question is sent to an AWS Lambda function.
3. Amazon Bedrock Knowledge Bases searches the resume and project documents for the most relevant passages.
4. Claude Haiku 4.5 writes an answer based on those passages.
5. The answer appears in the chat window.

## AWS services used

| Service | What it does here |
|---|---|
| Amazon S3 | Stores the website files and source documents |
| Amazon CloudFront | Delivers the website quickly and securely over HTTPS |
| AWS Lambda | Runs the back-end code, reached through a Function URL |
| Amazon Bedrock | Provides access to the Claude model that writes the answers |
| Amazon Bedrock Knowledge Bases | Splits the documents into searchable pieces and retrieves the relevant ones |
| Amazon S3 Vectors | Stores the embeddings used to search by meaning |
| AWS IAM | Limits each component to the access it needs |
| Amazon CloudWatch | Keeps logs for monitoring and troubleshooting |
