#!/usr/bin/env bash
# Mostra quantas mensagens estão visíveis e quantas estão "em voo" (recebidas, não apagadas).
set -euo pipefail
export AWS_ACCESS_KEY_ID=x AWS_SECRET_ACCESS_KEY=x AWS_DEFAULT_REGION=us-east-1
EP=${SQS_ENDPOINT:-http://localhost:9324}
FILA=${FILA:-guias}
URL=$(aws sqs get-queue-url --queue-name "$FILA" --endpoint-url "$EP" --query QueueUrl --output text)
aws sqs get-queue-attributes --queue-url "$URL" --endpoint-url "$EP" \
  --attribute-names ApproximateNumberOfMessages ApproximateNumberOfMessagesNotVisible VisibilityTimeout
