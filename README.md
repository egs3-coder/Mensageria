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
| 🎥 Vídeo (até 3 min) | https://youtu.be/3goLfIz65rg |
| 📄 Passo a passo dos comandos usados no Codespaces (PDF) | [docs/passo-a-passo-codespaces.pdf](docs/passo-a-passo-codespaces.pdf) |
| 🖼️ Evidências (prints e saídas) | [evidencias/](evidencias/) |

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

- Docker Desktop (ou outro runtime compatível)
- AWS CLI v2
- Python 3.12 e boto3: `pip install -r requirements.txt`

No Windows, usar Git Bash ou WSL para os scripts `.sh`.

**Sem instalar nada: GitHub Codespaces.** No repositório, botão **Code → Codespaces → Create codespace on main**. A configuração em `.devcontainer/` já traz Docker, AWS CLI e boto3. Depois é só rodar os comandos abaixo no terminal do Codespace (o painel do ElasticMQ abre pela aba **Ports**, porta 9325).

## Como rodar

### Atalho: tudo com um comando

Com o Docker aberto, a partir da raiz do repositório:

```bash
pip install -r requirements.txt
./scripts/demo.sh
```

O script sobe o ElasticMQ, cria as filas, roda os três cenários (um consumidor, dois consumidores e DLQ) e grava todas as saídas em `evidencias/` (~3 min). Os passos abaixo fazem o mesmo à mão, em terminais separados, que é o melhor jeito de gravar o vídeo.

### 1. Subir o ElasticMQ (terminal 1, deixar rodando)

```bash
docker run --rm -p 9324:9324 -p 9325:9325 softwaremill/elasticmq-native
# ou: docker compose up
```

