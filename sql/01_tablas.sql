-- =============================================================================
-- 01_tablas.sql  —  Ejecutar como app_owner
--   psql -U app_owner -d matricula_utp -f sql/01_tablas.sql
--
-- Crea todas las tablas con sus llaves primarias, foráneas y restricciones.
-- Convención de nombres de restricciones (vista en clase):
--   pk_<tabla>, fk_<tabla>_<referencia>, uq_<tabla>_<campo>, chk_<tabla>_<campo>
-- =============================================================================
\set ON_ERROR_STOP on
SET client_min_messages = warning;

-- Ninguna función nueva de app_owner será ejecutable por PUBLIC por defecto.
ALTER DEFAULT PRIVILEGES REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

BEGIN;

-- =============================================================================
-- SCHEMA academico
-- =============================================================================
CREATE TABLE academico.programa (
    programa_id  integer      GENERATED ALWAYS AS IDENTITY,
    codigo       varchar(10)  NOT NULL,
    nombre       varchar(120) NOT NULL,
    facultad     varchar(120) NOT NULL,
    CONSTRAINT pk_programa         PRIMARY KEY (programa_id),
    CONSTRAINT uq_programa_codigo  UNIQUE (codigo),
    CONSTRAINT uq_programa_nombre  UNIQUE (nombre)
);

CREATE TABLE academico.plan_estudio (
    plan_id      integer     GENERATED ALWAYS AS IDENTITY,
    programa_id  integer     NOT NULL,
    codigo       varchar(20) NOT NULL,
    anio_inicio  smallint    NOT NULL,
    vigente      boolean     NOT NULL DEFAULT true,
    CONSTRAINT pk_plan_estudio           PRIMARY KEY (plan_id),
    CONSTRAINT uq_plan_estudio_codigo    UNIQUE (codigo),
    CONSTRAINT fk_plan_estudio_programa  FOREIGN KEY (programa_id)
        REFERENCES academico.programa (programa_id),
    CONSTRAINT chk_plan_estudio_anio     CHECK (anio_inicio BETWEEN 1990 AND 2100)
);

CREATE TABLE academico.asignatura (
    asignatura_id  integer      GENERATED ALWAYS AS IDENTITY,
    codigo         varchar(10)  NOT NULL,
    nombre         varchar(120) NOT NULL,
    creditos       smallint     NOT NULL,
    CONSTRAINT pk_asignatura           PRIMARY KEY (asignatura_id),
    CONSTRAINT uq_asignatura_codigo    UNIQUE (codigo),
    CONSTRAINT chk_asignatura_creditos CHECK (creditos BETWEEN 1 AND 10)
);

-- Qué asignaturas componen cada plan de estudios y en qué semestre se sugieren.
CREATE TABLE academico.plan_asignatura (
    plan_id        integer  NOT NULL,
    asignatura_id  integer  NOT NULL,
    semestre       smallint NOT NULL,
    CONSTRAINT pk_plan_asignatura            PRIMARY KEY (plan_id, asignatura_id),
    CONSTRAINT fk_plan_asignatura_plan       FOREIGN KEY (plan_id)
        REFERENCES academico.plan_estudio (plan_id),
    CONSTRAINT fk_plan_asignatura_asignatura FOREIGN KEY (asignatura_id)
        REFERENCES academico.asignatura (asignatura_id),
    CONSTRAINT chk_plan_asignatura_semestre  CHECK (semestre BETWEEN 1 AND 10)
);

-- Relación N:M de la asignatura consigo misma: "asignatura requiere prerrequisito".
CREATE TABLE academico.prerrequisito (
    asignatura_id     integer NOT NULL,
    prerrequisito_id  integer NOT NULL,
    CONSTRAINT pk_prerrequisito            PRIMARY KEY (asignatura_id, prerrequisito_id),
    CONSTRAINT fk_prerrequisito_asignatura FOREIGN KEY (asignatura_id)
        REFERENCES academico.asignatura (asignatura_id),
    CONSTRAINT fk_prerrequisito_requisito  FOREIGN KEY (prerrequisito_id)
        REFERENCES academico.asignatura (asignatura_id),
    CONSTRAINT chk_prerrequisito_distinto  CHECK (asignatura_id <> prerrequisito_id)
);

