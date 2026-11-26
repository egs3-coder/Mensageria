# Evidências

Prints da execução com o ElasticMQ local. Nomes sugeridos:

| Arquivo | O que mostra |
|---|---|
| `01-elasticmq-no-ar.png` | terminal com `docker run ... elasticmq-native` rodando |
| `02-fila-criada.png` | saída de `./scripts/criar_fila.sh` com `VisibilityTimeout: 15` |
| `03-produtor.png` | `python produtor.py` → "21 mensagens enviadas" |
| `04-um-consumidor.png` | 20 guias geradas + inválida voltando a cada 15 s (ReceiveCount 1, 2, 3…) |
| `05-dois-consumidores.png` | dois terminais lado a lado, PIDs diferentes, guias divididas |
| `06-dlq.png` | (opcional) 3 falhas e `./scripts/ver_dlq.sh` mostrando a mensagem na DLQ |
| `07-painel-elasticmq.png` | (opcional) painel http://localhost:9325 |

Vídeo: _colar aqui o link_
