#!/usr/bin/env bash
# Roda a demonstração completa e grava as saídas em evidencias/:
#   1) sobe o ElasticMQ (Docker) e cria as filas
#   2) um consumidor + produtor  -> inválida voltando a cada 15 s
#   3) dois consumidores + produtor -> divisão do trabalho
#   4) DLQ (opcional)            -> inválida vai para guias-dlq após 3 tentativas
# Uso: ./scripts/demo.sh            (a partir da raiz do repositório)
#      SKIP_DOCKER=1 ./scripts/demo.sh   (se o ElasticMQ já estiver rodando)
set -euo pipefail
cd "$(dirname "$0")/.."

export AWS_ACCESS_KEY_ID=x AWS_SECRET_ACCESS_KEY=x AWS_DEFAULT_REGION=us-east-1
export PYTHONUNBUFFERED=1
EP=${SQS_ENDPOINT:-http://localhost:9324}
PY=${PYTHON:-python3}
command -v "$PY" >/dev/null || PY=python
EV=evidencias
mkdir -p "$EV"

titulo() { echo; echo "================ $* ================"; }
# roda um comando em segundo plano e o encerra depois de N segundos (portátil: Linux, macOS, Git Bash)
por() { local n=$1; shift; "$@" & local pid=$!; sleep "$n"; kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null || true; }
url() { aws sqs get-queue-url --queue-name "$1" --endpoint-url "$EP" --query QueueUrl --output text; }

# ---------- 0. ElasticMQ ----------
if [ "${SKIP_DOCKER:-0}" != "1" ]; then
  titulo "Subindo o ElasticMQ"
  docker rm -f elasticmq >/dev/null 2>&1 || true
  docker run -d --name elasticmq -p 9324:9324 -p 9325:9325 softwaremill/elasticmq-native
  for _ in $(seq 1 30); do
    aws sqs list-queues --endpoint-url "$EP" >/dev/null 2>&1 && break
    sleep 1
  done
  docker ps --filter name=elasticmq | tee "$EV/00-elasticmq-no-ar.txt"
fi

# ---------- 1. Filas ----------
titulo "Criando as filas"
# começa do zero: apaga as filas de execuções anteriores, se existirem
for f in guias guias-com-dlq guias-dlq; do
  u=$(url "$f" 2>/dev/null) && aws sqs delete-queue --queue-url "$u" --endpoint-url "$EP" || true
done
sleep 1
{
  echo "\$ ./scripts/criar_fila.sh"; ./scripts/criar_fila.sh
  echo; echo "\$ ./scripts/criar_fila_com_dlq.sh"; ./scripts/criar_fila_com_dlq.sh
} 2>&1 | tee "$EV/01-filas-criadas.txt"

# ---------- 2. Um consumidor ----------
titulo "Cenário 1: um consumidor (50 s)"
por 50 "$PY" consumidor.py > "$EV/02-um-consumidor.txt" 2>&1 &
sleep 2
"$PY" produtor.py | tee "$EV/02-produtor.txt"
wait || true
cat "$EV/02-um-consumidor.txt"

# ---------- 3. Dois consumidores ----------
aws sqs purge-queue --queue-url "$(url guias)" --endpoint-url "$EP"
sleep 2
titulo "Cenário 2: dois consumidores (35 s)"
por 35 "$PY" consumidor.py > "$EV/03-consumidor-A.txt" 2>&1 &
por 35 "$PY" consumidor.py > "$EV/03-consumidor-B.txt" 2>&1 &
sleep 2
"$PY" produtor.py > /dev/null
wait || true
{
  for f in A B; do
    arq="$EV/03-consumidor-$f.txt"
    echo "--- consumidor $f: $(grep -c 'guia G-' "$arq") guias ---"
    cat "$arq"
  done
} | tee "$EV/03-dois-consumidores-resumo.txt"

# ---------- 4. DLQ ----------
titulo "Opcional: DLQ (maxReceiveCount=3, ~50 s)"
FILA=guias-com-dlq por 50 "$PY" consumidor.py > "$EV/04-dlq-consumidor.txt" 2>&1 &
sleep 2
FILA=guias-com-dlq "$PY" produtor.py > /dev/null
wait || true
{
  grep -E "ouvindo|falhou" "$EV/04-dlq-consumidor.txt"
  echo; echo "\$ ./scripts/ver_dlq.sh"; ./scripts/ver_dlq.sh
} 2>&1 | tee "$EV/04-dlq.txt"

titulo "Pronto"
echo "Saídas gravadas em $EV/. O ElasticMQ continua rodando (painel: http://localhost:9325)."
echo "Para parar: docker rm -f elasticmq"