CREATE TABLE academico.periodo_academico (
    periodo_id                integer     GENERATED ALWAYS AS IDENTITY,
    codigo                    varchar(10) NOT NULL,
    fecha_inicio              date        NOT NULL,
    fecha_fin                 date        NOT NULL,
    fecha_limite_cancelacion  date        NOT NULL,
    es_vigente                boolean     NOT NULL DEFAULT false,
    CONSTRAINT pk_periodo_academico             PRIMARY KEY (periodo_id),
    CONSTRAINT uq_periodo_academico_codigo      UNIQUE (codigo),
    CONSTRAINT chk_periodo_academico_codigo     CHECK (codigo ~ '^[0-9]{4}-[12]$'),
    CONSTRAINT chk_periodo_academico_fechas     CHECK (fecha_fin > fecha_inicio),
    CONSTRAINT chk_periodo_academico_cancelacion
        CHECK (fecha_limite_cancelacion BETWEEN fecha_inicio AND fecha_fin)
);
-- Solo puede existir UN período vigente (índice único parcial).
CREATE UNIQUE INDEX uq_periodo_academico_un_vigente
    ON academico.periodo_academico (es_vigente) WHERE es_vigente;

-- =============================================================================
-- SCHEMA docentes
-- =============================================================================
CREATE TABLE docentes.docente (
    docente_id          integer      GENERATED ALWAYS AS IDENTITY,
    documento           varchar(20)  NOT NULL,
    nombres             varchar(60)  NOT NULL,
    apellidos           varchar(60)  NOT NULL,
    email               varchar(150) NOT NULL,
    tipo_vinculacion    varchar(12)  NOT NULL,
    activo              boolean      NOT NULL DEFAULT true,
    max_grupos_periodo  smallint     NOT NULL DEFAULT 2,
    CONSTRAINT pk_docente               PRIMARY KEY (docente_id),
    CONSTRAINT uq_docente_documento     UNIQUE (documento),
    CONSTRAINT uq_docente_email         UNIQUE (email),
    CONSTRAINT chk_docente_email        CHECK (email LIKE '%_@_%'),
    CONSTRAINT chk_docente_vinculacion  CHECK (tipo_vinculacion IN ('PLANTA', 'OCASIONAL', 'CATEDRA')),
    CONSTRAINT chk_docente_max_grupos   CHECK (max_grupos_periodo BETWEEN 1 AND 4)
);

-- Asignaturas que cada docente está habilitado para dictar (N:M).
CREATE TABLE docentes.docente_asignatura (
    docente_id     integer NOT NULL,
    asignatura_id  integer NOT NULL,
    CONSTRAINT pk_docente_asignatura            PRIMARY KEY (docente_id, asignatura_id),
    CONSTRAINT fk_docente_asignatura_docente    FOREIGN KEY (docente_id)
        REFERENCES docentes.docente (docente_id),
    CONSTRAINT fk_docente_asignatura_asignatura FOREIGN KEY (asignatura_id)
        REFERENCES academico.asignatura (asignatura_id)
);

-- =============================================================================
-- Grupo (schema academico; se crea aquí porque referencia a docentes.docente)
-- =============================================================================
CREATE TABLE academico.grupo (
    grupo_id       integer     GENERATED ALWAYS AS IDENTITY,
    asignatura_id  integer     NOT NULL,
    periodo_id     integer     NOT NULL,
    numero         smallint    NOT NULL,
    capacidad      smallint    NOT NULL,
    docente_id     integer,
    estado         varchar(10) NOT NULL DEFAULT 'PLANEADO',
    CONSTRAINT pk_grupo                      PRIMARY KEY (grupo_id),
    CONSTRAINT uq_grupo_asignatura_periodo_numero UNIQUE (asignatura_id, periodo_id, numero),
    -- Clave candidata usada por la FK compuesta de matricula (garantiza coherencia).
    CONSTRAINT uq_grupo_clave_matricula      UNIQUE (grupo_id, asignatura_id, periodo_id),
    CONSTRAINT fk_grupo_asignatura           FOREIGN KEY (asignatura_id)
        REFERENCES academico.asignatura (asignatura_id),
    CONSTRAINT fk_grupo_periodo              FOREIGN KEY (periodo_id)
        REFERENCES academico.periodo_academico (periodo_id),
    CONSTRAINT fk_grupo_docente              FOREIGN KEY (docente_id)
        REFERENCES docentes.docente (docente_id),
    CONSTRAINT chk_grupo_numero              CHECK (numero >= 1),
    CONSTRAINT chk_grupo_capacidad           CHECK (capacidad BETWEEN 1 AND 60),
    CONSTRAINT chk_grupo_estado              CHECK (estado IN ('PLANEADO', 'OFERTADO', 'CERRADO')),
    -- RN-06: un grupo no puede ofertarse (ni cerrarse) sin docente asignado.
    CONSTRAINT chk_grupo_ofertado_con_docente CHECK (estado = 'PLANEADO' OR docente_id IS NOT NULL)
);
CREATE INDEX idx_grupo_docente_periodo ON academico.grupo (docente_id, periodo_id);
CREATE INDEX idx_grupo_periodo         ON academico.grupo (periodo_id);

