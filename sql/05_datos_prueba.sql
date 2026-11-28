-- =============================================================================
-- 05_datos_prueba.sql  —  Ejecutar como app_owner
--
-- Datos ficticios para probar el sistema. Escenario:
--   * Períodos 2025-1 y 2025-2: historial "heredado" (se carga directo).
--   * Período 2026-1: se simula completo USANDO LAS FUNCIONES DEL SISTEMA
--     (disponibilizar -> matricular -> calificar), y luego se cierra.
--   * Período 2026-2: VIGENTE, con matrículas en distintos estados.
--   * Período 2027-1: futuro, con un grupo ya creado.
-- Las fechas de los períodos son RELATIVAS a la fecha actual para que las
-- pruebas (por ejemplo, el plazo de cancelación) funcionen cualquier día.
-- =============================================================================
\set ON_ERROR_STOP on
SET client_min_messages = warning;

BEGIN;

-- Funciones temporales para escribir los datos por CÓDIGO y no por id.
CREATE FUNCTION pg_temp.est(p_codigo text) RETURNS integer LANGUAGE sql AS
$$ SELECT estudiante_id FROM estudiantes.estudiante WHERE codigo = p_codigo $$;

CREATE FUNCTION pg_temp.asig(p_codigo text) RETURNS integer LANGUAGE sql AS
$$ SELECT asignatura_id FROM academico.asignatura WHERE codigo = p_codigo $$;

CREATE FUNCTION pg_temp.per(p_codigo text) RETURNS integer LANGUAGE sql AS
$$ SELECT periodo_id FROM academico.periodo_academico WHERE codigo = p_codigo $$;

CREATE FUNCTION pg_temp.doc(p_documento text) RETURNS integer LANGUAGE sql AS
$$ SELECT docente_id FROM docentes.docente WHERE documento = p_documento $$;

-- Grupo de una asignatura en el período vigente.
CREATE FUNCTION pg_temp.grp(p_asig text, p_numero int DEFAULT 1) RETURNS integer LANGUAGE sql AS
$$ SELECT grupo_id FROM academico.grupo
   WHERE asignatura_id = pg_temp.asig(p_asig) AND numero = p_numero
     AND periodo_id = academico.fn_periodo_vigente() $$;

-- Disponibiliza y matricula en un solo paso (período vigente).
CREATE FUNCTION pg_temp.inscribir(p_est text, p_asig text, p_numero int DEFAULT 1)
RETURNS integer LANGUAGE plpgsql AS $$
BEGIN
    PERFORM matricula.fn_disponibilizar(pg_temp.est(p_est), pg_temp.asig(p_asig));
    RETURN matricula.fn_matricular(pg_temp.est(p_est), pg_temp.grp(p_asig, p_numero));
END $$;

-- Matrícula de un estudiante en una asignatura del período vigente.
CREATE FUNCTION pg_temp.mat(p_est text, p_asig text) RETURNS integer LANGUAGE sql AS
$$ SELECT matricula_id FROM matricula.matricula
   WHERE estudiante_id = pg_temp.est(p_est) AND asignatura_id = pg_temp.asig(p_asig)
     AND periodo_id = academico.fn_periodo_vigente() $$;

-- =============================================================================
-- 1. Programas, planes y asignaturas
-- =============================================================================
INSERT INTO academico.programa (codigo, nombre, facultad) VALUES
    ('ISC', 'Ingeniería de Sistemas y Computación', 'Facultad de Ingenierías'),
    ('IIN', 'Ingeniería Industrial',                'Facultad de Ingeniería Industrial');

INSERT INTO academico.plan_estudio (programa_id, codigo, anio_inicio)
SELECT programa_id, v.codigo, v.anio
FROM (VALUES ('ISC', 'ISC-2020', 2020), ('IIN', 'IIN-2019', 2019)) AS v(prog, codigo, anio)
JOIN academico.programa p ON p.codigo = v.prog;

INSERT INTO academico.asignatura (codigo, nombre, creditos) VALUES
    ('IS101', 'Matemáticas I',                           4),
    ('IS102', 'Programación I',                          4),
    ('IS103', 'Introducción a la Ingeniería de Sistemas', 2),
    ('IS201', 'Matemáticas II',                          4),
    ('IS202', 'Programación II',                         4),
    ('IS203', 'Física I',                                4),
    ('IS204', 'Matemáticas Discretas',                   3),
    ('IS301', 'Estructuras de Datos',                    4),
    ('IS302', 'Física II',                               4),
    ('IS401', 'Bases de Datos',                          4),
    ('IS402', 'Sistemas Operativos',                     3),
    ('IS501', 'Ingeniería de Software I',                3),
    ('II101', 'Fundamentos de Economía',                 3),
    ('II201', 'Investigación de Operaciones',            4);

