#!/usr/bin/env bash
# Mostra o que caiu na DLQ (sem apagar).
set -euo pipefail
export AWS_ACCESS_KEY_ID=x AWS_SECRET_ACCESS_KEY=x AWS_DEFAULT_REGION=us-east-1
EP=${SQS_ENDPOINT:-http://localhost:9324}
URL=$(aws sqs get-queue-url --queue-name guias-dlq --endpoint-url "$EP" --query QueueUrl --output text)
aws sqs get-queue-attributes --queue-url "$URL" \
  --attribute-names ApproximateNumberOfMessages --endpoint-url "$EP"
aws sqs receive-message --queue-url "$URL" --visibility-timeout 0 \
  --attribute-names ApproximateReceiveCount --endpoint-url "$EP"