O painel web do ElasticMQ fica em http://localhost:9325 (mostra as filas e as contagens).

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
# terminal 2
python consumidor.py
# terminal 3
python produtor.py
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
FILA=guias-com-dlq python consumidor.py      # terminal 2
FILA=guias-com-dlq python produtor.py        # terminal 3
# após ~45 s (3 tentativas), conferir a DLQ:
./scripts/ver_dlq.sh
```

A fila `guias-com-dlq` tem `RedrivePolicy` com `maxReceiveCount=3`: na terceira falha a mensagem inválida deixa de voltar para o consumidor e vai para `guias-dlq`.

### Usar o Amazon SQS real (Caminho B)

O mesmo código funciona no SQS trocando só o endereço: `SQS_ENDPOINT=aws AWS_REGION=<região> python consumidor.py`. As credenciais vêm do `aws configure`; nenhuma chave fica no código.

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

> ✏️ **Rascunho — reescrever com as suas palavras antes de entregar** (a rubrica pede as palavras do estudante, e o professor pode pedir que você explique em sala).

**1. Por que o consumidor só apaga a mensagem depois de processar? O que aconteceria se apagasse antes?**

Apagar é a forma de o consumidor dizer à fila "terminei, pode esquecer". Se ele apagasse logo que recebe e depois desse erro (exceção, queda do processo, falta de luz), a mensagem já teria sumido e a guia nunca seria gerada: o pedido se perderia sem ninguém perceber. Apagando só no fim, se algo falhar a mensagem continua na fila e volta depois do visibility timeout para nova tentativa. Foi o que vimos com a mensagem inválida: como o `delete_message` nunca é chamado para ela, ela continua reaparecendo.

**2. Com dois consumidores, como as mensagens se dividiram? A ordem foi mantida? O que a documentação do SQS diz sobre ordem nas filas padrão?**

Dividiram-se 13 para um consumidor e 7 para o outro, e nenhuma guia foi gerada pelos dois. A divisão não é exatamente igual porque cada consumidor pega um lote de até 10 mensagens por vez. A ordem não foi mantida: o PID 4318 pegou R-002, R-004, R-005…, o PID 4319 pegou R-003, R-006, R-011…, e a R-001, que foi a primeira enviada, foi uma das últimas a virar guia. A documentação do SQS diz que a fila padrão faz *best-effort ordering*: normalmente tenta entregar na ordem de envio, mas não garante. Quando a ordem importa é preciso usar uma fila FIFO (com `MessageGroupId`), que garante a ordem dentro de cada grupo, com vazão menor.

**3. A fila padrão garante entrega pelo menos uma vez, e a mesma mensagem pode chegar duas vezes. O que isso exige do consumidor? Como vocês o tornariam idempotente?**

Exige que processar a mesma mensagem duas vezes tenha o mesmo efeito que processar uma vez, ou seja, o consumidor precisa ser **idempotente**. Senão poderíamos emitir duas guias para a mesma requisição. Para isso usaríamos o `requisicaoId` como chave: antes de gerar a guia, verificar num banco (ou numa tabela tipo DynamoDB/Redis) se a guia `G-<requisicaoId>` já existe; se existir, só apaga a mensagem e segue. O ideal é uma restrição de unicidade no banco (ex.: `INSERT` com chave primária `requisicaoId`), porque assim mesmo dois consumidores ao mesmo tempo não conseguem criar a guia duplicada.

**4. Expliquem o visibility timeout com o que viram na mensagem inválida. Para que serve uma DLQ?**

Quando um consumidor recebe uma mensagem, ela não sai da fila: fica invisível para os outros consumidores por 15 s (o visibility timeout). Se nesse tempo ela for apagada, acabou. Se não, ela volta a ficar visível e é entregue de novo. Com a mensagem inválida vimos exatamente isso: ela falhava, não era apagada e reaparecia a cada 15 s, com `ApproximateReceiveCount` subindo (1, 2, 3, 4…), alternando entre os dois consumidores (PID 4319 → 4318 → 4319). Sem tratamento ela ficaria voltando para sempre, gastando processamento. A DLQ (fila de mensagens mortas) resolve isso: depois de `maxReceiveCount` tentativas (3 no nosso teste) a fila move a mensagem para a DLQ, onde ela fica guardada para alguém analisar o erro, corrigir e reprocessar, sem atrapalhar as mensagens boas.

**5. No Rota Vital, qual a diferença entre o hospital chamar a emissão de guia diretamente (síncrono) e passar por uma fila (assíncrono)? O que se ganha e o que se perde?**

No síncrono o hospital chama o serviço de guias e fica esperando a resposta: se o serviço estiver lento ou fora do ar, a requisição do hospital falha ou trava junto. Com a fila, o hospital só publica o pedido e segue; o serviço de guias consome quando puder.

- **Ganha:** desacoplamento (um pode cair sem derrubar o outro), absorção de picos (os pedidos acumulam na fila em vez de sobrecarregar o serviço), escala horizontal (é só subir mais consumidores, como vimos com dois) e novas tentativas automáticas em caso de falha.
- **Perde:** o hospital não recebe a guia na hora, só um "pedido aceito", e precisa de outro meio para saber o resultado (consulta, notificação, evento de volta). A ordem não é garantida na fila padrão, pode haver duplicatas (exigindo idempotência) e o sistema fica mais difícil de depurar e de acompanhar (é preciso monitorar fila, DLQ e consistência eventual).

---

## Roteiro do vídeo (até 3 min)

Vídeo: https://youtu.be/3goLfIz65rg · comandos usados, na ordem: [PDF do passo a passo](docs/passo-a-passo-codespaces.pdf).

1. **0:00–0:30** — terminal 1 com `docker run ... elasticmq-native` rodando; terminal 2 com `./scripts/criar_fila.sh` mostrando `VisibilityTimeout: 15`.
2. **0:30–1:15** — dois terminais com `python consumidor.py` (mostrar os PIDs); rodar `python produtor.py`; mostrar as guias divididas entre os dois PIDs e fora de ordem.
3. **1:15–2:15** — esperar e mostrar a mensagem inválida voltando a cada ~15 s, com `ApproximateReceiveCount` aumentando (de preferência alternando de consumidor).
4. **2:15–3:00** — (opcional) DLQ: após 3 tentativas a mensagem some do consumidor e aparece em `./scripts/ver_dlq.sh`; encerrar com o painel http://localhost:9325.

---

## Uso de IA

> ✏️ Revisar e completar com o que você realmente fez.

- **Ferramenta:** Claude (Anthropic).
- **Finalidade:** apoio na organização do repositório (separar a configuração em `config.py`, scripts de criação da fila e da DLQ), acréscimo de horário/PID nos logs do consumidor, redação inicial do README e rascunho das respostas, que depois reescrevi com minhas palavras.
- **Como validei:** rodei todos os passos no meu computador com o ElasticMQ em Docker; conferi que as 20 guias foram geradas, que os dois consumidores dividiram as mensagens, que a inválida voltou a cada 15 s com `ApproximateReceiveCount` aumentando e que foi para a DLQ na 3ª tentativa; comparei as respostas com a documentação da AWS (visibility timeout, filas padrão, DLQ). Os prints estão em `evidencias/`.

## Referências

- ElasticMQ: https://github.com/softwaremill/elasticmq
- Visibility timeout: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-visibility-timeout.html
- Filas padrão: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/standard-queues.html
- DLQ: https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-dead-letter-queues.html
