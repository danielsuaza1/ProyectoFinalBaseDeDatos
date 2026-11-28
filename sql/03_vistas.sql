-- =============================================================================
-- 03_vistas.sql  —  Ejecutar como app_owner
--
-- * academico.v_oferta_grupos: oferta con cupos calculados (la usan estudiantes,
--   docentes y registro). Los cupos NO se guardan: se calculan, así una
--   cancelación libera el cupo automáticamente (RN-16).
-- * schema reportes: vistas de resumen para BI. Las vistas se ejecutan con los
--   permisos de su dueño (app_owner), por eso rol_bi NO necesita acceso a las
--   tablas base: solo ve la información ya resumida.
-- =============================================================================
\set ON_ERROR_STOP on
SET client_min_messages = warning;

BEGIN;

-- -----------------------------------------------------------------------------
-- Oferta de grupos con cupos (base para las demás)
-- -----------------------------------------------------------------------------
CREATE VIEW academico.v_oferta_grupos AS
SELECT g.grupo_id,
       p.codigo                                   AS periodo,
       p.es_vigente,
       a.codigo                                   AS asignatura_codigo,
       a.nombre                                   AS asignatura,
       a.creditos,
       g.numero                                   AS grupo,
       g.estado,
       d.nombres || ' ' || d.apellidos            AS docente,
       g.capacidad,
       count(m.matricula_id) FILTER (WHERE m.estado = 'MATRICULADA')               AS inscritos,
       g.capacidad - count(m.matricula_id) FILTER (WHERE m.estado = 'MATRICULADA') AS cupos_disponibles
FROM academico.grupo g
JOIN academico.asignatura a        ON a.asignatura_id = g.asignatura_id
JOIN academico.periodo_academico p ON p.periodo_id    = g.periodo_id
LEFT JOIN docentes.docente d       ON d.docente_id    = g.docente_id
LEFT JOIN matricula.matricula m    ON m.grupo_id      = g.grupo_id
GROUP BY g.grupo_id, p.periodo_id, a.asignatura_id, d.docente_id;

COMMENT ON VIEW academico.v_oferta_grupos IS 'Grupos con docente, inscritos y cupos disponibles (calculados).';

-- -----------------------------------------------------------------------------
-- R1. Oferta académica por período
-- -----------------------------------------------------------------------------
CREATE VIEW reportes.v_oferta_academica AS
SELECT periodo,
       asignatura_codigo,
       asignatura,
       creditos,
       grupo,
       estado,
       COALESCE(docente, '(sin docente)')               AS docente,
       capacidad,
       inscritos,
       cupos_disponibles,
       round(100.0 * inscritos / capacidad, 1)           AS porcentaje_ocupacion,
       (cupos_disponibles = 0)                           AS grupo_lleno
FROM academico.v_oferta_grupos;

COMMENT ON VIEW reportes.v_oferta_academica IS 'Oferta de grupos por período con ocupación y cupos.';

-- -----------------------------------------------------------------------------
-- R2. Estado de matrícula de cada estudiante por período
--     (incluye a todos los estudiantes en el período vigente, aunque no tengan actividad)
-- -----------------------------------------------------------------------------
CREATE VIEW reportes.v_estado_matricula_estudiante AS
WITH actividad AS (
    SELECT e.estudiante_id, p.periodo_id
    FROM estudiantes.estudiante e
    CROSS JOIN academico.periodo_academico p
    WHERE p.es_vigente
       OR EXISTS (SELECT 1 FROM matricula.disponibilidad d
                  WHERE d.estudiante_id = e.estudiante_id AND d.periodo_id = p.periodo_id)
)
SELECT p.codigo                                          AS periodo,
       e.codigo                                          AS codigo_estudiante,
       e.nombres || ' ' || e.apellidos                   AS estudiante,
       pr.nombre                                         AS programa,
       e.estado                                          AS estado_estudiante,
       (SELECT count(*) FROM matricula.disponibilidad d
         WHERE d.estudiante_id = ac.estudiante_id AND d.periodo_id = ac.periodo_id) AS asignaturas_disponibilizadas,
       count(m.matricula_id) FILTER (WHERE m.estado = 'MATRICULADA')                AS asignaturas_matriculadas,
       count(m.matricula_id) FILTER (WHERE m.estado = 'CANCELADA')                  AS asignaturas_canceladas,
       COALESCE(sum(a.creditos) FILTER (WHERE m.estado = 'MATRICULADA'), 0)         AS creditos_matriculados,
       e.max_creditos,
       CASE
           WHEN count(m.matricula_id) FILTER (WHERE m.estado = 'MATRICULADA') > 0 THEN 'MATRICULADO'
           WHEN count(m.matricula_id) FILTER (WHERE m.estado = 'CANCELADA')   > 0 THEN 'SOLO CANCELACIONES'
           WHEN EXISTS (SELECT 1 FROM matricula.disponibilidad d
                         WHERE d.estudiante_id = ac.estudiante_id AND d.periodo_id = ac.periodo_id)
                THEN 'DISPONIBILIZÓ SIN MATRICULAR'
           ELSE 'SIN ACTIVIDAD'
       END                                               AS estado_matricula
