#!/usr/bin/env bash
# Opcional: fila "guias-dlq" (mensagens mortas) e fila "guias-com-dlq" que manda
# para a DLQ qualquer mensagem recebida 3 vezes sem ser apagada (maxReceiveCount=3).
set -euo pipefail
export AWS_ACCESS_KEY_ID=x AWS_SECRET_ACCESS_KEY=x AWS_DEFAULT_REGION=us-east-1
EP=${SQS_ENDPOINT:-http://localhost:9324}

aws sqs create-queue --queue-name guias-dlq --endpoint-url "$EP"
DLQ_URL=$(aws sqs get-queue-url --queue-name guias-dlq --endpoint-url "$EP" --query QueueUrl --output text)
DLQ_ARN=$(aws sqs get-queue-attributes --queue-url "$DLQ_URL" --attribute-names QueueArn \
  --endpoint-url "$EP" --query Attributes.QueueArn --output text)

cat > /tmp/atributos-guias.json <<JSON
{
  "VisibilityTimeout": "15",
  "RedrivePolicy": "{\"deadLetterTargetArn\":\"$DLQ_ARN\",\"maxReceiveCount\":\"3\"}"
}
JSON

aws sqs create-queue --queue-name guias-com-dlq \
  --attributes file:///tmp/atributos-guias.json --endpoint-url "$EP"

aws sqs get-queue-attributes --queue-url "$(aws sqs get-queue-url --queue-name guias-com-dlq --endpoint-url "$EP" --query QueueUrl --output text)" \
  --attribute-names VisibilityTimeout RedrivePolicy --endpoint-url "$EP"
