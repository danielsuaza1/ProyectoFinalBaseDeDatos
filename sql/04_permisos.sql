-- =============================================================================
-- 04_permisos.sql  —  Ejecutar como app_owner
--
-- Principio de mínimo privilegio: cada rol recibe solo lo que necesita.
--
--   rol_registro   : administra catálogo, grupos, docentes y estudiantes.
--                    Ve matrículas pero NO las modifica.
--   rol_docente    : consulta sus grupos y califica (solo por función).
--                    Ve código y nombre de estudiantes, NO su email ni documento.
--   rol_estudiante : consulta oferta y catálogo; disponibiliza, matricula y
--                    cancela SOLO mediante funciones (sin INSERT/UPDATE directo).
--   rol_bi         : SOLO lee las vistas del schema reportes.
-- =============================================================================
\set ON_ERROR_STOP on
SET client_min_messages = warning;

BEGIN;

-- Por seguridad: nadie ejecuta funciones salvo que se le conceda explícitamente.
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA academico, docentes, estudiantes, matricula, reportes FROM PUBLIC;

-- -----------------------------------------------------------------------------
-- rol_registro
-- -----------------------------------------------------------------------------
GRANT USAGE ON SCHEMA academico, docentes, estudiantes, matricula TO rol_registro;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA academico TO rol_registro;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA docentes  TO rol_registro;
GRANT SELECT, INSERT, UPDATE         ON estudiantes.estudiante          TO rol_registro;
GRANT SELECT                         ON estudiantes.historial_academico TO rol_registro;
GRANT SELECT                         ON ALL TABLES IN SCHEMA matricula  TO rol_registro;
GRANT EXECUTE ON FUNCTION matricula.fn_asignaturas_disponibilizables(integer) TO rol_registro;

-- -----------------------------------------------------------------------------
-- rol_docente
-- -----------------------------------------------------------------------------
GRANT USAGE ON SCHEMA academico, docentes, estudiantes, matricula TO rol_docente;
GRANT SELECT ON academico.asignatura, academico.periodo_academico,
                academico.grupo, academico.v_oferta_grupos            TO rol_docente;
GRANT SELECT ON docentes.docente                                      TO rol_docente;
-- Permiso a nivel de COLUMNA: solo datos necesarios para calificar.
GRANT SELECT (estudiante_id, codigo, nombres, apellidos) ON estudiantes.estudiante TO rol_docente;
GRANT SELECT ON matricula.matricula                                   TO rol_docente;
GRANT EXECUTE ON FUNCTION matricula.fn_calificar(integer, numeric)    TO rol_docente;

-- -----------------------------------------------------------------------------
-- rol_estudiante
-- -----------------------------------------------------------------------------
GRANT USAGE ON SCHEMA academico, matricula TO rol_estudiante;
GRANT SELECT ON academico.programa, academico.plan_estudio, academico.asignatura,
                academico.plan_asignatura, academico.prerrequisito,
                academico.periodo_academico, academico.v_oferta_grupos  TO rol_estudiante;
GRANT EXECUTE ON FUNCTION matricula.fn_asignaturas_disponibilizables(integer) TO rol_estudiante;
GRANT EXECUTE ON FUNCTION matricula.fn_disponibilizar(integer, integer)       TO rol_estudiante;
GRANT EXECUTE ON FUNCTION matricula.fn_matricular(integer, integer)           TO rol_estudiante;
GRANT EXECUTE ON FUNCTION matricula.fn_cancelar(integer)                      TO rol_estudiante;

-- -----------------------------------------------------------------------------
-- rol_bi
-- -----------------------------------------------------------------------------
GRANT USAGE  ON SCHEMA reportes                TO rol_bi;
GRANT SELECT ON ALL TABLES IN SCHEMA reportes  TO rol_bi;
-- Las vistas que se creen en el futuro en reportes también serán visibles para BI.
ALTER DEFAULT PRIVILEGES IN SCHEMA reportes GRANT SELECT ON TABLES TO rol_bi;

COMMIT;

\echo '>> 04 listo: permisos asignados.'
