-- =============================================================================
-- Genera docs/diccionario_datos.md a partir del catálogo de PostgreSQL
-- (columnas, tipos, restricciones y los COMMENT definidos en 01_tablas.sql).
--
--   psql -U app_owner -d matricula_utp -At -f scripts/generar_diccionario.sql -o docs/diccionario_datos.md
-- =============================================================================
SET search_path = pg_catalog;  -- para que las referencias salgan como esquema.tabla

WITH tablas AS (
    SELECT c.oid, n.nspname AS esquema, c.relname AS tabla,
           obj_description(c.oid, 'pg_class') AS descripcion,
           array_position(ARRAY['academico','docentes','estudiantes','matricula'], n.nspname) AS orden_esquema
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE c.relkind = 'r'
      AND n.nspname IN ('academico', 'docentes', 'estudiantes', 'matricula')
),
columnas AS (
    SELECT t.oid,
           string_agg(
               format('| `%s` | %s | %s | %s | %s |',
                      a.attname,
                      format_type(a.atttypid, a.atttypmod),
                      CASE WHEN a.attnotnull THEN 'No' ELSE 'Sí' END,
                      CASE
                          WHEN a.attidentity <> '' THEN 'identidad (autoincremental)'
                          WHEN a.attgenerated <> '' THEN 'calculada: `' || pg_get_expr(d.adbin, d.adrelid) || '`'
                          ELSE COALESCE('`' || pg_get_expr(d.adbin, d.adrelid) || '`', '')
                      END,
                      COALESCE(col_description(t.oid, a.attnum),
                               (SELECT string_agg(
                                         CASE co.contype
                                             WHEN 'p' THEN 'Llave primaria.'
                                             ELSE 'Referencia a `' || co.confrelid::regclass::text || '`.'
                                         END, ' ' ORDER BY co.contype DESC)
                                FROM pg_constraint co
                                WHERE co.conrelid = t.oid
                                  AND co.contype IN ('p', 'f')
                                  AND a.attnum = ANY (co.conkey)),
                               '')),
               E'\n' ORDER BY a.attnum) AS filas
    FROM tablas t
    JOIN pg_attribute a ON a.attrelid = t.oid AND a.attnum > 0 AND NOT a.attisdropped
    LEFT JOIN pg_attrdef d ON d.adrelid = t.oid AND d.adnum = a.attnum
    GROUP BY t.oid
),
restricciones AS (
    SELECT t.oid,
           string_agg(
               format('| `%s` | %s | `%s` |',
                      co.conname,
                      CASE co.contype WHEN 'p' THEN 'Llave primaria' WHEN 'f' THEN 'Llave foránea'
                                      WHEN 'u' THEN 'Única' WHEN 'c' THEN 'Check' ELSE co.contype::text END,
                      replace(pg_get_constraintdef(co.oid), '|', '\|')),
               E'\n' ORDER BY CASE co.contype WHEN 'p' THEN 1 WHEN 'f' THEN 2 WHEN 'u' THEN 3 ELSE 4 END, co.conname) AS filas
    FROM tablas t
    JOIN pg_constraint co ON co.conrelid = t.oid
    GROUP BY t.oid
),
indices_parciales AS (
    SELECT t.oid,
           string_agg(format('| `%s` | `%s` |', i.indexname, i.indexdef), E'\n' ORDER BY i.indexname) AS filas
    FROM tablas t
    JOIN pg_indexes i ON i.schemaname = t.esquema AND i.tablename = t.tabla
    WHERE i.indexname NOT IN (SELECT conname FROM pg_constraint WHERE conrelid = t.oid)
    GROUP BY t.oid
)
SELECT E'# Diccionario de datos – matricula_utp\n\n'
    || E'> Generado automáticamente desde el catálogo de PostgreSQL con `scripts/generar_diccionario.sql`.\n'
    || E'> Convenciones: `pk_` llave primaria, `fk_` llave foránea, `uq_` única, `chk_` check.\n\n'
    || string_agg(
         format(E'## `%s.%s`\n\n%s\n\n| Columna | Tipo | ¿Nulo? | Valor por defecto | Descripción |\n|---|---|---|---|---|\n%s\n\n**Restricciones**\n\n| Nombre | Tipo | Definición |\n|---|---|---|\n%s\n%s',
                t.esquema, t.tabla,
                COALESCE(t.descripcion, ''),
                c.filas,
                COALESCE(r.filas, ''),
                COALESCE(E'\n**Índices adicionales**\n\n| Nombre | Definición |\n|---|---|\n' || ip.filas || E'\n', '')),
         E'\n' ORDER BY t.orden_esquema, t.tabla)
FROM tablas t
JOIN columnas c ON c.oid = t.oid
LEFT JOIN restricciones r ON r.oid = t.oid
LEFT JOIN indices_parciales ip ON ip.oid = t.oid;
