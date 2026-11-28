-- =============================================================================
-- 02_funciones_triggers.sql  —  Ejecutar como app_owner
--
-- Implementa las reglas de negocio (RN-xx, ver docs/documentacion_tecnica.md):
--   * Funciones auxiliares de consulta.
--   * Triggers que validan cada operación (aunque se haga un INSERT/UPDATE directo).
--   * Funciones "API" (SECURITY DEFINER) que usan estudiantes y docentes:
--     así no necesitan permisos directos sobre las tablas.
-- Todas las funciones fijan search_path para evitar suplantación de objetos.
-- =============================================================================
\set ON_ERROR_STOP on
SET client_min_messages = warning;

BEGIN;

-- =============================================================================
-- 1. Funciones auxiliares
-- =============================================================================
CREATE FUNCTION academico.fn_periodo_vigente()
RETURNS integer
LANGUAGE sql STABLE
SET search_path = pg_catalog, pg_temp
AS $$
    SELECT periodo_id FROM academico.periodo_academico WHERE es_vigente;
$$;
COMMENT ON FUNCTION academico.fn_periodo_vigente() IS 'Devuelve el id del período académico vigente (o NULL).';

CREATE FUNCTION estudiantes.fn_asignatura_en_plan(p_estudiante integer, p_asignatura integer)
RETURNS boolean
LANGUAGE sql STABLE
SET search_path = pg_catalog, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM estudiantes.estudiante e
        JOIN academico.plan_asignatura pa ON pa.plan_id = e.plan_id
        WHERE e.estudiante_id = p_estudiante
          AND pa.asignatura_id = p_asignatura
    );
$$;

CREATE FUNCTION estudiantes.fn_asignatura_aprobada(p_estudiante integer, p_asignatura integer)
RETURNS boolean
LANGUAGE sql STABLE
SET search_path = pg_catalog, pg_temp
AS $$
    SELECT EXISTS (
        SELECT 1 FROM estudiantes.historial_academico h
        WHERE h.estudiante_id = p_estudiante
          AND h.asignatura_id = p_asignatura
          AND h.aprobada
    );
$$;

-- TRUE si el estudiante aprobó TODOS los prerrequisitos de la asignatura.
CREATE FUNCTION estudiantes.fn_cumple_prerrequisitos(p_estudiante integer, p_asignatura integer)
RETURNS boolean
LANGUAGE sql STABLE
SET search_path = pg_catalog, pg_temp
AS $$
    SELECT NOT EXISTS (
        SELECT 1
        FROM academico.prerrequisito p
        WHERE p.asignatura_id = p_asignatura
          AND NOT estudiantes.fn_asignatura_aprobada(p_estudiante, p.prerrequisito_id)
    );
$$;

-- =============================================================================
-- 2. Trigger: validar DISPONIBILIDAD  (RN-01 a RN-05)
-- =============================================================================
CREATE FUNCTION matricula.tg_validar_disponibilidad()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
    v_estado varchar;
BEGIN
    IF TG_OP = 'UPDATE' THEN
        RAISE EXCEPTION 'RN-20: una disponibilidad no se modifica; si es un error, elimínela y créela de nuevo';
    END IF;

    SELECT estado INTO v_estado
    FROM estudiantes.estudiante WHERE estudiante_id = NEW.estudiante_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El estudiante % no existe', NEW.estudiante_id;
    END IF;

    IF v_estado <> 'ACTIVO' THEN
        RAISE EXCEPTION 'RN-01: el estudiante no está ACTIVO (estado: %)', v_estado;
    END IF;

    IF NEW.periodo_id IS DISTINCT FROM academico.fn_periodo_vigente() THEN
        RAISE EXCEPTION 'RN-02: solo se puede disponibilizar en el período académico vigente';
    END IF;

    IF NOT estudiantes.fn_asignatura_en_plan(NEW.estudiante_id, NEW.asignatura_id) THEN
        RAISE EXCEPTION 'RN-03: la asignatura no pertenece al plan de estudios del estudiante';
    END IF;

    IF estudiantes.fn_asignatura_aprobada(NEW.estudiante_id, NEW.asignatura_id) THEN
        RAISE EXCEPTION 'RN-05: el estudiante ya aprobó esta asignatura';
    END IF;

    IF NOT estudiantes.fn_cumple_prerrequisitos(NEW.estudiante_id, NEW.asignatura_id) THEN
        RAISE EXCEPTION 'RN-04: el estudiante no ha aprobado los prerrequisitos de la asignatura';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_disponibilidad_validar
    BEFORE INSERT OR UPDATE ON matricula.disponibilidad
    FOR EACH ROW EXECUTE FUNCTION matricula.tg_validar_disponibilidad();

