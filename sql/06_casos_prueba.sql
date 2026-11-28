-- =============================================================================
-- 06_casos_prueba.sql  —  Ejecutar como app_owner (después de 05)
--
-- Verifica las reglas de negocio y los permisos. Todo corre dentro de una
-- transacción que al final hace ROLLBACK: la base queda igual que antes.
-- Al final se imprime una tabla con ✅ / ❌ por cada prueba.
-- =============================================================================
\set ON_ERROR_STOP on
SET client_min_messages = warning;

BEGIN;
\o /dev/null

-- -----------------------------------------------------------------------------
-- Utilidades de prueba
-- -----------------------------------------------------------------------------
CREATE TEMP TABLE resultado_prueba (
    n         serial,
    prueba    text,
    esperado  text,
    obtenido  text,
    ok        boolean
);

-- La sentencia debe ejecutarse sin error.
CREATE FUNCTION pg_temp.debe_funcionar(p_prueba text, p_sql text) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    EXECUTE p_sql;
    INSERT INTO resultado_prueba (prueba, esperado, obtenido, ok)
    VALUES (p_prueba, 'éxito', 'éxito', true);
EXCEPTION WHEN OTHERS THEN
    INSERT INTO resultado_prueba (prueba, esperado, obtenido, ok)
    VALUES (p_prueba, 'éxito', 'ERROR: ' || SQLERRM, false);
END $$;

-- La sentencia debe ser RECHAZADA con un mensaje que contenga p_esperado.
-- Si por error se ejecuta, se deshace (no contamina las demás pruebas).
CREATE FUNCTION pg_temp.debe_fallar(p_prueba text, p_sql text, p_esperado text) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    EXECUTE p_sql;
    RAISE EXCEPTION USING ERRCODE = 'P0999', MESSAGE = 'NO_FALLO';
EXCEPTION WHEN OTHERS THEN
    IF SQLSTATE = 'P0999' THEN
        INSERT INTO resultado_prueba (prueba, esperado, obtenido, ok)
        VALUES (p_prueba, 'rechazo ' || p_esperado, 'se permitió (debía fallar)', false);
    ELSE
        INSERT INTO resultado_prueba (prueba, esperado, obtenido, ok)
        VALUES (p_prueba, 'rechazo ' || p_esperado, SQLERRM, SQLERRM ILIKE '%' || p_esperado || '%');
    END IF;
END $$;

-- La condición debe ser verdadera.
CREATE FUNCTION pg_temp.verificar(p_prueba text, p_condicion boolean) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO resultado_prueba (prueba, esperado, obtenido, ok)
    VALUES (p_prueba, 'verdadero', COALESCE(p_condicion::text, 'NULL'), COALESCE(p_condicion, false));
END $$;

-- Búsquedas por código
CREATE FUNCTION pg_temp.est(p text) RETURNS integer LANGUAGE sql AS
$$ SELECT estudiante_id FROM estudiantes.estudiante WHERE codigo = p $$;
CREATE FUNCTION pg_temp.asig(p text) RETURNS integer LANGUAGE sql AS
$$ SELECT asignatura_id FROM academico.asignatura WHERE codigo = p $$;
CREATE FUNCTION pg_temp.doc(p text) RETURNS integer LANGUAGE sql AS
$$ SELECT docente_id FROM docentes.docente WHERE documento = p $$;
CREATE FUNCTION pg_temp.grp(p_asig text, p_num int DEFAULT 1, p_periodo text DEFAULT NULL) RETURNS integer LANGUAGE sql AS
$$ SELECT g.grupo_id FROM academico.grupo g
   JOIN academico.periodo_academico p ON p.periodo_id = g.periodo_id
   WHERE g.asignatura_id = pg_temp.asig(p_asig) AND g.numero = p_num
     AND (p.codigo = p_periodo OR (p_periodo IS NULL AND p.es_vigente)) $$;
CREATE FUNCTION pg_temp.mat(p_est text, p_asig text) RETURNS integer LANGUAGE sql AS
$$ SELECT matricula_id FROM matricula.matricula
   WHERE estudiante_id = pg_temp.est(p_est) AND asignatura_id = pg_temp.asig(p_asig)
     AND periodo_id = academico.fn_periodo_vigente() $$;
