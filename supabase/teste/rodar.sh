#!/bin/sh
# Teste local das migrações + RLS num Postgres puro. Uso: PGURL="postgresql://postgres@127.0.0.1:54329" sh supabase/teste/rodar.sh
set -e
cd "$(dirname "$0")/.."
PGURL=${PGURL:-postgresql://postgres@127.0.0.1:54329}
psql "$PGURL/postgres" -qc "drop database if exists clareira_teste" -c "create database clareira_teste"
P="psql $PGURL/clareira_teste -v ON_ERROR_STOP=1 -q"
$P -f teste/00_imitar_supabase.sql 2>/dev/null
for f in migrations/*.sql; do $P -f "$f"; done
$P -f teste/10_testar_rls.sql 2>&1 | sed -n 's/.*NOTICE:  //p; s/.*ERROR:  /ERRO: /p; /TODOS/p'