-- Plan de Sistemas (semestres sugeridos)
INSERT INTO academico.plan_asignatura (plan_id, asignatura_id, semestre)
SELECT (SELECT plan_id FROM academico.plan_estudio WHERE codigo = 'ISC-2020'), pg_temp.asig(v.cod), v.sem
FROM (VALUES ('IS101',1),('IS102',1),('IS103',1),
             ('IS201',2),('IS202',2),('IS203',2),('IS204',2),
             ('IS301',3),('IS302',3),
             ('IS401',4),('IS402',4),
             ('IS501',5)) AS v(cod, sem);

-- Plan de Industrial (comparte algunas asignaturas con Sistemas)
INSERT INTO academico.plan_asignatura (plan_id, asignatura_id, semestre)
SELECT (SELECT plan_id FROM academico.plan_estudio WHERE codigo = 'IIN-2019'), pg_temp.asig(v.cod), v.sem
FROM (VALUES ('IS101',1),('IS102',1),('II101',1),('IS201',2),('II201',3)) AS v(cod, sem);

-- Prerrequisitos (asignatura, requiere)
INSERT INTO academico.prerrequisito (asignatura_id, prerrequisito_id)
SELECT pg_temp.asig(v.a), pg_temp.asig(v.r)
FROM (VALUES ('IS201','IS101'), ('IS202','IS102'), ('IS203','IS101'), ('IS204','IS101'),
             ('IS301','IS202'), ('IS301','IS204'),
             ('IS302','IS201'), ('IS302','IS203'),
             ('IS401','IS301'), ('IS402','IS301'),
             ('IS501','IS401'),
             ('II201','IS201')) AS v(a, r);

-- =============================================================================
-- 2. Períodos académicos (fechas relativas a hoy; ninguno vigente aún)
-- =============================================================================
INSERT INTO academico.periodo_academico (codigo, fecha_inicio, fecha_fin, fecha_limite_cancelacion)
VALUES
    ('2025-1', current_date - 700, current_date - 580, current_date - 650),
    ('2025-2', current_date - 520, current_date - 400, current_date - 470),
    ('2026-1', current_date - 340, current_date - 220, current_date - 290),
    ('2026-2', current_date - 100, current_date +  20, current_date +  10),
    ('2027-1', current_date +  80, current_date + 200, current_date + 130);

-- =============================================================================
-- 3. Docentes y asignaturas que pueden dictar
-- =============================================================================
INSERT INTO docentes.docente (documento, nombres, apellidos, email, tipo_vinculacion, activo) VALUES
    ('10001', 'Carlos',  'Ramírez Ospina',  'carlos.ramirez@utp.edu.co',  'PLANTA',    true),
    ('10002', 'Laura',   'Gómez Arango',    'laura.gomez@utp.edu.co',     'PLANTA',    true),
    ('10003', 'Andrés',  'Ospina Valencia', 'andres.ospina@utp.edu.co',   'OCASIONAL', true),
    ('10004', 'Marcela', 'Torres Giraldo',  'marcela.torres@utp.edu.co',  'PLANTA',    true),
    ('10005', 'Julián',  'Herrera Mejía',   'julian.herrera@utp.edu.co',  'CATEDRA',   true),
    ('10006', 'Sofía',   'Cárdenas Ruiz',   'sofia.cardenas@utp.edu.co',  'CATEDRA',   true),
    ('10007', 'Diana',   'Patiño López',    'diana.patino@utp.edu.co',    'OCASIONAL', false);  -- inactiva

INSERT INTO docentes.docente_asignatura (docente_id, asignatura_id)
SELECT pg_temp.doc(v.d), pg_temp.asig(v.a)
FROM (VALUES ('10001','IS101'), ('10001','IS201'), ('10001','IS204'),
             ('10002','IS102'), ('10002','IS202'), ('10002','IS301'),
             ('10003','IS103'), ('10003','IS203'), ('10003','IS302'),
             ('10004','IS301'), ('10004','IS401'), ('10004','IS402'), ('10004','IS501'), ('10004','II201'),
             ('10005','IS103'), ('10005','IS204'), ('10005','IS402'), ('10005','II101'),
             ('10006','IS101'), ('10006','II101'), ('10006','II201'),
             ('10007','IS401'), ('10007','IS501')) AS v(d, a);

