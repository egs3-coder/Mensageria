"""Produtor: publica 20 pedidos de guia válidos e 1 inválido (sem requisicaoId)."""
import json

from config import FILA, cliente_sqs, url_da_fila

sqs = cliente_sqs()
url = url_da_fila(sqs)

for i in range(1, 21):
    pedido = {"requisicaoId": f"R-{i:03d}", "hospital": "H-Recife"}
    sqs.send_message(QueueUrl=url, MessageBody=json.dumps(pedido))
    print("enviado", pedido["requisicaoId"])

# Mensagem inválida: falta o campo requisicaoId, o consumidor vai falhar nela
sqs.send_message(QueueUrl=url, MessageBody=json.dumps({"hospital": "H-Recife"}))
print("enviado INVALIDO (sem requisicaoId)")

print(f"21 mensagens enviadas para a fila '{FILA}'")