CREATE FUNCTION pg_temp.cupos(p_asig text, p_num int DEFAULT 1) RETURNS bigint LANGUAGE sql AS
$$ SELECT cupos_disponibles FROM academico.v_oferta_grupos WHERE grupo_id = pg_temp.grp(p_asig, p_num) $$;

-- =============================================================================
-- A. CONSULTA DE DISPONIBILIDAD
-- =============================================================================
SELECT pg_temp.verificar('A1 Bruno puede disponibilizar IS201 (cumple prerrequisitos)',
    (SELECT puede_disponibilizar FROM matricula.fn_asignaturas_disponibilizables(pg_temp.est('ISC2026001'))
     WHERE codigo = 'IS201'));
SELECT pg_temp.verificar('A2 Bruno NO puede disponibilizar IS301 (le faltan prerrequisitos)',
    NOT (SELECT puede_disponibilizar FROM matricula.fn_asignaturas_disponibilizables(pg_temp.est('ISC2026001'))
         WHERE codigo = 'IS301'));

-- =============================================================================
-- B. DISPONIBILIZAR ASIGNATURAS
-- =============================================================================
SELECT pg_temp.debe_funcionar('B1 Isabel disponibiliza IS201 (caso exitoso)',
    $q$ SELECT matricula.fn_disponibilizar(pg_temp.est('ISC2026004'), pg_temp.asig('IS201')) $q$);
SELECT pg_temp.debe_fallar('B2 Gabriela (Industrial) disponibiliza IS202, que no está en su plan',
    $q$ SELECT matricula.fn_disponibilizar(pg_temp.est('IIN2026001'), pg_temp.asig('IS202')) $q$, 'RN-03');
SELECT pg_temp.debe_fallar('B3 Camila disponibiliza IS202 sin haber aprobado IS102',
    $q$ SELECT matricula.fn_disponibilizar(pg_temp.est('ISC2026002'), pg_temp.asig('IS202')) $q$, 'RN-04');
SELECT pg_temp.debe_fallar('B4 Bruno disponibiliza IS101, que ya aprobó',
    $q$ SELECT matricula.fn_disponibilizar(pg_temp.est('ISC2026001'), pg_temp.asig('IS101')) $q$, 'RN-05');
SELECT pg_temp.debe_fallar('B5 Felipe (INACTIVO) disponibiliza IS101',
    $q$ SELECT matricula.fn_disponibilizar(pg_temp.est('ISC2025102'), pg_temp.asig('IS101')) $q$, 'RN-01');
SELECT pg_temp.debe_fallar('B6 Bruno disponibiliza IS201 por segunda vez',
    $q$ SELECT matricula.fn_disponibilizar(pg_temp.est('ISC2026001'), pg_temp.asig('IS201')) $q$, 'ya disponibilizó');
SELECT pg_temp.debe_fallar('B7 Disponibilizar en un período que no es el vigente (INSERT directo)',
    $q$ INSERT INTO matricula.disponibilidad (estudiante_id, asignatura_id, periodo_id)
        VALUES (pg_temp.est('ISC2026004'), pg_temp.asig('IS202'),
                (SELECT periodo_id FROM academico.periodo_academico WHERE codigo = '2027-1')) $q$, 'RN-02');

-- =============================================================================
-- C. MATRÍCULA ACADÉMICA
-- =============================================================================
SELECT pg_temp.debe_funcionar('C1 Isabel matricula IS201 grupo 1 (caso exitoso)',
    $q$ SELECT matricula.fn_matricular(pg_temp.est('ISC2026004'), pg_temp.grp('IS201')) $q$);
SELECT pg_temp.verificar('C2 La matrícula de Isabel quedó registrada en la auditoría',
    EXISTS (SELECT 1 FROM matricula.auditoria_matricula
            WHERE matricula_id = pg_temp.mat('ISC2026004', 'IS201') AND accion = 'MATRICULA'));