-- =============================================================================
-- 4. Estudiantes
-- =============================================================================
INSERT INTO estudiantes.estudiante
    (codigo, documento, nombres, apellidos, email, plan_id, estado, fecha_ingreso)
SELECT v.codigo, v.doc, v.nom, v.ape, v.email,
       (SELECT plan_id FROM academico.plan_estudio WHERE codigo = v.plan),
       v.estado, current_date - v.dias
FROM (VALUES
    ('ISC2025001', '1088000001', 'Elena',    'Vargas Quintero',  'elena.vargas@utp.edu.co',     'ISC-2020', 'ACTIVO',   700),
    ('ISC2025002', '1088000002', 'Karen',    'Salazar Mejía',    'karen.salazar@utp.edu.co',    'ISC-2020', 'ACTIVO',   700),
    ('ISC2025003', '1088000003', 'Luis',     'Montoya Rendón',   'luis.montoya@utp.edu.co',     'ISC-2020', 'ACTIVO',   700),
    ('ISC2025101', '1088000004', 'David',    'Londoño Cifuentes','david.londono@utp.edu.co',    'ISC-2020', 'ACTIVO',   520),
    ('ISC2025102', '1088000005', 'Felipe',   'Aristizábal Gil',  'felipe.aristizabal@utp.edu.co','ISC-2020','ACTIVO',   520),
    ('ISC2026001', '1088000006', 'Bruno',    'Castaño Henao',    'bruno.castano@utp.edu.co',    'ISC-2020', 'ACTIVO',   340),
    ('ISC2026002', '1088000007', 'Camila',   'Restrepo Duque',   'camila.restrepo@utp.edu.co',  'ISC-2020', 'ACTIVO',   340),
    ('ISC2026003', '1088000008', 'Hernán',   'Zuluaga Marín',    'hernan.zuluaga@utp.edu.co',   'ISC-2020', 'ACTIVO',   340),
    ('ISC2026004', '1088000009', 'Isabel',   'Correa Betancur',  'isabel.correa@utp.edu.co',    'ISC-2020', 'ACTIVO',   340),
    ('ISC2026005', '1088000010', 'Juan',     'Pérez Agudelo',    'juan.perez@utp.edu.co',       'ISC-2020', 'ACTIVO',   340),
    ('IIN2026001', '1088000011', 'Gabriela', 'Ríos Franco',      'gabriela.rios@utp.edu.co',    'IIN-2019', 'ACTIVO',   340),
    ('ISC2026101', '1088000012', 'Ana',      'Martínez Soto',    'ana.martinez@utp.edu.co',     'ISC-2020', 'ACTIVO',   100)
) AS v(codigo, doc, nom, ape, email, plan, estado, dias);

-- =============================================================================
-- 5. Historial heredado (2025-1 y 2025-2), cargado directamente
-- =============================================================================
INSERT INTO estudiantes.historial_academico (estudiante_id, asignatura_id, periodo_id, nota)
SELECT pg_temp.est(v.e), pg_temp.asig(v.a), pg_temp.per(v.p), v.nota
FROM (VALUES
    -- Elena, Karen y Luis: 1er semestre en 2025-1 y 2.º semestre en 2025-2
    ('ISC2025001','IS101','2025-1',4.5), ('ISC2025001','IS102','2025-1',4.7), ('ISC2025001','IS103','2025-1',4.0),
    ('ISC2025001','IS201','2025-2',4.1), ('ISC2025001','IS202','2025-2',4.6), ('ISC2025001','IS203','2025-2',3.9), ('ISC2025001','IS204','2025-2',4.3),
    ('ISC2025002','IS101','2025-1',3.6), ('ISC2025002','IS102','2025-1',3.9), ('ISC2025002','IS103','2025-1',4.2),
    ('ISC2025002','IS201','2025-2',3.5), ('ISC2025002','IS202','2025-2',4.0), ('ISC2025002','IS203','2025-2',3.2), ('ISC2025002','IS204','2025-2',3.8),
    ('ISC2025003','IS101','2025-1',3.1), ('ISC2025003','IS102','2025-1',3.5), ('ISC2025003','IS103','2025-1',3.0),
    ('ISC2025003','IS201','2025-2',3.3), ('ISC2025003','IS202','2025-2',3.0), ('ISC2025003','IS203','2025-2',3.4), ('ISC2025003','IS204','2025-2',3.6),
    -- David: 1er semestre en 2025-2
    ('ISC2025101','IS101','2025-2',4.2), ('ISC2025101','IS102','2025-2',3.8), ('ISC2025101','IS103','2025-2',4.5),
    -- Felipe: perdió Matemáticas I en 2025-2 (luego quedará INACTIVO)
    ('ISC2025102','IS101','2025-2',2.5)
) AS v(e, a, p, nota);

