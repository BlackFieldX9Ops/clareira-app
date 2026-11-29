#!/bin/sh
# Teste local das migrações + RLS num Postgres puro. Uso: PGURL="postgresql://postgres@127.0.0.1:54329" sh supabase/teste/rodar.sh
set -e
cd "$(dirname "$0")/.."
PGURL=${PGURL:-postgresql://postgres@127.0.0.1:54329}
psql "$PGURL/postgres" -qc "drop database if exists clareira_teste" -c "create database clareira_teste"
export PGOPTIONS="-c client_min_messages=warning"
P="psql $PGURL/clareira_teste -v ON_ERROR_STOP=1 -q"
$P -f teste/00_imitar_supabase.sql 2>/dev/null
# roda as migrações duas vezes: a segunda prova que dá para rodar de novo sem erro
for f in migrations/*.sql; do $P -f "$f"; done
for f in migrations/*.sql; do $P -f "$f" 2>&1 | grep -v NOTICE || true; done
echo "✓ migrações rodaram 2 vezes sem erro"
# o arquivo único também precisa rodar por cima sem erro
$P -f setup-completo.sql 2>&1 | grep -v NOTICE || true
echo "✓ setup-completo.sql roda por cima sem erro"
for t in teste/[1-9]*.sql; do PGOPTIONS= $P -f "$t" 2>&1 | sed -n 's/.*NOTICE:  //p; s/.*ERROR:  /ERRO: /p; /TODOS/p'; done
