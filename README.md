# Atividade individual 2 — Mensageria (Rota Vital)

Infraestrutura de Software · ADS · CESAR School · 2026.2

Uma fila compatível com o Amazon SQS, **um produtor** que publica pedidos de guia de transporte do Rota Vital e **dois consumidores** que geram as guias. O objetivo é ver na prática:

1. a mensagem só sai da fila quando o consumidor **confirma** (apaga);
2. vários consumidores **dividem o trabalho**;
3. a fila padrão entrega **pelo menos uma vez**;
4. uma falha faz a mensagem **voltar depois do visibility timeout** (e, no opcional, ir para a DLQ).

**Caminho escolhido: Caminho A — ElasticMQ local em Docker** (sem conta AWS e sem cartão).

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

> Saídas resumidas; os prints completos estão em [`evidencias/`](evidencias/).

**Um consumidor** — a inválida volta a cada 15 s:

```
[09:24:13] PID 660 | guia G-R-020 | H-Recife
[09:24:13] PID 660 | falhou; volta para a fila: mensagem sem requisicaoId | ApproximateReceiveCount=1
[09:24:28] PID 660 | falhou; volta para a fila: mensagem sem requisicaoId | ApproximateReceiveCount=2
[09:24:43] PID 660 | falhou; volta para a fila: mensagem sem requisicaoId | ApproximateReceiveCount=3
[09:24:58] PID 660 | falhou; volta para a fila: mensagem sem requisicaoId | ApproximateReceiveCount=4
```

**Dois consumidores** — divisão 10 × 10, sem repetição e fora de ordem:

| Consumidor | Guias geradas |
|---|---|
| PID 733 | R-001, 003, 006, 009, 010, 011, 013, 015, 016, 020 |
| PID 734 | R-002, 004, 005, 007, 008, 012, 014, 017, 018, 019 |

A mensagem inválida foi recebida primeiro pelo PID 734 (`ApproximateReceiveCount=1`) e, 15 s depois, **pelo outro consumidor**, o PID 733 (`ApproximateReceiveCount=2`). Ou seja, a reentrega não "pertence" ao consumidor que falhou: qualquer um pode pegar.

**DLQ** — depois da 3ª falha a mensagem não voltou mais e apareceu na `guias-dlq`:

```
[09:25:37] PID 812 | falhou; ... | ApproximateReceiveCount=1
[09:25:52] PID 812 | falhou; ... | ApproximateReceiveCount=2
[09:26:07] PID 812 | falhou; ... | ApproximateReceiveCount=3
$ ./scripts/ver_dlq.sh  ->  ApproximateNumberOfMessages: 1, Body: {"hospital": "H-Recife"}
```

> ⚠️ Os PIDs e horários acima são de uma execução de teste. Substituir pelos da sua execução com o ElasticMQ.

---

## Respostas

> ✏️ **Rascunho — reescrever com as suas palavras antes de entregar** (a rubrica pede as palavras do estudante, e o professor pode pedir que você explique em sala).

**1. Por que o consumidor só apaga a mensagem depois de processar? O que aconteceria se apagasse antes?**

Apagar é a forma de o consumidor dizer à fila "terminei, pode esquecer". Se ele apagasse logo que recebe e depois desse erro (exceção, queda do processo, falta de luz), a mensagem já teria sumido e a guia nunca seria gerada: o pedido se perderia sem ninguém perceber. Apagando só no fim, se algo falhar a mensagem continua na fila e volta depois do visibility timeout para nova tentativa. Foi o que vimos com a mensagem inválida: como o `delete_message` nunca é chamado para ela, ela continua reaparecendo.

**2. Com dois consumidores, como as mensagens se dividiram? A ordem foi mantida? O que a documentação do SQS diz sobre ordem nas filas padrão?**

Dividiram-se mais ou menos meio a meio (10 para cada no nosso teste), e nenhuma guia foi gerada pelos dois. Mas a ordem não foi mantida: um consumidor pegou R-001, R-003, R-006…, o outro R-002, R-004, R-005…, e no geral as guias saíram intercaladas. A documentação do SQS diz que a fila padrão faz *best-effort ordering*: normalmente tenta entregar na ordem de envio, mas não garante. Quando a ordem importa é preciso usar uma fila FIFO (com `MessageGroupId`), que garante a ordem dentro de cada grupo, com vazão menor.

**3. A fila padrão garante entrega pelo menos uma vez, e a mesma mensagem pode chegar duas vezes. O que isso exige do consumidor? Como vocês o tornariam idempotente?**

Exige que processar a mesma mensagem duas vezes tenha o mesmo efeito que processar uma vez, ou seja, o consumidor precisa ser **idempotente**. Senão poderíamos emitir duas guias para a mesma requisição. Para isso usaríamos o `requisicaoId` como chave: antes de gerar a guia, verificar num banco (ou numa tabela tipo DynamoDB/Redis) se a guia `G-<requisicaoId>` já existe; se existir, só apaga a mensagem e segue. O ideal é uma restrição de unicidade no banco (ex.: `INSERT` com chave primária `requisicaoId`), porque assim mesmo dois consumidores ao mesmo tempo não conseguem criar a guia duplicada.

**4. Expliquem o visibility timeout com o que viram na mensagem inválida. Para que serve uma DLQ?**

Quando um consumidor recebe uma mensagem, ela não sai da fila: fica invisível para os outros consumidores por 15 s (o visibility timeout). Se nesse tempo ela for apagada, acabou. Se não, ela volta a ficar visível e é entregue de novo. Com a mensagem inválida vimos exatamente isso: ela falhava, não era apagada e reaparecia a cada 15 s, com `ApproximateReceiveCount` subindo (1, 2, 3, 4…), às vezes em outro consumidor. Sem tratamento ela ficaria voltando para sempre, gastando processamento. A DLQ (fila de mensagens mortas) resolve isso: depois de `maxReceiveCount` tentativas (3 no nosso teste) a fila move a mensagem para a DLQ, onde ela fica guardada para alguém analisar o erro, corrigir e reprocessar, sem atrapalhar as mensagens boas.

**5. No Rota Vital, qual a diferença entre o hospital chamar a emissão de guia diretamente (síncrono) e passar por uma fila (assíncrono)? O que se ganha e o que se perde?**

No síncrono o hospital chama o serviço de guias e fica esperando a resposta: se o serviço estiver lento ou fora do ar, a requisição do hospital falha ou trava junto. Com a fila, o hospital só publica o pedido e segue; o serviço de guias consome quando puder.

- **Ganha:** desacoplamento (um pode cair sem derrubar o outro), absorção de picos (os pedidos acumulam na fila em vez de sobrecarregar o serviço), escala horizontal (é só subir mais consumidores, como vimos com dois) e novas tentativas automáticas em caso de falha.
- **Perde:** o hospital não recebe a guia na hora, só um "pedido aceito", e precisa de outro meio para saber o resultado (consulta, notificação, evento de volta). A ordem não é garantida na fila padrão, pode haver duplicatas (exigindo idempotência) e o sistema fica mais difícil de depurar e de acompanhar (é preciso monitorar fila, DLQ e consistência eventual).

---

## Roteiro do vídeo (até 3 min)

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