-- =============================================================================
-- SCHEMA estudiantes
-- =============================================================================
CREATE TABLE estudiantes.estudiante (
    estudiante_id  integer      GENERATED ALWAYS AS IDENTITY,
    codigo         varchar(15)  NOT NULL,
    documento      varchar(20)  NOT NULL,
    nombres        varchar(60)  NOT NULL,
    apellidos      varchar(60)  NOT NULL,
    email          varchar(150) NOT NULL,
    plan_id        integer      NOT NULL,
    estado         varchar(10)  NOT NULL DEFAULT 'ACTIVO',
    max_creditos   smallint     NOT NULL DEFAULT 20,
    fecha_ingreso  date         NOT NULL DEFAULT current_date,
    CONSTRAINT pk_estudiante              PRIMARY KEY (estudiante_id),
    CONSTRAINT uq_estudiante_codigo       UNIQUE (codigo),
    CONSTRAINT uq_estudiante_documento    UNIQUE (documento),
    CONSTRAINT uq_estudiante_email        UNIQUE (email),
    CONSTRAINT fk_estudiante_plan         FOREIGN KEY (plan_id)
        REFERENCES academico.plan_estudio (plan_id),
    CONSTRAINT chk_estudiante_email       CHECK (email LIKE '%_@_%'),
    CONSTRAINT chk_estudiante_estado      CHECK (estado IN ('ACTIVO', 'INACTIVO', 'GRADUADO')),
    CONSTRAINT chk_estudiante_max_creditos CHECK (max_creditos BETWEEN 1 AND 25)
);
CREATE INDEX idx_estudiante_plan ON estudiantes.estudiante (plan_id);

-- Notas definitivas de asignaturas cursadas (alimenta la validación de prerrequisitos).
CREATE TABLE estudiantes.historial_academico (
    historial_id   integer      GENERATED ALWAYS AS IDENTITY,
    estudiante_id  integer      NOT NULL,
    asignatura_id  integer      NOT NULL,
    periodo_id     integer      NOT NULL,
    nota           numeric(2,1) NOT NULL,
    aprobada       boolean      GENERATED ALWAYS AS (nota >= 3.0) STORED,
    CONSTRAINT pk_historial_academico      PRIMARY KEY (historial_id),
    CONSTRAINT uq_historial_academico_estudiante_asignatura_periodo
        UNIQUE (estudiante_id, asignatura_id, periodo_id),
    CONSTRAINT fk_historial_academico_estudiante FOREIGN KEY (estudiante_id)
        REFERENCES estudiantes.estudiante (estudiante_id),
    CONSTRAINT fk_historial_academico_asignatura FOREIGN KEY (asignatura_id)
        REFERENCES academico.asignatura (asignatura_id),
    CONSTRAINT fk_historial_academico_periodo    FOREIGN KEY (periodo_id)
        REFERENCES academico.periodo_academico (periodo_id),
    CONSTRAINT chk_historial_academico_nota CHECK (nota BETWEEN 0 AND 5)
);
CREATE INDEX idx_historial_estudiante_asignatura
    ON estudiantes.historial_academico (estudiante_id, asignatura_id);

-- =============================================================================
-- SCHEMA matricula
-- =============================================================================
-- Paso previo obligatorio: el estudiante "disponibiliza" la asignatura en el período.
CREATE TABLE matricula.disponibilidad (
    disponibilidad_id  integer     GENERATED ALWAYS AS IDENTITY,
    estudiante_id      integer     NOT NULL,
    asignatura_id      integer     NOT NULL,
    periodo_id         integer     NOT NULL,
    fecha              timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT pk_disponibilidad PRIMARY KEY (disponibilidad_id),
    CONSTRAINT uq_disponibilidad_estudiante_asignatura_periodo
        UNIQUE (estudiante_id, asignatura_id, periodo_id),
    CONSTRAINT fk_disponibilidad_estudiante FOREIGN KEY (estudiante_id)
        REFERENCES estudiantes.estudiante (estudiante_id),
    CONSTRAINT fk_disponibilidad_asignatura FOREIGN KEY (asignatura_id)
        REFERENCES academico.asignatura (asignatura_id),
    CONSTRAINT fk_disponibilidad_periodo    FOREIGN KEY (periodo_id)
        REFERENCES academico.periodo_academico (periodo_id)
);