-- =============================================================================
-- 3. Trigger: validar GRUPO / asignación de docentes  (RN-07 a RN-09)
--    (RN-06 "grupo ofertado necesita docente" es un CHECK en la tabla)
-- =============================================================================
CREATE FUNCTION academico.tg_validar_grupo()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
    v_docente  record;
    v_grupos   integer;
    v_inscritos integer;
BEGIN
    -- Validar el docente solo cuando se asigna o cambia.
    IF NEW.docente_id IS NOT NULL
       AND (TG_OP = 'INSERT'
            OR NEW.docente_id IS DISTINCT FROM OLD.docente_id
            OR NEW.periodo_id <> OLD.periodo_id) THEN

        -- Bloqueo de la fila del docente: evita que dos asignaciones simultáneas
        -- superen su máximo de grupos (control de concurrencia).
        SELECT activo, max_grupos_periodo, nombres || ' ' || apellidos AS nombre
          INTO v_docente
        FROM docentes.docente
        WHERE docente_id = NEW.docente_id
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'El docente % no existe', NEW.docente_id;
        END IF;

        IF NOT v_docente.activo THEN
            RAISE EXCEPTION 'RN-07: el docente % no está activo', v_docente.nombre;
        END IF;

        IF NOT EXISTS (SELECT 1 FROM docentes.docente_asignatura da
                       WHERE da.docente_id = NEW.docente_id
                         AND da.asignatura_id = NEW.asignatura_id) THEN
            RAISE EXCEPTION 'RN-07: el docente % no está habilitado para dictar esta asignatura', v_docente.nombre;
        END IF;

        SELECT count(*) INTO v_grupos
        FROM academico.grupo g
        WHERE g.docente_id = NEW.docente_id
          AND g.periodo_id = NEW.periodo_id
          AND g.grupo_id <> NEW.grupo_id;

        IF v_grupos >= v_docente.max_grupos_periodo THEN
            RAISE EXCEPTION 'RN-08: el docente % ya tiene % grupo(s) en el período (máximo %)',
                v_docente.nombre, v_grupos, v_docente.max_grupos_periodo;
        END IF;
    END IF;

    -- No reducir la capacidad por debajo de los estudiantes ya matriculados.
    IF TG_OP = 'UPDATE' AND NEW.capacidad < OLD.capacidad THEN
        SELECT count(*) INTO v_inscritos
        FROM matricula.matricula m
        WHERE m.grupo_id = NEW.grupo_id AND m.estado = 'MATRICULADA';

        IF NEW.capacidad < v_inscritos THEN
            RAISE EXCEPTION 'RN-09: la capacidad (%) no puede ser menor que los matriculados (%)',
                NEW.capacidad, v_inscritos;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_grupo_validar
    BEFORE INSERT OR UPDATE ON academico.grupo
    FOR EACH ROW EXECUTE FUNCTION academico.tg_validar_grupo();

-- =============================================================================
-- 4. Trigger: validar nueva MATRÍCULA  (RN-01..RN-05, RN-10..RN-14)
-- =============================================================================
CREATE FUNCTION matricula.tg_validar_matricula()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
    v_est        record;
    v_grupo      record;
    v_inscritos  integer;
    v_creditos   integer;
    v_creditos_actuales integer;