FROM actividad ac
JOIN estudiantes.estudiante e      ON e.estudiante_id = ac.estudiante_id
JOIN academico.plan_estudio pe     ON pe.plan_id      = e.plan_id
JOIN academico.programa pr         ON pr.programa_id  = pe.programa_id
JOIN academico.periodo_academico p ON p.periodo_id    = ac.periodo_id
LEFT JOIN matricula.matricula m    ON m.estudiante_id = ac.estudiante_id AND m.periodo_id = ac.periodo_id
LEFT JOIN academico.asignatura a   ON a.asignatura_id = m.asignatura_id
GROUP BY ac.estudiante_id, ac.periodo_id, p.periodo_id, e.estudiante_id, pr.programa_id;

COMMENT ON VIEW reportes.v_estado_matricula_estudiante IS 'Resumen por estudiante y período: disponibilizadas, matriculadas, canceladas y créditos.';

-- -----------------------------------------------------------------------------
-- R3. Resumen general del período (vista global para quien no conoce la BD)
-- -----------------------------------------------------------------------------
CREATE VIEW reportes.v_resumen_periodo AS
SELECT p.codigo                                                          AS periodo,
       p.es_vigente,
       count(DISTINCT o.grupo_id)                                         AS grupos_totales,
       count(DISTINCT o.grupo_id) FILTER (WHERE o.estado = 'OFERTADO')    AS grupos_ofertados,
       count(DISTINCT o.grupo_id) FILTER (WHERE o.docente IS NULL)        AS grupos_sin_docente,
       count(DISTINCT o.grupo_id) FILTER (WHERE o.cupos_disponibles = 0)  AS grupos_llenos,
       COALESCE((SELECT sum(capacidad) FROM academico.grupo g WHERE g.periodo_id = p.periodo_id), 0) AS cupos_totales,
       (SELECT count(*) FROM matricula.matricula m
         WHERE m.periodo_id = p.periodo_id AND m.estado = 'MATRICULADA')  AS matriculas_activas,
       (SELECT count(*) FROM matricula.matricula m
         WHERE m.periodo_id = p.periodo_id AND m.estado = 'CANCELADA')    AS cancelaciones,
       (SELECT count(DISTINCT m.estudiante_id) FROM matricula.matricula m
         WHERE m.periodo_id = p.periodo_id AND m.estado = 'MATRICULADA')  AS estudiantes_matriculados,
       (SELECT count(DISTINCT g.docente_id) FROM academico.grupo g
         WHERE g.periodo_id = p.periodo_id)                               AS docentes_con_grupo,
       (SELECT round(100.0 * count(*) FILTER (WHERE m.estado = 'CANCELADA') / NULLIF(count(*), 0), 1)
          FROM matricula.matricula m WHERE m.periodo_id = p.periodo_id)   AS tasa_cancelacion_pct
FROM academico.periodo_academico p
LEFT JOIN academico.v_oferta_grupos o ON o.periodo = p.codigo
GROUP BY p.periodo_id
ORDER BY p.codigo;

COMMENT ON VIEW reportes.v_resumen_periodo IS 'Indicadores globales por período: grupos, cupos, matrículas, cancelaciones.';

