-- =============================================================================
-- 00_setup_superusuario.sql
-- ÚNICO script que se ejecuta con el superusuario (postgres o el equivalente).
-- Solo crea: la base de datos, los roles/usuarios y los schemas.
-- Todo lo demás (tablas, triggers, vistas, datos) lo hace el rol app_owner.
--
-- Ejecutar (cambiar "postgres" por su superusuario si es distinto):
--   psql -U postgres -d postgres -f sql/00_setup_superusuario.sql
--
-- ¡OJO! Borra y vuelve a crear la base matricula_utp desde cero.
-- Las contraseñas son SOLO de prueba para el entorno local del proyecto.
-- =============================================================================
\set ON_ERROR_STOP on
SET client_min_messages = warning;

-- 1. Limpieza (permite re-ejecutar el script las veces que se necesite) -------
DROP DATABASE IF EXISTS matricula_utp WITH (FORCE);

DROP ROLE IF EXISTS usr_registro;
DROP ROLE IF EXISTS usr_docente;
DROP ROLE IF EXISTS usr_estudiante;
DROP ROLE IF EXISTS usr_bi;
DROP ROLE IF EXISTS rol_registro;
DROP ROLE IF EXISTS rol_docente;
DROP ROLE IF EXISTS rol_estudiante;
DROP ROLE IF EXISTS rol_bi;
DROP ROLE IF EXISTS app_owner;

-- 2. Roles ---------------------------------------------------------------------
-- Dueño de la aplicación: crea y es dueño de todos los objetos.
-- NO es superusuario, no crea bases de datos ni roles.
CREATE ROLE app_owner LOGIN PASSWORD 'OwnerUTP2026'
    NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION;

-- Roles de grupo (NOLOGIN): agrupan permisos por responsabilidad.
CREATE ROLE rol_registro   NOLOGIN;  -- Oficina de admisiones y registro académico
CREATE ROLE rol_docente    NOLOGIN;  -- Docentes: consultan sus grupos y califican
CREATE ROLE rol_estudiante NOLOGIN;  -- Estudiantes: disponibilizan, matriculan y cancelan
CREATE ROLE rol_bi         NOLOGIN;  -- Inteligencia de negocio: solo lee reportes

-- Usuarios (LOGIN) que heredan los permisos de su rol de grupo.
CREATE ROLE usr_registro   LOGIN PASSWORD 'RegistroUTP2026'   IN ROLE rol_registro;
CREATE ROLE usr_docente    LOGIN PASSWORD 'DocenteUTP2026'    IN ROLE rol_docente;
CREATE ROLE usr_estudiante LOGIN PASSWORD 'EstudianteUTP2026' IN ROLE rol_estudiante;
CREATE ROLE usr_bi         LOGIN PASSWORD 'BiUTP2026'         IN ROLE rol_bi;

-- 3. Base de datos -------------------------------------------------------------
CREATE DATABASE matricula_utp
    OWNER app_owner
    ENCODING 'UTF8'
    TEMPLATE template0;

\connect matricula_utp
SET client_min_messages = warning;

-- Nadie entra a la base "por defecto": solo los roles autorizados.
REVOKE ALL ON DATABASE matricula_utp FROM PUBLIC;
GRANT CONNECT ON DATABASE matricula_utp
    TO rol_registro, rol_docente, rol_estudiante, rol_bi;

-- El schema public no se usa: se le quitan todos los permisos.
REVOKE ALL ON SCHEMA public FROM PUBLIC;

-- 4. Schemas (todos pertenecen a app_owner) -------------------------------------
CREATE SCHEMA academico   AUTHORIZATION app_owner;  -- programas, planes, asignaturas, períodos, grupos
CREATE SCHEMA docentes    AUTHORIZATION app_owner;  -- docentes y las asignaturas que pueden dictar
CREATE SCHEMA estudiantes AUTHORIZATION app_owner;  -- estudiantes e historial académico
CREATE SCHEMA matricula   AUTHORIZATION app_owner;  -- disponibilidad, matrícula, auditoría
CREATE SCHEMA reportes    AUTHORIZATION app_owner;  -- solo vistas de resumen (BI)

-- 5. search_path por usuario (comodidad al consultar) ---------------------------
ALTER ROLE app_owner      IN DATABASE matricula_utp SET search_path = academico, docentes, estudiantes, matricula, reportes;
ALTER ROLE usr_registro   IN DATABASE matricula_utp SET search_path = academico, docentes, estudiantes, matricula;
ALTER ROLE usr_docente    IN DATABASE matricula_utp SET search_path = academico, matricula;
ALTER ROLE usr_estudiante IN DATABASE matricula_utp SET search_path = academico, matricula;
ALTER ROLE usr_bi         IN DATABASE matricula_utp SET search_path = reportes;

\echo '>> 00 listo: base matricula_utp, roles y schemas creados.'