BEGIN
    -- Bloqueos (FOR UPDATE) sobre el estudiante y el grupo: si dos matrículas llegan
    -- al mismo tiempo, la segunda espera a que termine la primera. Así no se
    -- supera el cupo del grupo ni el tope de créditos (control de concurrencia).
    SELECT estado, max_creditos INTO v_est
    FROM estudiantes.estudiante
    WHERE estudiante_id = NEW.estudiante_id
    FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El estudiante % no existe', NEW.estudiante_id;
    END IF;

    SELECT asignatura_id, periodo_id, capacidad, estado INTO v_grupo
    FROM academico.grupo
    WHERE grupo_id = NEW.grupo_id
    FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El grupo % no existe', NEW.grupo_id;
    END IF;

    -- Datos que el sistema controla (el usuario solo indica estudiante y grupo).
    NEW.asignatura_id     := v_grupo.asignatura_id;
    NEW.periodo_id        := v_grupo.periodo_id;
    NEW.estado            := 'MATRICULADA';
    NEW.fecha_matricula   := now();
    NEW.fecha_cancelacion := NULL;
    NEW.nota              := NULL;

    IF v_est.estado <> 'ACTIVO' THEN
        RAISE EXCEPTION 'RN-01: el estudiante no está ACTIVO (estado: %)', v_est.estado;
    END IF;

    IF v_grupo.periodo_id IS DISTINCT FROM academico.fn_periodo_vigente() THEN
        RAISE EXCEPTION 'RN-02: el grupo no pertenece al período académico vigente';
    END IF;

    IF v_grupo.estado <> 'OFERTADO' THEN
        RAISE EXCEPTION 'RN-13: el grupo no está ofertado (estado: %)', v_grupo.estado;
    END IF;

    IF NOT estudiantes.fn_asignatura_en_plan(NEW.estudiante_id, NEW.asignatura_id) THEN
        RAISE EXCEPTION 'RN-03: la asignatura no pertenece al plan de estudios del estudiante';
    END IF;

    IF estudiantes.fn_asignatura_aprobada(NEW.estudiante_id, NEW.asignatura_id) THEN
        RAISE EXCEPTION 'RN-05: el estudiante ya aprobó esta asignatura';
    END IF;

    IF NOT estudiantes.fn_cumple_prerrequisitos(NEW.estudiante_id, NEW.asignatura_id) THEN
        RAISE EXCEPTION 'RN-04: el estudiante no ha aprobado los prerrequisitos de la asignatura';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM matricula.disponibilidad d
                   WHERE d.estudiante_id = NEW.estudiante_id
                     AND d.asignatura_id = NEW.asignatura_id
                     AND d.periodo_id    = NEW.periodo_id) THEN
        RAISE EXCEPTION 'RN-10: la asignatura no ha sido disponibilizada por el estudiante en este período';
    END IF;

    IF EXISTS (SELECT 1 FROM matricula.matricula m
               WHERE m.estudiante_id = NEW.estudiante_id
                 AND m.asignatura_id = NEW.asignatura_id
                 AND m.periodo_id    = NEW.periodo_id) THEN
        RAISE EXCEPTION 'RN-11: el estudiante ya matriculó (o canceló) esta asignatura en el período';
    END IF;

    SELECT count(*) INTO v_inscritos
    FROM matricula.matricula m
    WHERE m.grupo_id = NEW.grupo_id AND m.estado = 'MATRICULADA';
    IF v_inscritos >= v_grupo.capacidad THEN
        RAISE EXCEPTION 'RN-12: el grupo no tiene cupos disponibles (capacidad %)', v_grupo.capacidad;
    END IF;

    SELECT creditos INTO v_creditos
    FROM academico.asignatura WHERE asignatura_id = NEW.asignatura_id;

    SELECT COALESCE(sum(a.creditos), 0) INTO v_creditos_actuales
    FROM matricula.matricula m
    JOIN academico.asignatura a ON a.asignatura_id = m.asignatura_id
    WHERE m.estudiante_id = NEW.estudiante_id
      AND m.periodo_id    = NEW.periodo_id
      AND m.estado        = 'MATRICULADA';

    IF v_creditos_actuales + v_creditos > v_est.max_creditos THEN
        RAISE EXCEPTION 'RN-14: supera el tope de créditos (% matriculados + % = % > máximo %)',
            v_creditos_actuales, v_creditos, v_creditos_actuales + v_creditos, v_est.max_creditos;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_matricula_validar_insert
    BEFORE INSERT ON matricula.matricula
    FOR EACH ROW EXECUTE FUNCTION matricula.tg_validar_matricula();