SELECT pg_temp.debe_fallar('C3 Isabel matricula IS202 sin haberla disponibilizado',
    $q$ SELECT matricula.fn_matricular(pg_temp.est('ISC2026004'), pg_temp.grp('IS202')) $q$, 'RN-10');
SELECT pg_temp.debe_fallar('C4 Ana matricula IS101 por segunda vez en el período',
    $q$ SELECT matricula.fn_matricular(pg_temp.est('ISC2026101'), pg_temp.grp('IS101')) $q$, 'RN-11');
SELECT pg_temp.debe_fallar('C5 Camila vuelve a matricular IS201, que canceló en este período',
    $q$ SELECT matricula.fn_matricular(pg_temp.est('ISC2026002'), pg_temp.grp('IS201')) $q$, 'RN-11');
SELECT pg_temp.debe_fallar('C6 Luis matricula IS401, cuyo grupo está lleno',
    $q$ SELECT matricula.fn_matricular(pg_temp.est('ISC2025003'), pg_temp.grp('IS401')) $q$, 'RN-12');
SELECT pg_temp.debe_fallar('C7 Ana se matricula en IS101 grupo 2 (PLANEADO, sin docente)',
    $q$ SELECT matricula.fn_matricular(pg_temp.est('ISC2026101'), pg_temp.grp('IS101', 2)) $q$, 'RN-13');
SELECT pg_temp.debe_fallar('C8 Juan se matricula en un grupo del período 2027-1 (no vigente)',
    $q$ SELECT matricula.fn_matricular(pg_temp.est('ISC2026005'), pg_temp.grp('IS101', 1, '2027-1')) $q$, 'RN-02');
SELECT pg_temp.debe_fallar('C9 Hernán (tope 8 créditos, ya tiene 8) matricula IS204',
    $q$ SELECT matricula.fn_matricular(pg_temp.est('ISC2026003'), pg_temp.grp('IS204')) $q$, 'RN-14');
SELECT pg_temp.debe_fallar('C10 Felipe (INACTIVO) intenta matricular',
    $q$ SELECT matricula.fn_matricular(pg_temp.est('ISC2025102'), pg_temp.grp('IS101')) $q$, 'RN-01');
SELECT pg_temp.debe_fallar('C11 INSERT directo sin disponibilidad también es rechazado',
    $q$ INSERT INTO matricula.matricula (estudiante_id, grupo_id)
        VALUES (pg_temp.est('ISC2026004'), pg_temp.grp('IS202')) $q$, 'RN-10');

-- =============================================================================
-- D. CANCELACIÓN DE ASIGNATURAS
-- =============================================================================
CREATE TEMP TABLE cupos_antes AS SELECT pg_temp.cupos('IS103') AS cupos;

SELECT pg_temp.debe_funcionar('D1 Ana cancela IS103 (caso exitoso)',
    $q$ SELECT matricula.fn_cancelar(pg_temp.mat('ISC2026101', 'IS103')) $q$);
SELECT pg_temp.verificar('D2 Al cancelar, el grupo IS103 recupera un cupo',
    pg_temp.cupos('IS103') = (SELECT cupos FROM cupos_antes) + 1);
SELECT pg_temp.verificar('D3 La cancelación quedó en la auditoría',
    EXISTS (SELECT 1 FROM matricula.auditoria_matricula
            WHERE matricula_id = pg_temp.mat('ISC2026101', 'IS103') AND accion = 'CANCELACION'));
SELECT pg_temp.debe_fallar('D4 Camila cancela IS201 por segunda vez',
    $q$ SELECT matricula.fn_cancelar(pg_temp.mat('ISC2026002', 'IS201')) $q$, 'RN-15');
SELECT pg_temp.debe_fallar('D5 Cancelar una matrícula que no existe',
    $q$ SELECT matricula.fn_cancelar(999999) $q$, 'RN-15');

-- Simular que ya pasó la fecha límite de cancelación
UPDATE academico.periodo_academico
   SET fecha_limite_cancelacion = GREATEST(fecha_inicio, current_date - 1)
 WHERE es_vigente;
