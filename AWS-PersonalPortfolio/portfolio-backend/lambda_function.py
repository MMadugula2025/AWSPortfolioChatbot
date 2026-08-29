import json
import os
import boto3

bedrock_agent_runtime = boto3.client("bedrock-agent-runtime")

KNOWLEDGE_BASE_ID = os.environ["KNOWLEDGE_BASE_ID"]
MODEL_ARN = os.environ["MODEL_ARN"]

SYSTEM_PROMPT = (
    "You are a helpful assistant embedded on Mahati's portfolio "
    "website. Answer questions about her background, skills, certifications, "
    "and projects using only the provided context. If the answer isn't in the "
    "context, say you don't have that information rather than guessing. Keep "
    "answers concise and professional, as if speaking to a recruiter or "
    "hiring manager. Respond in plain text only -- do not use Markdown formatting like #, *, **, or bullet dashes."
)

MAX_QUESTION_LENGTH = 500


def handler(event, context):
    http_method = event.get("requestContext", {}).get("http", {}).get("method", "")
    if http_method == "OPTIONS":
        return _response(200, {})

    try:
        body = json.loads(event.get("body") or "{}")
    except json.JSONDecodeError:
        return _response(400, {"error": "Invalid JSON body"})

    question = (body.get("question") or "").strip()

    if not question:
        return _response(400, {"error": "Missing 'question' in request body"})

    if len(question) > MAX_QUESTION_LENGTH:
        return _response(
            400, {"error": f"Question too long (max {MAX_QUESTION_LENGTH} chars)"}
        )

    try:
        result = bedrock_agent_runtime.retrieve_and_generate(
            input={"text": question},
            retrieveAndGenerateConfiguration={
                "type": "KNOWLEDGE_BASE",
                "knowledgeBaseConfiguration": {
                    "knowledgeBaseId": KNOWLEDGE_BASE_ID,
                    "modelArn": MODEL_ARN,
                    "generationConfiguration": {
                        "promptTemplate": {
                            "textPromptTemplate": (
                                SYSTEM_PROMPT
                                + "\n\nContext:\n$search_results$"
                                + "\n\nQuestion: $query$\n\nAnswer:"
                            )
                        }
                    },
                },
            },
        )

        answer = result["output"]["text"]

        sources = []
        for citation in result.get("citations", []):
            for ref in citation.get("retrievedReferences", []):
                uri = ref.get("location", {}).get("s3Location", {}).get("uri")
                if uri and uri not in sources:
                    sources.append(uri)

        return _response(200, {"answer": answer, "sources": sources})

    except bedrock_agent_runtime.exceptions.ThrottlingException:
        return _response(429, {"error": "Too many requests, please try again shortly"})
    except Exception as e:
        print(f"Error calling Bedrock: {e}")
        return _response(500, {"error": "Something went wrong processing your question"})


def _response(status_code, body_dict):
    return {
        "statusCode": status_code,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps(body_dict),
    }