-- =============================================================================
-- 5. Trigger: validar CAMBIOS en matrícula: cancelación y calificación
--    (RN-15, RN-17, RN-18, RN-19, RN-20)
-- =============================================================================
CREATE FUNCTION matricula.tg_validar_cambio_matricula()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
    v_limite date;
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'RN-20: las matrículas no se eliminan; deben cancelarse';
    END IF;

    -- Una matrícula cancelada queda congelada: no se cancela dos veces ni se califica.
    IF OLD.estado = 'CANCELADA' THEN
        RAISE EXCEPTION 'RN-15: la matrícula % ya está cancelada y no admite cambios', OLD.matricula_id;
    END IF;

    -- Datos que identifican la matrícula no se pueden modificar.
    IF NEW.estudiante_id   <> OLD.estudiante_id
       OR NEW.grupo_id     <> OLD.grupo_id
       OR NEW.asignatura_id <> OLD.asignatura_id
       OR NEW.periodo_id   <> OLD.periodo_id
       OR NEW.fecha_matricula <> OLD.fecha_matricula THEN
        RAISE EXCEPTION 'RN-20: no se pueden modificar estudiante, grupo, asignatura, período ni fecha de una matrícula';
    END IF;

    -- ---- Cancelación ----------------------------------------------------------
    IF NEW.estado = 'CANCELADA' THEN
        IF OLD.nota IS NOT NULL THEN
            RAISE EXCEPTION 'RN-18: no se puede cancelar una asignatura que ya fue calificada';
        END IF;

        SELECT fecha_limite_cancelacion INTO v_limite
        FROM academico.periodo_academico WHERE periodo_id = OLD.periodo_id;

        IF current_date > v_limite THEN
            RAISE EXCEPTION 'RN-17: venció el plazo de cancelación del período (fecha límite: %)', v_limite;
        END IF;

        NEW.fecha_cancelacion := now();
        NEW.nota := NULL;
        RETURN NEW;
    END IF;

    -- ---- Calificación ---------------------------------------------------------
    IF NEW.nota IS DISTINCT FROM OLD.nota THEN
        IF NEW.nota IS NULL THEN
            RAISE EXCEPTION 'RN-19: una nota registrada no se puede borrar, solo corregir';
        END IF;
        IF OLD.periodo_id IS DISTINCT FROM academico.fn_periodo_vigente() THEN
            RAISE EXCEPTION 'RN-19: solo se califican matrículas del período vigente';
        END IF;
    END IF;

    NEW.fecha_cancelacion := OLD.fecha_cancelacion;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_matricula_validar_cambio
    BEFORE UPDATE OR DELETE ON matricula.matricula
    FOR EACH ROW EXECUTE FUNCTION matricula.tg_validar_cambio_matricula();

-- =============================================================================
-- 6. Trigger: al calificar, actualizar el historial académico (RN-19)
-- =============================================================================
CREATE FUNCTION matricula.tg_sincronizar_historial()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
    INSERT INTO estudiantes.historial_academico (estudiante_id, asignatura_id, periodo_id, nota)
    VALUES (NEW.estudiante_id, NEW.asignatura_id, NEW.periodo_id, NEW.nota)
    ON CONFLICT (estudiante_id, asignatura_id, periodo_id)
    DO UPDATE SET nota = EXCLUDED.nota;
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_matricula_historial
    AFTER UPDATE OF nota ON matricula.matricula
    FOR EACH ROW
    WHEN (NEW.nota IS NOT NULL AND NEW.nota IS DISTINCT FROM OLD.nota)
    EXECUTE FUNCTION matricula.tg_sincronizar_historial();

-- =============================================================================
-- 7. Trigger: auditoría de matrículas
-- =============================================================================
CREATE FUNCTION matricula.tg_auditar_matricula()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO matricula.auditoria_matricula (matricula_id, accion, estado_nuevo)
        VALUES (NEW.matricula_id, 'MATRICULA', NEW.estado);
    ELSIF NEW.estado IS DISTINCT FROM OLD.estado THEN
        INSERT INTO matricula.auditoria_matricula (matricula_id, accion, estado_anterior, estado_nuevo)
        VALUES (NEW.matricula_id, 'CANCELACION', OLD.estado, NEW.estado);
    ELSIF NEW.nota IS DISTINCT FROM OLD.nota THEN
        INSERT INTO matricula.auditoria_matricula (matricula_id, accion, nota_anterior, nota_nueva)
        VALUES (NEW.matricula_id, 'CALIFICACION', OLD.nota, NEW.nota);
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_matricula_auditoria
    AFTER INSERT OR UPDATE ON matricula.matricula
    FOR EACH ROW EXECUTE FUNCTION matricula.tg_auditar_matricula();