SELECT pg_temp.debe_fallar('D6 Ana cancela IS102 después de la fecha límite',
    $q$ SELECT matricula.fn_cancelar(pg_temp.mat('ISC2026101', 'IS102')) $q$, 'RN-17');
UPDATE academico.periodo_academico SET fecha_limite_cancelacion = current_date + 10 WHERE es_vigente;

SELECT matricula.fn_calificar(pg_temp.mat('ISC2025001', 'IS402'), 4.2);
SELECT pg_temp.debe_fallar('D7 Elena cancela IS402, que ya fue calificada',
    $q$ SELECT matricula.fn_cancelar(pg_temp.mat('ISC2025001', 'IS402')) $q$, 'RN-18');

-- =============================================================================
-- E. CALIFICACIÓN
-- =============================================================================
SELECT pg_temp.debe_funcionar('E1 Se califica a Ana en IS101 con 4.5 (caso exitoso)',
    $q$ SELECT matricula.fn_calificar(pg_temp.mat('ISC2026101', 'IS101'), 4.5) $q$);
SELECT pg_temp.verificar('E2 La nota de Ana pasó automáticamente al historial académico',
    EXISTS (SELECT 1 FROM estudiantes.historial_academico h
            WHERE h.estudiante_id = pg_temp.est('ISC2026101') AND h.asignatura_id = pg_temp.asig('IS101')
              AND h.nota = 4.5 AND h.aprobada));
SELECT pg_temp.debe_fallar('E3 Calificar una matrícula cancelada (Camila, IS201)',
    $q$ SELECT matricula.fn_calificar(pg_temp.mat('ISC2026002', 'IS201'), 4.0) $q$, 'RN-15');
SELECT pg_temp.debe_fallar('E4 Nota fuera de rango (6.0)',
    $q$ SELECT matricula.fn_calificar(pg_temp.mat('ISC2026101', 'IS102'), 6.0) $q$, 'chk_matricula_nota');

-- =============================================================================
-- F. ASIGNACIÓN DE DOCENTES Y GRUPOS
-- =============================================================================
SELECT pg_temp.debe_fallar('F1 Ofertar IS101 grupo 2 sin docente',
    $q$ UPDATE academico.grupo SET estado = 'OFERTADO' WHERE grupo_id = pg_temp.grp('IS101', 2) $q$,
    'chk_grupo_ofertado_con_docente');
SELECT pg_temp.debe_fallar('F2 Asignar a Carlos un 3er grupo en el período (máximo 2)',
    $q$ UPDATE academico.grupo SET docente_id = pg_temp.doc('10001') WHERE grupo_id = pg_temp.grp('IS204') $q$, 'RN-08');
SELECT pg_temp.debe_fallar('F3 Asignar a Diana, docente INACTIVA',
    $q$ UPDATE academico.grupo SET docente_id = pg_temp.doc('10007') WHERE grupo_id = pg_temp.grp('IS101', 2) $q$, 'RN-07');
SELECT pg_temp.debe_fallar('F4 Asignar a Andrés en IS101, que no está habilitado para dictar',
    $q$ UPDATE academico.grupo SET docente_id = pg_temp.doc('10003') WHERE grupo_id = pg_temp.grp('IS101', 2) $q$, 'RN-07');
SELECT pg_temp.debe_funcionar('F5 Asignar a Sofía en IS101 grupo 2 y ofertarlo (caso exitoso)',
    $q$ UPDATE academico.grupo SET docente_id = pg_temp.doc('10006'), estado = 'OFERTADO'
        WHERE grupo_id = pg_temp.grp('IS101', 2) $q$);
SELECT pg_temp.debe_fallar('F6 Reducir la capacidad de IS401 a 1 (tiene 2 matriculados)',
    $q$ UPDATE academico.grupo SET capacidad = 1 WHERE grupo_id = pg_temp.grp('IS401') $q$, 'RN-09');

-- =============================================================================
-- G. INTEGRIDAD
-- =============================================================================
SELECT pg_temp.debe_fallar('G1 Eliminar una matrícula (deben cancelarse, no borrarse)',
    $q$ DELETE FROM matricula.matricula WHERE matricula_id = pg_temp.mat('ISC2026101', 'IS102') $q$, 'RN-20');