CREATE TABLE matricula.matricula (
    matricula_id       integer      GENERATED ALWAYS AS IDENTITY,
    estudiante_id      integer      NOT NULL,
    grupo_id           integer      NOT NULL,
    asignatura_id      integer      NOT NULL,  -- se llena automáticamente desde el grupo (trigger)
    periodo_id         integer      NOT NULL,  -- se llena automáticamente desde el grupo (trigger)
    estado             varchar(12)  NOT NULL DEFAULT 'MATRICULADA',
    fecha_matricula    timestamptz  NOT NULL DEFAULT now(),
    fecha_cancelacion  timestamptz,
    nota               numeric(2,1),
    CONSTRAINT pk_matricula PRIMARY KEY (matricula_id),
    -- RN-11: una sola matrícula por estudiante, asignatura y período
    -- (una matrícula cancelada no puede volver a matricularse en el mismo período).
    CONSTRAINT uq_matricula_estudiante_asignatura_periodo
        UNIQUE (estudiante_id, asignatura_id, periodo_id),
    -- La asignatura y el período deben ser los del grupo.
    CONSTRAINT fk_matricula_grupo FOREIGN KEY (grupo_id, asignatura_id, periodo_id)
        REFERENCES academico.grupo (grupo_id, asignatura_id, periodo_id),
    -- RN-10: no se puede matricular lo que no se disponibilizó.
    CONSTRAINT fk_matricula_disponibilidad FOREIGN KEY (estudiante_id, asignatura_id, periodo_id)
        REFERENCES matricula.disponibilidad (estudiante_id, asignatura_id, periodo_id),
    CONSTRAINT chk_matricula_estado CHECK (estado IN ('MATRICULADA', 'CANCELADA')),
    CONSTRAINT chk_matricula_cancelacion
        CHECK ((estado = 'CANCELADA') = (fecha_cancelacion IS NOT NULL)),
    CONSTRAINT chk_matricula_nota CHECK (nota IS NULL OR nota BETWEEN 0 AND 5),
    CONSTRAINT chk_matricula_nota_solo_activa CHECK (estado = 'MATRICULADA' OR nota IS NULL)
);
CREATE INDEX idx_matricula_grupo_activa
    ON matricula.matricula (grupo_id) WHERE estado = 'MATRICULADA';
CREATE INDEX idx_matricula_estudiante_periodo
    ON matricula.matricula (estudiante_id, periodo_id);

-- Bitácora de cambios en las matrículas (se llena con triggers).
CREATE TABLE matricula.auditoria_matricula (
    auditoria_id     bigint       GENERATED ALWAYS AS IDENTITY,
    matricula_id     integer      NOT NULL,
    accion           varchar(12)  NOT NULL,
    estado_anterior  varchar(12),
    estado_nuevo     varchar(12),
    nota_anterior    numeric(2,1),
    nota_nueva       numeric(2,1),
    usuario          name         NOT NULL DEFAULT session_user,
    fecha            timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT pk_auditoria_matricula PRIMARY KEY (auditoria_id),
    CONSTRAINT chk_auditoria_matricula_accion
        CHECK (accion IN ('MATRICULA', 'CANCELACION', 'CALIFICACION'))
);

-- =============================================================================
-- Comentarios (fuente del diccionario de datos)
-- =============================================================================
COMMENT ON SCHEMA academico   IS 'Catálogo académico: programas, planes, asignaturas, prerrequisitos, períodos y grupos ofertados.';
COMMENT ON SCHEMA docentes    IS 'Información del personal docente y las asignaturas que puede dictar.';
COMMENT ON SCHEMA estudiantes IS 'Información de estudiantes y su historial académico.';
COMMENT ON SCHEMA matricula   IS 'Procesos transaccionales: disponibilidad, matrícula, cancelación, calificación y auditoría.';
COMMENT ON SCHEMA reportes    IS 'Solo vistas de resumen para usuarios de BI que no conocen la estructura interna.';

COMMENT ON TABLE academico.programa IS 'Programas académicos de la universidad.';
COMMENT ON COLUMN academico.programa.codigo IS 'Código corto del programa (ej. ISC).';
COMMENT ON COLUMN academico.programa.facultad IS 'Facultad a la que pertenece el programa.';