-- =============================================================================
-- 8. Funciones API (SECURITY DEFINER): lo que pueden ejecutar los usuarios
-- =============================================================================

-- Consulta de disponibilidad: asignaturas del plan y si el estudiante puede tomarlas.
CREATE FUNCTION matricula.fn_asignaturas_disponibilizables(p_estudiante integer)
RETURNS TABLE (
    codigo                  varchar,
    asignatura              varchar,
    creditos                smallint,
    semestre                smallint,
    ya_aprobada             boolean,
    cumple_prerrequisitos   boolean,
    ya_disponibilizada      boolean,
    puede_disponibilizar    boolean
)
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
    SELECT a.codigo,
           a.nombre,
           a.creditos,
           pa.semestre,
           estudiantes.fn_asignatura_aprobada(e.estudiante_id, a.asignatura_id),
           estudiantes.fn_cumple_prerrequisitos(e.estudiante_id, a.asignatura_id),
           EXISTS (SELECT 1 FROM matricula.disponibilidad d
                   WHERE d.estudiante_id = e.estudiante_id
                     AND d.asignatura_id = a.asignatura_id
                     AND d.periodo_id = academico.fn_periodo_vigente()),
           e.estado = 'ACTIVO'
             AND NOT estudiantes.fn_asignatura_aprobada(e.estudiante_id, a.asignatura_id)
             AND estudiantes.fn_cumple_prerrequisitos(e.estudiante_id, a.asignatura_id)
    FROM estudiantes.estudiante e
    JOIN academico.plan_asignatura pa ON pa.plan_id = e.plan_id
    JOIN academico.asignatura a       ON a.asignatura_id = pa.asignatura_id
    WHERE e.estudiante_id = p_estudiante
    ORDER BY pa.semestre, a.codigo;
$$;

CREATE FUNCTION matricula.fn_disponibilizar(p_estudiante integer, p_asignatura integer)
RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
    v_periodo integer := academico.fn_periodo_vigente();
    v_id      integer;
BEGIN
    IF v_periodo IS NULL THEN
        RAISE EXCEPTION 'RN-02: no hay un período académico vigente';
    END IF;

    INSERT INTO matricula.disponibilidad (estudiante_id, asignatura_id, periodo_id)
    VALUES (p_estudiante, p_asignatura, v_periodo)
    RETURNING disponibilidad_id INTO v_id;

    RETURN v_id;
EXCEPTION
    WHEN unique_violation THEN
        RAISE EXCEPTION 'RN-10: el estudiante ya disponibilizó esta asignatura en el período';
END;
$$;

CREATE FUNCTION matricula.fn_matricular(p_estudiante integer, p_grupo integer)
RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
    v_id integer;
BEGIN
    INSERT INTO matricula.matricula (estudiante_id, grupo_id)
    VALUES (p_estudiante, p_grupo)
    RETURNING matricula_id INTO v_id;
    RETURN v_id;
END;
$$;

CREATE FUNCTION matricula.fn_cancelar(p_matricula integer)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
    UPDATE matricula.matricula SET estado = 'CANCELADA' WHERE matricula_id = p_matricula;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'RN-15: la matrícula % no existe', p_matricula;
    END IF;
END;
$$;

CREATE FUNCTION matricula.fn_calificar(p_matricula integer, p_nota numeric)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
    UPDATE matricula.matricula SET nota = p_nota WHERE matricula_id = p_matricula;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'RN-19: la matrícula % no existe', p_matricula;
    END IF;
END;
$$;

COMMENT ON FUNCTION matricula.fn_asignaturas_disponibilizables(integer) IS 'Consulta qué asignaturas del plan puede disponibilizar un estudiante.';
COMMENT ON FUNCTION matricula.fn_disponibilizar(integer, integer) IS 'El estudiante disponibiliza una asignatura en el período vigente.';
COMMENT ON FUNCTION matricula.fn_matricular(integer, integer) IS 'Matricula al estudiante en un grupo (valida todas las reglas).';
COMMENT ON FUNCTION matricula.fn_cancelar(integer) IS 'Cancela una matrícula activa dentro del plazo.';
COMMENT ON FUNCTION matricula.fn_calificar(integer, numeric) IS 'Registra la nota definitiva y actualiza el historial académico.';

COMMIT;

\echo '>> 02 listo: funciones y triggers de reglas de negocio creados.'
