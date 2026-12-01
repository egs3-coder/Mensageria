# Evidências

## Saídas em texto (geradas por `./scripts/demo.sh`)

| Arquivo | O que mostra |
|---|---|
| `00-elasticmq-no-ar.txt` | container do ElasticMQ rodando |
| `01-filas-criadas.txt` | filas criadas, `VisibilityTimeout: 15` e `RedrivePolicy` |
| `02-produtor.txt` / `02-um-consumidor.txt` | 21 mensagens enviadas; 20 guias e a inválida voltando a cada 15 s |
| `03-consumidor-A.txt` / `03-consumidor-B.txt` / `03-dois-consumidores-resumo.txt` | divisão entre os dois PIDs |
| `04-dlq.txt` | 3 falhas e a mensagem na `guias-dlq` |

## Prints de tela

| Arquivo | O que mostra |
|---|---|
| `01-elasticmq-no-ar-e-fila-criada.png` | imagem baixada, container `elasticmq` rodando, fila `guias` com `VisibilityTimeout: 15` |
| `02-fila-com-dlq-e-produtor.png` | `guias-dlq` e `guias-com-dlq` com `RedrivePolicy` (`maxReceiveCount: 3`) |
| `03-produtor-e-consumidor.png` | 21 mensagens enviadas e o consumidor gerando as guias |
| `04-um-consumidor-reentrega.png` | 20 guias + inválida voltando a cada 15 s (ReceiveCount 1 → 4) |
| `05-dois-consumidores.png` | PIDs 4318 e 4319 dividindo as guias (13 × 7) |
| `06-dlq.png` | 3 falhas e a mensagem na `guias-dlq` |
| `07-evidencias-no-github.png` | fim do demo e evidências enviadas ao GitHub |

## Vídeo

https://youtu.be/3goLfIz65rg

Comandos usados na gravação, na ordem: [../docs/passo-a-passo-codespaces.pdf](../docs/passo-a-passo-codespaces.pdf)
