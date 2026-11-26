"""Consumidor: retira mensagens, gera a guia e SÓ DEPOIS apaga (confirma).

Se o processamento falhar, a mensagem não é apagada: ela fica invisível
durante o visibility timeout (15 s) e depois volta para a fila.
"""
import json
import os
import time

from config import FILA, cliente_sqs, url_da_fila

sqs = cliente_sqs()
url = url_da_fila(sqs)
PID = os.getpid()


def agora():
    return time.strftime("%H:%M:%S")


def processar(pedido):
    if "requisicaoId" not in pedido:
        raise ValueError("mensagem sem requisicaoId")
    print(f"[{agora()}] PID {PID} | guia G-{pedido['requisicaoId']} | {pedido.get('hospital')}")


print(f"[{agora()}] consumidor PID {PID} ouvindo a fila '{FILA}'", flush=True)

while True:
    resp = sqs.receive_message(
        QueueUrl=url, MaxNumberOfMessages=10, WaitTimeSeconds=10,
        MessageSystemAttributeNames=["ApproximateReceiveCount"])
    for m in resp.get("Messages", []):
        try:
            processar(json.loads(m["Body"]))
            # confirmação: só apaga depois que a guia foi gerada
            sqs.delete_message(QueueUrl=url, ReceiptHandle=m["ReceiptHandle"])
        except Exception as e:
            print(f"[{agora()}] PID {PID} | falhou; volta para a fila: {e} "
                  f"| ApproximateReceiveCount={m['Attributes']['ApproximateReceiveCount']}")
    # flush para os logs aparecerem na hora quando a saída vai para arquivo (tee)
    print(end="", flush=True)