-- =============================================================================
-- 6. Período 2026-1: se simula con las funciones del sistema
-- =============================================================================
UPDATE academico.periodo_academico SET es_vigente = (codigo = '2026-1');

INSERT INTO academico.grupo (asignatura_id, periodo_id, numero, capacidad, docente_id, estado)
SELECT pg_temp.asig(v.a), pg_temp.per('2026-1'), 1, v.cap, pg_temp.doc(v.d), 'OFERTADO'
FROM (VALUES ('IS101','10001',30), ('IS201','10001',30),
             ('IS102','10002',30), ('IS202','10002',30),
             ('IS203','10003',30), ('IS302','10003',25),
             ('IS103','10005',30), ('IS204','10005',30),
             ('IS301','10004',25),
             ('II101','10006',35)) AS v(a, d, cap);

-- Matrículas 2026-1
SELECT pg_temp.inscribir(v.e, v.a)
FROM (VALUES
    ('ISC2026001','IS101'), ('ISC2026001','IS102'), ('ISC2026001','IS103'),   -- Bruno
    ('ISC2026002','IS101'), ('ISC2026002','IS102'), ('ISC2026002','IS103'),   -- Camila
    ('ISC2026003','IS101'), ('ISC2026003','IS102'), ('ISC2026003','IS103'),   -- Hernán
    ('ISC2026004','IS101'), ('ISC2026004','IS102'), ('ISC2026004','IS103'),   -- Isabel
    ('ISC2026005','IS101'), ('ISC2026005','IS102'), ('ISC2026005','IS103'),   -- Juan
    ('IIN2026001','IS101'), ('IIN2026001','II101'),                           -- Gabriela (Industrial)
    ('ISC2025101','IS201'), ('ISC2025101','IS202'), ('ISC2025101','IS203'), ('ISC2025101','IS204'), -- David
    ('ISC2025001','IS301'), ('ISC2025001','IS302'),                           -- Elena
    ('ISC2025002','IS301'), ('ISC2025002','IS302'),                           -- Karen
    ('ISC2025003','IS301'), ('ISC2025003','IS302')                            -- Luis
) AS v(e, a);

-- Calificaciones 2026-1 (alimentan el historial académico vía trigger)
SELECT matricula.fn_calificar(pg_temp.mat(v.e, v.a), v.nota)
FROM (VALUES
    ('ISC2026001','IS101',4.0), ('ISC2026001','IS102',4.4), ('ISC2026001','IS103',4.8),
    ('ISC2026002','IS101',4.0), ('ISC2026002','IS102',2.1), ('ISC2026002','IS103',3.5),  -- Camila pierde Programación I
    ('ISC2026003','IS101',3.0), ('ISC2026003','IS102',3.1), ('ISC2026003','IS103',3.2),
    ('ISC2026004','IS101',3.9), ('ISC2026004','IS102',4.1), ('ISC2026004','IS103',4.0),
    ('ISC2026005','IS101',3.4), ('ISC2026005','IS102',3.6), ('ISC2026005','IS103',4.2),
    ('IIN2026001','IS101',3.7), ('IIN2026001','II101',4.0),
    ('ISC2025101','IS201',3.9), ('ISC2025101','IS202',4.0), ('ISC2025101','IS203',3.5), ('ISC2025101','IS204',4.1),
    ('ISC2025001','IS301',4.4), ('ISC2025001','IS302',4.0),
    ('ISC2025002','IS301',3.8), ('ISC2025002','IS302',3.3),
    ('ISC2025003','IS301',3.2), ('ISC2025003','IS302',3.0)
) AS v(e, a, nota);

-- Cierre de 2026-1 y apertura de 2026-2
UPDATE academico.grupo SET estado = 'CERRADO' WHERE periodo_id = pg_temp.per('2026-1');
UPDATE academico.periodo_academico SET es_vigente = false WHERE es_vigente;
UPDATE academico.periodo_academico SET es_vigente = true  WHERE codigo = '2026-2';

