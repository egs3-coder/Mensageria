#!/usr/bin/env bash
# Passo 2: cria a fila "guias" com visibility timeout de 15 s no ElasticMQ.
set -euo pipefail
export AWS_ACCESS_KEY_ID=x AWS_SECRET_ACCESS_KEY=x AWS_DEFAULT_REGION=us-east-1
EP=${SQS_ENDPOINT:-http://localhost:9324}

aws sqs create-queue --queue-name guias \
  --attributes VisibilityTimeout=15 --endpoint-url "$EP"

aws sqs get-queue-attributes --queue-url "$(aws sqs get-queue-url --queue-name guias --endpoint-url "$EP" --query QueueUrl --output text)" \
  --attribute-names VisibilityTimeout --endpoint-url "$EP"
