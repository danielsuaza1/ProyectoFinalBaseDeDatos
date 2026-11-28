#!/usr/bin/env bash
# =============================================================================
# Crea la base matricula_utp desde cero y corre las pruebas.
# Uso:
#   ./ejecutar_todo.sh                  (superusuario "postgres")
#   SUPERUSUARIO=miusuario ./ejecutar_todo.sh
# Variables opcionales: PGHOST (default localhost), PGPORT (default 5432)
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")"

SUPERUSUARIO="${SUPERUSUARIO:-postgres}"
export PGHOST="${PGHOST:-localhost}"
export PGPORT="${PGPORT:-5432}"

echo "== 00: configuración inicial con el superusuario '$SUPERUSUARIO' =="
psql -X -q -v ON_ERROR_STOP=1 -U "$SUPERUSUARIO" -d postgres -f sql/00_setup_superusuario.sql

export PGPASSWORD='OwnerUTP2026'   # contraseña de prueba de app_owner (ver sql/00)
for f in 01_tablas 02_funciones_triggers 03_vistas 04_permisos 05_datos_prueba; do
  echo "== $f (como app_owner) =="
  psql -X -q -v ON_ERROR_STOP=1 -U app_owner -d matricula_utp -o /dev/null -f "sql/$f.sql"
done

echo "== 06: casos de prueba =="
psql -X -q -v ON_ERROR_STOP=1 -U app_owner -d matricula_utp -f sql/06_casos_prueba.sql
