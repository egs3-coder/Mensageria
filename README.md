# Atividade individual 2 — Mensageria (Rota Vital)

Infraestrutura de Software · ADS · CESAR School · 2026.2

Uma fila compatível com o Amazon SQS, **um produtor** que publica pedidos de guia de transporte do Rota Vital e **dois consumidores** que geram as guias. O objetivo é ver na prática:

1. a mensagem só sai da fila quando o consumidor **confirma** (apaga);
2. vários consumidores **dividem o trabalho**;
3. a fila padrão entrega **pelo menos uma vez**;
4. uma falha faz a mensagem **voltar depois do visibility timeout** (e, no opcional, ir para a DLQ).

**Caminho escolhido: Caminho A — ElasticMQ local em Docker** (sem conta AWS e sem cartão), executado no **GitHub Codespaces**.

| Entrega | Link |
|---|---|
| 🎥 Vídeo (até 3 min) | https://youtu.be/Raix39cdDwc |
| 📄 Passo a passo dos comandos usados no Codespaces (PDF) | [docs/passo-a-passo-codespaces.pdf](docs/passo-a-passo-codespaces.pdf) |
| 🖼️ Evidências (prints e saídas) | [evidencias/](evidencias/) |

### Checklist da entrega

| Requisito | Situação | Onde está |
|---|---|---|
| Fila compatível com SQS no ar, com visibility timeout | ✅ Feito | ElasticMQ em Docker, fila `guias` com `VisibilityTimeout=15` — [print](evidencias/01-elasticmq-no-ar-e-fila-criada.png) |
| Produtor publicando as mensagens, incluindo a inválida | ✅ Feito | [`produtor.py`](produtor.py) — 20 válidas + 1 inválida |
| Consumidor que processa e só então apaga | ✅ Feito | [`consumidor.py`](consumidor.py) — `delete_message` após `processar()` |
| Dois consumidores dividindo o trabalho | ✅ Feito | PIDs 4318 e 4319, 13 × 7 guias — [print](evidencias/05-dois-consumidores.png) |
| Mensagem inválida voltando após o visibility timeout | ✅ Feito | a cada 15 s, `ApproximateReceiveCount` subindo — [print](evidencias/04-um-consumidor-reentrega.png) |
| DLQ após 3 tentativas (opcional) | ✅ Feito | `guias-dlq` com `maxReceiveCount=3` — [print](evidencias/06-dlq.png) |
| README com como rodar, caminho escolhido e respostas | ✅ Feito | este arquivo |
| Pasta `evidencias/` com prints e saídas | ✅ Feito | [evidencias/](evidencias/) |
| Vídeo de até 3 minutos | ✅ Feito | [1min48s](https://youtu.be/Raix39cdDwc) |
| Seção "Uso de IA" | ✅ Feito | [Uso de IA](#uso-de-ia) |

---

## Estrutura

```
.
├── config.py                  # cliente boto3 + endpoint (ElasticMQ ou SQS real)
├── produtor.py                # publica 20 pedidos válidos + 1 inválido
├── consumidor.py              # processa, e só depois apaga a mensagem
├── docker-compose.yml         # alternativa ao docker run (sobe o ElasticMQ)
├── requirements.txt
├── scripts/
│   ├── criar_fila.sh          # cria a fila "guias" com VisibilityTimeout=15
│   ├── criar_fila_com_dlq.sh  # opcional: "guias-com-dlq" + "guias-dlq" (maxReceiveCount=3)
│   ├── estado_fila.sh         # mensagens visíveis / em voo
│   ├── ver_dlq.sh             # mostra o que caiu na DLQ
│   └── demo.sh                # roda tudo e grava as saídas em evidencias/
├── docs/passo-a-passo-codespaces.pdf  # comandos usados no Codespaces e no vídeo
└── evidencias/                # prints dos comandos e das saídas
```

## Pré-requisitos

**Ambiente usado: GitHub Codespaces.** No repositório, botão **Code → Codespaces → Create codespace on main**. A configuração em `.devcontainer/` já traz Docker, Python, boto3 e AWS CLI.

Para rodar no próprio computador: Docker Desktop, AWS CLI v2 e Python 3.12 com `pip install -r requirements.txt` (no Windows, usar Git Bash ou WSL para os scripts `.sh`).

## Como rodar

### Atalho: tudo com um comando

Com o Docker aberto, a partir da raiz do repositório:

```bash
pip install -r requirements.txt
./scripts/demo.sh
```

O script sobe o ElasticMQ, cria as filas, roda os três cenários (um consumidor, dois consumidores e DLQ) e grava todas as saídas em `evidencias/` (~3 min). Os passos abaixo fazem o mesmo à mão, em terminais separados.

### 1. Subir o ElasticMQ (terminal 1, deixar rodando)

```bash
docker run --rm -p 9324:9324 -p 9325:9325 softwaremill/elasticmq-native
# ou: docker compose up
```

Opcional: o painel web do ElasticMQ fica em http://localhost:9325. No Codespaces o encaminhamento dessa porta retornou erro 502, então o estado da fila foi conferido pelo terminal com `./scripts/estado_fila.sh`.

### 2. Criar a fila com visibility timeout de 15 s (terminal 2)

```bash
./scripts/criar_fila.sh
```

Equivale a:

```bash
export AWS_ACCESS_KEY_ID=x AWS_SECRET_ACCESS_KEY=x AWS_DEFAULT_REGION=us-east-1
aws sqs create-queue --queue-name guias --attributes VisibilityTimeout=15 \
    --endpoint-url http://localhost:9324
```

### 3. Cenário 1 — um consumidor

```bash
python consumidor.py   # em um terminal
python produtor.py     # em outro terminal
```

Esperado: as 20 guias (`G-R-001` … `G-R-020`) aparecem e a mensagem inválida (sem `requisicaoId`) volta **a cada 15 s**, com `ApproximateReceiveCount` subindo 1, 2, 3, 4…

### 4. Cenário 2 — dois consumidores

Parar tudo com Ctrl+C. Limpar a fila (a mensagem inválida do cenário 1 continua lá):

```bash
export AWS_ACCESS_KEY_ID=x AWS_SECRET_ACCESS_KEY=x AWS_DEFAULT_REGION=us-east-1
URL=$(aws sqs get-queue-url --queue-name guias --endpoint-url http://localhost:9324 --query QueueUrl --output text)
aws sqs purge-queue --queue-url "$URL" --endpoint-url http://localhost:9324
```

Abrir **dois terminais** com `python consumidor.py` (cada um mostra o seu PID) e rodar `python produtor.py` num terceiro.

### 5. Opcional — fila de mensagens mortas (DLQ)

```bash
./scripts/criar_fila_com_dlq.sh
FILA=guias-com-dlq python consumidor.py      # em um terminal
FILA=guias-com-dlq python produtor.py        # em outro terminal
# após ~45 s (3 tentativas), conferir a DLQ:
./scripts/ver_dlq.sh
```

A fila `guias-com-dlq` tem `RedrivePolicy` com `maxReceiveCount=3`: na terceira falha a mensagem inválida deixa de voltar para o consumidor e vai para `guias-dlq`.

---

## Resultados observados

Execução real no **ElasticMQ em Docker** (GitHub Codespaces), em 01/12/2026, com `./scripts/demo.sh`. Saídas completas em texto e prints em [`evidencias/`](evidencias/).

**Fila no ar** — container `softwaremill/elasticmq-native` rodando nas portas 9324/9325 e fila `guias` criada com `"VisibilityTimeout": "15"` ([print](evidencias/01-elasticmq-no-ar-e-fila-criada.png)).

**Um consumidor** — 21 mensagens enviadas, as 20 guias geradas às 14:36:04 e a inválida voltando **a cada 15 s** ([print](evidencias/04-um-consumidor-reentrega.png)):

```
[14:36:04] PID 3868 | guia G-R-020 | H-Recife
[14:36:04] PID 3868 | falhou; volta para a fila: mensagem sem requisicaoId | ApproximateReceiveCount=1
[14:36:19] PID 3868 | falhou; volta para a fila: mensagem sem requisicaoId | ApproximateReceiveCount=2
[14:36:34] PID 3868 | falhou; volta para a fila: mensagem sem requisicaoId | ApproximateReceiveCount=3
[14:36:49] PID 3868 | falhou; volta para a fila: mensagem sem requisicaoId | ApproximateReceiveCount=4
```

**Dois consumidores** — as 20 guias se dividiram 13 × 7, cada uma gerada uma única vez, fora de ordem ([print](evidencias/05-dois-consumidores.png)):

| Consumidor | Guias geradas |
|---|---|
| PID 4318 (13) | R-002, 004, 005, 007, 008, 009, 010, 013, 014, 015, 017, 019 e **R-001 (às 14:37:12)** |
| PID 4319 (7) | R-003, 006, 011, 012, 016, 018, 020 |

Observações:

- A divisão não foi meio a meio: cada `receive_message` pega até 10 mensagens, então quem pede primeiro leva um lote maior.
- A **mensagem inválida alternou entre os consumidores**: `ReceiveCount=1` no PID 4319 (14:36:57), `=2` no PID 4318 (14:37:12) e `=3` de novo no PID 4319 (14:37:27). A reentrega não fica presa ao consumidor que falhou.
- A **R-001 chegou 15 s atrasada**. A explicação mais provável: o consumidor do cenário anterior foi encerrado no meio de uma espera (long polling) e o ElasticMQ entregou a R-001 a ele. Como ninguém apagou a mensagem, ela ficou invisível pelo visibility timeout e depois foi reentregue ao PID 4318. Nenhuma guia se perdeu: é justamente o "apagar só depois de processar" funcionando.

**DLQ (opcional)** — na fila `guias-com-dlq` (`maxReceiveCount=3`) a inválida falhou 3 vezes (14:37:32, 14:37:47, 14:38:02) e depois não voltou mais; `./scripts/ver_dlq.sh` mostrou `ApproximateNumberOfMessages: "1"` na `guias-dlq` com o corpo `{"hospital": "H-Recife"}` ([print](evidencias/06-dlq.png)).

---

## Respostas

### 1. Por que o consumidor só apaga a mensagem depois de processar? O que aconteceria se apagasse antes?

A mensagem só deve ser apagada depois que o processamento terminar com sucesso. Esse apagamento informa à fila que o consumidor concluiu o trabalho.

Se a mensagem fosse apagada assim que fosse recebida e ocorresse algum problema depois (uma exceção, uma falha no processo ou uma queda de energia), ela desapareceria da fila sem que a guia fosse criada. Dessa forma, o pedido seria perdido.

Ao apagar a mensagem apenas no final, qualquer erro faz com que ela permaneça na fila. Quando o *visibility timeout* termina, ela volta a ficar disponível para ser processada novamente. Foi isso que aconteceu com a mensagem inválida: como o `delete_message` não foi executado, ela continuou reaparecendo.

### 2. Com dois consumidores, como as mensagens se dividiram? A ordem foi mantida? O que a documentação do SQS diz sobre ordem nas filas padrão?

**Divisão:** as mensagens foram distribuídas entre os consumidores, mas não de forma exatamente equilibrada: um recebeu **13** mensagens e o outro recebeu **7**. Nenhuma guia foi gerada duas vezes. Essa diferença ocorre porque cada consumidor pode buscar um lote de até 10 mensagens por vez.

**Ordem:** a fila padrão não garante que as mensagens sejam processadas na mesma ordem em que foram enviadas. Por exemplo, o processo com PID 4318 recebeu mensagens como R-002, R-004 e R-005, enquanto o PID 4319 recebeu R-003, R-006 e R-011. A mensagem R-001, apesar de ter sido enviada primeiro, só foi transformada em guia mais tarde.

**Documentação do SQS:** as filas padrão oferecem uma ordenação do tipo *best-effort*. Isso significa que o serviço tenta manter a ordem, mas não fornece uma garantia absoluta. Quando a ordem é obrigatória, deve ser utilizada uma **fila FIFO** com `MessageGroupId`. Nesse caso, a ordem é garantida dentro de cada grupo, embora normalmente exista uma limitação maior de desempenho.

### 3. A fila padrão garante entrega pelo menos uma vez, e a mesma mensagem pode chegar duas vezes. O que isso exige do consumidor? Como vocês o tornariam idempotente?

O consumidor precisa ser **idempotente**. Isso significa que processar a mesma mensagem várias vezes deve produzir o mesmo resultado de processá-la apenas uma vez. Essa preocupação é importante porque, sem esse cuidado, uma mesma requisição poderia gerar duas guias iguais.

Para evitar isso:

1. O `requisicaoId` seria usado como identificador único.
2. Antes de criar uma nova guia, o sistema verificaria em um banco de dados, DynamoDB ou Redis se já existe uma guia associada àquele identificador (por exemplo, `G-<requisicaoId>`).
3. Se a guia já existir, o consumidor consideraria a mensagem concluída e simplesmente a removeria da fila.

Uma solução ainda mais segura seria criar uma **restrição de unicidade** no banco de dados. Assim, mesmo que dois consumidores tentassem processar a mesma mensagem ao mesmo tempo, apenas um conseguiria inserir o registro correspondente.

### 4. Expliquem o visibility timeout com o que viram na mensagem inválida. Para que serve uma DLQ?

**Visibility timeout:** quando um consumidor recebe uma mensagem, ela não é imediatamente removida da fila. Em vez disso, fica temporariamente invisível para os demais consumidores durante o período definido pelo *visibility timeout*; no teste, esse período era de **15 segundos**. Se o processamento terminar corretamente, o consumidor apaga a mensagem. Caso contrário, quando os 15 segundos terminam, ela volta a ficar visível e pode ser recebida novamente.

A mensagem inválida demonstrou esse comportamento: como causava um erro e nunca era apagada, reaparecia a cada 15 segundos. O valor de `ApproximateReceiveCount` aumentava a cada tentativa (1, 2, 3, 4…) e a mensagem chegou a alternar entre os dois processos (PIDs 4319 e 4318).

**DLQ:** uma DLQ, ou fila de mensagens mortas, impede que uma mensagem problemática seja processada indefinidamente. Depois de atingir o número máximo de tentativas definido em `maxReceiveCount`, a mensagem é transferida para a DLQ. Assim, ela pode ser analisada e corrigida posteriormente, sem continuar a consumir recursos ou atrapalhar o processamento das mensagens válidas.

### 5. No Rota Vital, qual a diferença entre o hospital chamar a emissão de guia diretamente (síncrono) e passar por uma fila (assíncrono)? O que se ganha e o que se perde?

**Síncrono:** o hospital faz uma chamada direta ao serviço de emissão de guias e permanece esperando uma resposta. Se esse serviço estiver lento ou indisponível, a própria operação do hospital pode ficar bloqueada ou falhar.

**Assíncrono:** o hospital apenas envia o pedido para uma fila. Depois que a mensagem é aceita, ele pode continuar o seu trabalho sem esperar que a guia seja criada. O serviço responsável pelas guias processa os pedidos depois, de acordo com a sua capacidade.

| ✅ O que se ganha | ⚠️ O que se perde |
|---|---|
| Os sistemas ficam desacoplados: uma falha em um deles não interrompe necessariamente o outro. | A guia não fica disponível imediatamente; o hospital recebe apenas a confirmação de que o pedido foi aceito. |
| A fila absorve picos de pedidos, evitando que o serviço de emissão fique sobrecarregado. | É necessário criar outra forma de consultar ou comunicar o resultado (consulta posterior, notificação ou novo evento). |
| É possível aumentar a capacidade adicionando mais consumidores. | Em uma fila padrão, a ordem das mensagens não é garantida. |
| Mensagens que falharam podem ser processadas novamente. | A mesma mensagem pode ser entregue mais de uma vez, o que exige um consumidor idempotente. |
| O hospital não precisa ficar conectado ao serviço de emissão durante todo o processamento. | O acompanhamento e a depuração ficam mais complexos: é preciso monitorar a fila, a DLQ e o estado final de cada pedido. |

---

## O que o vídeo mostra

**Vídeo (1min48s, narrado e com legendas explicativas):** https://youtu.be/Raix39cdDwc · comandos usados, na ordem: [PDF do passo a passo](docs/passo-a-passo-codespaces.pdf).

Gravação de tela no GitHub Codespaces. As legendas, sincronizadas com o terminal, explicam cada trecho (confirmação, divisão do trabalho, reentrega, idempotência e DLQ):

1. **Fila no ar:** saída do `./scripts/demo.sh` com a imagem `softwaremill/elasticmq-native` baixada, o contêiner `elasticmq` rodando nas portas 9324/9325 e a fila `guias` criada (`QueueUrl .../000000000000/guias`, `VisibilityTimeout: 15`).
2. **Produtor:** as 21 mensagens enviadas (R-001 a R-020 e a inválida sem `requisicaoId`).
3. **Um consumidor e reentrega:** o PID 3868 gera as 20 guias e a mensagem inválida volta às 14:36:04, :19, :34 e :49, com `ApproximateReceiveCount` de 1 a 4.
4. **Dois consumidores dividindo o trabalho:** resumo do cenário 2 (PID 4318 com 13 guias e PID 4319 com 7) e dois terminais rodando `python consumidor.py` ao vivo (PIDs 14261 e 13679), com a mensagem inválida **alternando entre os dois** a cada 15 s e o `ApproximateReceiveCount` subindo (5, 6, 7, 8… até 22).
5. **DLQ (opcional):** o PID 4620 falha 3 vezes na fila `guias-com-dlq` e `./scripts/ver_dlq.sh` mostra `ApproximateNumberOfMessages: "1"` na `guias-dlq`.

---

## Uso de IA

Declaração conforme a PO-CESAR-021 (uso permitido com declaração).

- **Ferramenta:** Claude (Anthropic).
- **Finalidade:**
  - **Construção das ferramentas de código** para rodar a fila no ElasticMQ: produtor, consumidor, `config.py`, scripts de criação da fila e da DLQ (`scripts/`), o script `demo.sh` que gera as evidências e a configuração do GitHub Codespaces (`.devcontainer/`).
  - **Orientação sobre como fazer a tarefa:** passo a passo para executar no Codespaces, montar os terminais e gravar o vídeo, além de ajuda na organização do README, das evidências e do PDF com os comandos usados, e na inserção das legendas explicativas no vídeo (o áudio e a gravação são meus).
  - **Respostas às cinco perguntas:** partiram de um rascunho gerado pela IA, que reescrevi com as minhas palavras e conferi com os resultados da minha execução (PIDs, divisão 13 × 7, reentrega da R-001) e com a documentação da AWS. A IA também ajudou a organizar a formatação no README.
- **Como validei:** executei tudo no GitHub Codespaces com o ElasticMQ em Docker e conferi que as 20 guias foram geradas, que os dois consumidores dividiram as mensagens, que a mensagem inválida voltou a cada 15 s com `ApproximateReceiveCount` aumentando e que ela foi para a DLQ na 3ª tentativa. Comparei as respostas com a documentação da AWS (visibility timeout, filas padrão e DLQ). Os prints e as saídas estão em [`evidencias/`](evidencias/) e a execução está no [vídeo](https://youtu.be/Raix39cdDwc).

## Referências

- ElasticMQ: https://github.com/softwaremill/elasticmq
- Visibility timeout: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-visibility-timeout.html
- Filas padrão: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/standard-queues.html
- DLQ: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-dead-letter-queues.html
