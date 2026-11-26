"""Configuração compartilhada entre produtor e consumidor.

Por padrão aponta para o ElasticMQ local (Caminho A). Para usar o Amazon SQS
de verdade (Caminho B), rode com SQS_ENDPOINT=aws e AWS_REGION=<região da fila>;
nesse caso as credenciais vêm do `aws configure`, nunca do código.
"""
import os

import boto3

ENDPOINT = os.getenv("SQS_ENDPOINT", "http://localhost:9324")
REGIAO = os.getenv("AWS_REGION", "us-east-1")
FILA = os.getenv("FILA", "guias")


def cliente_sqs():
    if ENDPOINT == "aws":
        # Caminho B: SQS real, credenciais do ~/.aws (aws configure)
        return boto3.client("sqs", region_name=REGIAO)
    # Caminho A: ElasticMQ aceita qualquer credencial
    return boto3.client(
        "sqs", endpoint_url=ENDPOINT, region_name=REGIAO,
        aws_access_key_id="x", aws_secret_access_key="x")


def url_da_fila(sqs):
    return sqs.get_queue_url(QueueName=FILA)["QueueUrl"]