SELECT pg_temp.debe_fallar('G2 Cambiar el grupo de una matrícula existente',
    $q$ UPDATE matricula.matricula SET grupo_id = pg_temp.grp('IS101', 2)
        WHERE matricula_id = pg_temp.mat('ISC2026101', 'IS101') $q$, 'RN-20');
SELECT pg_temp.debe_fallar('G3 Tener dos períodos vigentes al mismo tiempo',
    $q$ UPDATE academico.periodo_academico SET es_vigente = true WHERE codigo = '2027-1' $q$,
    'uq_periodo_academico_un_vigente');
SELECT pg_temp.debe_fallar('G4 Asignatura como prerrequisito de sí misma',
    $q$ INSERT INTO academico.prerrequisito VALUES (pg_temp.asig('IS101'), pg_temp.asig('IS101')) $q$,
    'chk_prerrequisito_distinto');

-- =============================================================================
-- H. ROLES Y PERMISOS
-- =============================================================================
SELECT pg_temp.verificar('H1 rol_bi SÍ puede leer reportes.v_resumen_periodo',
    has_table_privilege('rol_bi', 'reportes.v_resumen_periodo', 'SELECT'));
SELECT pg_temp.verificar('H2 rol_bi NO puede leer la tabla matricula.matricula',
    NOT has_schema_privilege('rol_bi', 'matricula', 'USAGE')
    AND NOT has_table_privilege('rol_bi', 'matricula.matricula', 'SELECT'));
SELECT pg_temp.verificar('H3 rol_estudiante NO puede hacer INSERT directo en matricula',
    NOT has_table_privilege('rol_estudiante', 'matricula.matricula', 'INSERT'));
SELECT pg_temp.verificar('H4 rol_estudiante SÍ puede ejecutar fn_matricular',
    has_function_privilege('rol_estudiante', 'matricula.fn_matricular(integer,integer)', 'EXECUTE'));
SELECT pg_temp.verificar('H5 rol_docente NO puede ejecutar fn_matricular',
    NOT has_function_privilege('rol_docente', 'matricula.fn_matricular(integer,integer)', 'EXECUTE'));
SELECT pg_temp.verificar('H6 rol_docente SÍ puede ejecutar fn_calificar',
    has_function_privilege('rol_docente', 'matricula.fn_calificar(integer,numeric)', 'EXECUTE'));
SELECT pg_temp.verificar('H7 rol_docente NO puede ver el email de los estudiantes',
    NOT has_column_privilege('rol_docente', 'estudiantes.estudiante', 'email', 'SELECT'));
SELECT pg_temp.verificar('H8 rol_registro NO puede modificar matrículas',
    NOT has_table_privilege('rol_registro', 'matricula.matricula', 'UPDATE'));
SELECT pg_temp.verificar('H9 Ningún rol puede crear objetos en el schema public',
    NOT has_schema_privilege('rol_registro', 'public', 'CREATE')
    AND NOT has_schema_privilege('rol_estudiante', 'public', 'CREATE')
    AND NOT has_schema_privilege('rol_bi', 'public', 'CREATE'));
SELECT pg_temp.verificar('H10 app_owner NO es superusuario',
    NOT (SELECT rolsuper FROM pg_roles WHERE rolname = 'app_owner'));

-- =============================================================================
-- RESULTADOS
-- =============================================================================
\o
\pset footer off
\echo
\echo '================ RESULTADOS DE LAS PRUEBAS ================'
SELECT n AS "#",
       CASE WHEN ok THEN '✅' ELSE '❌' END AS " ",
       prueba,
       obtenido
FROM resultado_prueba
ORDER BY n;

SELECT count(*)                       AS total,
       count(*) FILTER (WHERE ok)     AS aprobadas,
       count(*) FILTER (WHERE NOT ok) AS fallidas
FROM resultado_prueba;

ROLLBACK;  -- Deja la base de datos exactamente como estaba.