COMMENT ON TABLE academico.plan_estudio IS 'Versiones del plan de estudios de cada programa.';
COMMENT ON COLUMN academico.plan_estudio.anio_inicio IS 'Año desde el que rige el plan.';
COMMENT ON COLUMN academico.plan_estudio.vigente IS 'Indica si el plan sigue recibiendo estudiantes.';

COMMENT ON TABLE academico.asignatura IS 'Asignaturas (materias) del catálogo institucional.';
COMMENT ON COLUMN academico.asignatura.creditos IS 'Créditos académicos (1 a 10).';

COMMENT ON TABLE academico.plan_asignatura IS 'Asignaturas que forman parte de cada plan de estudios.';
COMMENT ON COLUMN academico.plan_asignatura.semestre IS 'Semestre sugerido dentro del plan (1 a 10).';

COMMENT ON TABLE academico.prerrequisito IS 'Prerrequisitos: asignatura_id requiere haber aprobado prerrequisito_id.';

COMMENT ON TABLE academico.periodo_academico IS 'Períodos académicos (semestres). Solo uno puede estar vigente.';
COMMENT ON COLUMN academico.periodo_academico.codigo IS 'Formato AAAA-S, ej. 2026-2.';
COMMENT ON COLUMN academico.periodo_academico.fecha_limite_cancelacion IS 'Último día en que se permite cancelar asignaturas.';
COMMENT ON COLUMN academico.periodo_academico.es_vigente IS 'TRUE para el único período en el que se puede disponibilizar y matricular.';

COMMENT ON TABLE academico.grupo IS 'Grupos ofertados de una asignatura en un período.';
COMMENT ON COLUMN academico.grupo.numero IS 'Número del grupo dentro de la asignatura y período (1, 2, ...).';
COMMENT ON COLUMN academico.grupo.capacidad IS 'Cupo máximo de estudiantes.';
COMMENT ON COLUMN academico.grupo.docente_id IS 'Docente asignado (obligatorio para ofertar).';
COMMENT ON COLUMN academico.grupo.estado IS 'PLANEADO (sin ofertar), OFERTADO (abierto a matrícula) o CERRADO (período terminado).';

COMMENT ON TABLE docentes.docente IS 'Docentes de la universidad.';
COMMENT ON COLUMN docentes.docente.tipo_vinculacion IS 'PLANTA, OCASIONAL o CATEDRA.';
COMMENT ON COLUMN docentes.docente.activo IS 'Solo docentes activos pueden recibir grupos.';
COMMENT ON COLUMN docentes.docente.max_grupos_periodo IS 'Número máximo de grupos que puede tener por período.';

COMMENT ON TABLE docentes.docente_asignatura IS 'Asignaturas que cada docente está habilitado para dictar.';

COMMENT ON TABLE estudiantes.estudiante IS 'Estudiantes y el plan de estudios al que pertenecen.';
COMMENT ON COLUMN estudiantes.estudiante.codigo IS 'Código estudiantil.';
COMMENT ON COLUMN estudiantes.estudiante.estado IS 'ACTIVO (puede matricular), INACTIVO o GRADUADO.';
COMMENT ON COLUMN estudiantes.estudiante.max_creditos IS 'Tope de créditos que puede matricular por período.';

COMMENT ON TABLE estudiantes.historial_academico IS 'Notas definitivas por asignatura y período.';
COMMENT ON COLUMN estudiantes.historial_academico.nota IS 'Nota definitiva de 0.0 a 5.0.';
COMMENT ON COLUMN estudiantes.historial_academico.aprobada IS 'Calculada: TRUE si la nota es mayor o igual a 3.0.';

COMMENT ON TABLE matricula.disponibilidad IS 'Asignaturas que el estudiante disponibilizó (habilitó) en un período. Requisito para matricular.';
COMMENT ON TABLE matricula.matricula IS 'Matrícula de un estudiante en un grupo. No se elimina: se cancela.';
COMMENT ON COLUMN matricula.matricula.estado IS 'MATRICULADA o CANCELADA.';
COMMENT ON COLUMN matricula.matricula.fecha_cancelacion IS 'Se llena automáticamente al cancelar.';
COMMENT ON COLUMN matricula.matricula.nota IS 'Nota definitiva asignada por el docente (0.0 a 5.0).';
COMMENT ON TABLE matricula.auditoria_matricula IS 'Bitácora automática de matrículas, cancelaciones y calificaciones.';
COMMENT ON COLUMN matricula.auditoria_matricula.usuario IS 'Usuario real de la sesión que hizo el cambio.';

COMMIT;

\echo '>> 01 listo: tablas y restricciones creadas.'