-- -----------------------------------------------------------------------------
-- R4. Carga académica de los docentes
-- -----------------------------------------------------------------------------
CREATE VIEW reportes.v_carga_docente AS
SELECT p.codigo                                     AS periodo,
       d.nombres || ' ' || d.apellidos              AS docente,
       d.tipo_vinculacion,
       count(g.grupo_id)                            AS grupos_asignados,
       d.max_grupos_periodo,
       string_agg(a.codigo || '-G' || g.numero, ', ' ORDER BY a.codigo) AS grupos,
       COALESCE(sum((SELECT count(*) FROM matricula.matricula m
                      WHERE m.grupo_id = g.grupo_id AND m.estado = 'MATRICULADA')), 0) AS estudiantes_a_cargo
FROM academico.grupo g
JOIN docentes.docente d            ON d.docente_id    = g.docente_id
JOIN academico.asignatura a        ON a.asignatura_id = g.asignatura_id
JOIN academico.periodo_academico p ON p.periodo_id    = g.periodo_id
GROUP BY p.periodo_id, d.docente_id
ORDER BY p.codigo, docente;

COMMENT ON VIEW reportes.v_carga_docente IS 'Grupos y estudiantes a cargo de cada docente por período.';

-- -----------------------------------------------------------------------------
-- R5. Rendimiento por asignatura y docente
-- -----------------------------------------------------------------------------
CREATE VIEW reportes.v_rendimiento_asignatura_docente AS
SELECT p.codigo                                       AS periodo,
       a.codigo                                       AS asignatura_codigo,
       a.nombre                                       AS asignatura,
       g.numero                                       AS grupo,
       d.nombres || ' ' || d.apellidos                AS docente,
       count(m.nota)                                  AS estudiantes_calificados,
       round(avg(m.nota), 2)                          AS promedio,
       count(*) FILTER (WHERE m.nota >= 3.0)          AS aprobados,
       count(*) FILTER (WHERE m.nota <  3.0)          AS reprobados,
       round(100.0 * count(*) FILTER (WHERE m.nota >= 3.0) / NULLIF(count(m.nota), 0), 1) AS porcentaje_aprobacion
FROM matricula.matricula m
JOIN academico.grupo g             ON g.grupo_id      = m.grupo_id
JOIN academico.asignatura a        ON a.asignatura_id = g.asignatura_id
JOIN academico.periodo_academico p ON p.periodo_id    = g.periodo_id
LEFT JOIN docentes.docente d       ON d.docente_id    = g.docente_id
WHERE m.estado = 'MATRICULADA' AND m.nota IS NOT NULL
GROUP BY p.periodo_id, a.asignatura_id, g.grupo_id, d.docente_id
ORDER BY p.codigo, a.codigo, g.numero;

COMMENT ON VIEW reportes.v_rendimiento_asignatura_docente IS 'Promedio y aprobación por grupo (asignatura y docente).';

-- -----------------------------------------------------------------------------
-- R6. Cancelaciones por asignatura
-- -----------------------------------------------------------------------------
CREATE VIEW reportes.v_cancelaciones_asignatura AS
SELECT p.codigo                                           AS periodo,
       a.codigo                                           AS asignatura_codigo,
       a.nombre                                           AS asignatura,
       count(*)                                           AS matriculas_totales,
       count(*) FILTER (WHERE m.estado = 'CANCELADA')     AS canceladas,
       round(100.0 * count(*) FILTER (WHERE m.estado = 'CANCELADA') / count(*), 1) AS porcentaje_cancelacion
FROM matricula.matricula m
JOIN academico.asignatura a        ON a.asignatura_id = m.asignatura_id
JOIN academico.periodo_academico p ON p.periodo_id    = m.periodo_id
GROUP BY p.periodo_id, a.asignatura_id
ORDER BY p.codigo, porcentaje_cancelacion DESC, a.codigo;

COMMENT ON VIEW reportes.v_cancelaciones_asignatura IS 'Cantidad y porcentaje de cancelaciones por asignatura y período.';

COMMIT;

\echo '>> 03 listo: vistas creadas.'