-- Novedades administrativas
UPDATE estudiantes.estudiante SET max_creditos = 8      WHERE codigo = 'ISC2026003';  -- Hernán: tope reducido por bajo rendimiento
UPDATE estudiantes.estudiante SET estado = 'INACTIVO'   WHERE codigo = 'ISC2025102';  -- Felipe

-- =============================================================================
-- 7. Período 2026-2 (VIGENTE): oferta
-- =============================================================================
INSERT INTO academico.grupo (asignatura_id, periodo_id, numero, capacidad, docente_id, estado)
SELECT pg_temp.asig(v.a), pg_temp.per('2026-2'), v.num, v.cap, pg_temp.doc(v.d), v.estado
FROM (VALUES
    ('IS101', 1, 30, '10001', 'OFERTADO'),
    ('IS101', 2, 25, NULL,    'PLANEADO'),   -- grupo sin docente: no se puede ofertar todavía
    ('IS201', 1, 30, '10001', 'OFERTADO'),
    ('IS102', 1, 30, '10002', 'OFERTADO'),
    ('IS202', 1, 30, '10002', 'OFERTADO'),
    ('IS103', 1, 40, '10003', 'OFERTADO'),
    ('IS302', 1, 25, '10003', 'OFERTADO'),
    ('IS204', 1, 30, '10005', 'OFERTADO'),
    ('IS402', 1, 20, '10005', 'OFERTADO'),
    ('IS301', 1, 25, '10004', 'OFERTADO'),
    ('IS401', 1,  2, '10004', 'OFERTADO'),   -- grupo pequeño: quedará LLENO
    ('II101', 1, 35, '10006', 'OFERTADO')
) AS v(a, num, cap, d, estado);

-- Período futuro 2027-1: ya tiene un grupo creado (no se puede matricular aún)
INSERT INTO academico.grupo (asignatura_id, periodo_id, numero, capacidad, docente_id, estado)
VALUES (pg_temp.asig('IS101'), pg_temp.per('2027-1'), 1, 30, pg_temp.doc('10006'), 'OFERTADO');

-- =============================================================================
-- 8. Período 2026-2: actividad de los estudiantes (distintos estados)
-- =============================================================================
-- Ana (nueva): matricula todo el primer semestre
SELECT pg_temp.inscribir('ISC2026101', 'IS101');
SELECT pg_temp.inscribir('ISC2026101', 'IS102');
SELECT pg_temp.inscribir('ISC2026101', 'IS103');

-- Bruno: matricula IS201 e IS202; IS204 solo queda disponibilizada
SELECT pg_temp.inscribir('ISC2026001', 'IS201');
SELECT pg_temp.inscribir('ISC2026001', 'IS202');
SELECT matricula.fn_disponibilizar(pg_temp.est('ISC2026001'), pg_temp.asig('IS204'));

-- Camila: repite Programación I, matricula Matemáticas II y luego la cancela
SELECT pg_temp.inscribir('ISC2026002', 'IS102');
SELECT pg_temp.inscribir('ISC2026002', 'IS201');
SELECT matricula.fn_cancelar(pg_temp.mat('ISC2026002', 'IS201'));

-- David: tercer semestre
SELECT pg_temp.inscribir('ISC2025101', 'IS301');
SELECT pg_temp.inscribir('ISC2025101', 'IS302');

-- Elena y Karen llenan Bases de Datos (capacidad 2)
SELECT pg_temp.inscribir('ISC2025001', 'IS401');
SELECT pg_temp.inscribir('ISC2025001', 'IS402');
SELECT pg_temp.inscribir('ISC2025002', 'IS401');

-- Luis: disponibiliza Bases de Datos pero aún no matricula (grupo ya lleno)
SELECT matricula.fn_disponibilizar(pg_temp.est('ISC2025003'), pg_temp.asig('IS401'));

-- Hernán (tope 8 créditos): queda justo en 8 créditos
SELECT pg_temp.inscribir('ISC2026003', 'IS201');
SELECT pg_temp.inscribir('ISC2026003', 'IS202');
SELECT matricula.fn_disponibilizar(pg_temp.est('ISC2026003'), pg_temp.asig('IS204'));

-- Juan: solo disponibiliza
SELECT matricula.fn_disponibilizar(pg_temp.est('ISC2026005'), pg_temp.asig('IS201'));

-- Gabriela (Industrial): matricula Matemáticas II (está en su plan)
SELECT pg_temp.inscribir('IIN2026001', 'IS201');

-- Isabel: sin actividad en 2026-2.  Felipe: INACTIVO.

COMMIT;

\echo '>> 05 listo: datos de prueba cargados.'
