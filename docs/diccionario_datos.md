# Diccionario de datos – matricula_utp

> Generado automáticamente desde el catálogo de PostgreSQL con `scripts/generar_diccionario.sql`.
> Convenciones: `pk_` llave primaria, `fk_` llave foránea, `uq_` única, `chk_` check.

## `academico.asignatura`

Asignaturas (materias) del catálogo institucional.

| Columna | Tipo | ¿Nulo? | Valor por defecto | Descripción |
|---|---|---|---|---|
| `asignatura_id` | integer | No | identidad (autoincremental) | Llave primaria. |
| `codigo` | character varying(10) | No |  |  |
| `nombre` | character varying(120) | No |  |  |
| `creditos` | smallint | No |  | Créditos académicos (1 a 10). |

**Restricciones**

| Nombre | Tipo | Definición |
|---|---|---|
| `pk_asignatura` | Llave primaria | `PRIMARY KEY (asignatura_id)` |
| `uq_asignatura_codigo` | Única | `UNIQUE (codigo)` |
| `chk_asignatura_creditos` | Check | `CHECK (((creditos >= 1) AND (creditos <= 10)))` |

## `academico.grupo`

Grupos ofertados de una asignatura en un período.

| Columna | Tipo | ¿Nulo? | Valor por defecto | Descripción |
|---|---|---|---|---|
| `grupo_id` | integer | No | identidad (autoincremental) | Llave primaria. |
| `asignatura_id` | integer | No |  | Referencia a `academico.asignatura`. |
| `periodo_id` | integer | No |  | Referencia a `academico.periodo_academico`. |
| `numero` | smallint | No |  | Número del grupo dentro de la asignatura y período (1, 2, ...). |
| `capacidad` | smallint | No |  | Cupo máximo de estudiantes. |
| `docente_id` | integer | Sí |  | Docente asignado (obligatorio para ofertar). |
| `estado` | character varying(10) | No | `'PLANEADO'::character varying` | PLANEADO (sin ofertar), OFERTADO (abierto a matrícula) o CERRADO (período terminado). |

**Restricciones**

| Nombre | Tipo | Definición |
|---|---|---|
| `pk_grupo` | Llave primaria | `PRIMARY KEY (grupo_id)` |
| `fk_grupo_asignatura` | Llave foránea | `FOREIGN KEY (asignatura_id) REFERENCES academico.asignatura(asignatura_id)` |
| `fk_grupo_docente` | Llave foránea | `FOREIGN KEY (docente_id) REFERENCES docentes.docente(docente_id)` |
| `fk_grupo_periodo` | Llave foránea | `FOREIGN KEY (periodo_id) REFERENCES academico.periodo_academico(periodo_id)` |
| `uq_grupo_asignatura_periodo_numero` | Única | `UNIQUE (asignatura_id, periodo_id, numero)` |
| `uq_grupo_clave_matricula` | Única | `UNIQUE (grupo_id, asignatura_id, periodo_id)` |
| `chk_grupo_capacidad` | Check | `CHECK (((capacidad >= 1) AND (capacidad <= 60)))` |
| `chk_grupo_estado` | Check | `CHECK (((estado)::text = ANY ((ARRAY['PLANEADO'::character varying, 'OFERTADO'::character varying, 'CERRADO'::character varying])::text[])))` |
| `chk_grupo_numero` | Check | `CHECK ((numero >= 1))` |
| `chk_grupo_ofertado_con_docente` | Check | `CHECK ((((estado)::text = 'PLANEADO'::text) OR (docente_id IS NOT NULL)))` |

**Índices adicionales**

| Nombre | Definición |
|---|---|
| `idx_grupo_docente_periodo` | `CREATE INDEX idx_grupo_docente_periodo ON academico.grupo USING btree (docente_id, periodo_id)` |
| `idx_grupo_periodo` | `CREATE INDEX idx_grupo_periodo ON academico.grupo USING btree (periodo_id)` |

## `academico.periodo_academico`

Períodos académicos (semestres). Solo uno puede estar vigente.

| Columna | Tipo | ¿Nulo? | Valor por defecto | Descripción |
|---|---|---|---|---|
| `periodo_id` | integer | No | identidad (autoincremental) | Llave primaria. |
| `codigo` | character varying(10) | No |  | Formato AAAA-S, ej. 2026-2. |
| `fecha_inicio` | date | No |  |  |
| `fecha_fin` | date | No |  |  |
| `fecha_limite_cancelacion` | date | No |  | Último día en que se permite cancelar asignaturas. |
| `es_vigente` | boolean | No | `false` | TRUE para el único período en el que se puede disponibilizar y matricular. |

**Restricciones**

| Nombre | Tipo | Definición |
|---|---|---|
| `pk_periodo_academico` | Llave primaria | `PRIMARY KEY (periodo_id)` |
| `uq_periodo_academico_codigo` | Única | `UNIQUE (codigo)` |
| `chk_periodo_academico_cancelacion` | Check | `CHECK (((fecha_limite_cancelacion >= fecha_inicio) AND (fecha_limite_cancelacion <= fecha_fin)))` |
| `chk_periodo_academico_codigo` | Check | `CHECK (((codigo)::text ~ '^[0-9]{4}-[12]$'::text))` |
| `chk_periodo_academico_fechas` | Check | `CHECK ((fecha_fin > fecha_inicio))` |

**Índices adicionales**

| Nombre | Definición |
|---|---|
| `uq_periodo_academico_un_vigente` | `CREATE UNIQUE INDEX uq_periodo_academico_un_vigente ON academico.periodo_academico USING btree (es_vigente) WHERE es_vigente` |

## `academico.plan_asignatura`

Asignaturas que forman parte de cada plan de estudios.

| Columna | Tipo | ¿Nulo? | Valor por defecto | Descripción |
|---|---|---|---|---|
| `plan_id` | integer | No |  | Llave primaria. Referencia a `academico.plan_estudio`. |
| `asignatura_id` | integer | No |  | Llave primaria. Referencia a `academico.asignatura`. |
| `semestre` | smallint | No |  | Semestre sugerido dentro del plan (1 a 10). |

**Restricciones**

| Nombre | Tipo | Definición |
|---|---|---|
| `pk_plan_asignatura` | Llave primaria | `PRIMARY KEY (plan_id, asignatura_id)` |
| `fk_plan_asignatura_asignatura` | Llave foránea | `FOREIGN KEY (asignatura_id) REFERENCES academico.asignatura(asignatura_id)` |
| `fk_plan_asignatura_plan` | Llave foránea | `FOREIGN KEY (plan_id) REFERENCES academico.plan_estudio(plan_id)` |
| `chk_plan_asignatura_semestre` | Check | `CHECK (((semestre >= 1) AND (semestre <= 10)))` |

## `academico.plan_estudio`

Versiones del plan de estudios de cada programa.

| Columna | Tipo | ¿Nulo? | Valor por defecto | Descripción |
|---|---|---|---|---|
| `plan_id` | integer | No | identidad (autoincremental) | Llave primaria. |
| `programa_id` | integer | No |  | Referencia a `academico.programa`. |
| `codigo` | character varying(20) | No |  |  |
| `anio_inicio` | smallint | No |  | Año desde el que rige el plan. |
| `vigente` | boolean | No | `true` | Indica si el plan sigue recibiendo estudiantes. |

**Restricciones**

| Nombre | Tipo | Definición |
|---|---|---|
| `pk_plan_estudio` | Llave primaria | `PRIMARY KEY (plan_id)` |
| `fk_plan_estudio_programa` | Llave foránea | `FOREIGN KEY (programa_id) REFERENCES academico.programa(programa_id)` |
| `uq_plan_estudio_codigo` | Única | `UNIQUE (codigo)` |
| `chk_plan_estudio_anio` | Check | `CHECK (((anio_inicio >= 1990) AND (anio_inicio <= 2100)))` |

## `academico.prerrequisito`

Prerrequisitos: asignatura_id requiere haber aprobado prerrequisito_id.

| Columna | Tipo | ¿Nulo? | Valor por defecto | Descripción |
|---|---|---|---|---|
| `asignatura_id` | integer | No |  | Llave primaria. Referencia a `academico.asignatura`. |
| `prerrequisito_id` | integer | No |  | Llave primaria. Referencia a `academico.asignatura`. |

**Restricciones**

| Nombre | Tipo | Definición |
|---|---|---|
| `pk_prerrequisito` | Llave primaria | `PRIMARY KEY (asignatura_id, prerrequisito_id)` |
| `fk_prerrequisito_asignatura` | Llave foránea | `FOREIGN KEY (asignatura_id) REFERENCES academico.asignatura(asignatura_id)` |
| `fk_prerrequisito_requisito` | Llave foránea | `FOREIGN KEY (prerrequisito_id) REFERENCES academico.asignatura(asignatura_id)` |
| `chk_prerrequisito_distinto` | Check | `CHECK ((asignatura_id <> prerrequisito_id))` |

## `academico.programa`

Programas académicos de la universidad.

| Columna | Tipo | ¿Nulo? | Valor por defecto | Descripción |
|---|---|---|---|---|
| `programa_id` | integer | No | identidad (autoincremental) | Llave primaria. |
| `codigo` | character varying(10) | No |  | Código corto del programa (ej. ISC). |
| `nombre` | character varying(120) | No |  |  |
| `facultad` | character varying(120) | No |  | Facultad a la que pertenece el programa. |

**Restricciones**

| Nombre | Tipo | Definición |
|---|---|---|
| `pk_programa` | Llave primaria | `PRIMARY KEY (programa_id)` |
| `uq_programa_codigo` | Única | `UNIQUE (codigo)` |
| `uq_programa_nombre` | Única | `UNIQUE (nombre)` |

## `docentes.docente`

Docentes de la universidad.

| Columna | Tipo | ¿Nulo? | Valor por defecto | Descripción |
|---|---|---|---|---|
| `docente_id` | integer | No | identidad (autoincremental) | Llave primaria. |
| `documento` | character varying(20) | No |  |  |
| `nombres` | character varying(60) | No |  |  |
| `apellidos` | character varying(60) | No |  |  |
| `email` | character varying(150) | No |  |  |
| `tipo_vinculacion` | character varying(12) | No |  | PLANTA, OCASIONAL o CATEDRA. |
| `activo` | boolean | No | `true` | Solo docentes activos pueden recibir grupos. |
| `max_grupos_periodo` | smallint | No | `2` | Número máximo de grupos que puede tener por período. |

**Restricciones**

| Nombre | Tipo | Definición |
|---|---|---|
| `pk_docente` | Llave primaria | `PRIMARY KEY (docente_id)` |
| `uq_docente_documento` | Única | `UNIQUE (documento)` |
| `uq_docente_email` | Única | `UNIQUE (email)` |
| `chk_docente_email` | Check | `CHECK (((email)::text ~~ '%_@_%'::text))` |
| `chk_docente_max_grupos` | Check | `CHECK (((max_grupos_periodo >= 1) AND (max_grupos_periodo <= 4)))` |
| `chk_docente_vinculacion` | Check | `CHECK (((tipo_vinculacion)::text = ANY ((ARRAY['PLANTA'::character varying, 'OCASIONAL'::character varying, 'CATEDRA'::character varying])::text[])))` |

## `docentes.docente_asignatura`

Asignaturas que cada docente está habilitado para dictar.

| Columna | Tipo | ¿Nulo? | Valor por defecto | Descripción |
|---|---|---|---|---|
| `docente_id` | integer | No |  | Llave primaria. Referencia a `docentes.docente`. |
| `asignatura_id` | integer | No |  | Llave primaria. Referencia a `academico.asignatura`. |

**Restricciones**

| Nombre | Tipo | Definición |
|---|---|---|
| `pk_docente_asignatura` | Llave primaria | `PRIMARY KEY (docente_id, asignatura_id)` |
| `fk_docente_asignatura_asignatura` | Llave foránea | `FOREIGN KEY (asignatura_id) REFERENCES academico.asignatura(asignatura_id)` |
| `fk_docente_asignatura_docente` | Llave foránea | `FOREIGN KEY (docente_id) REFERENCES docentes.docente(docente_id)` |

## `estudiantes.estudiante`

Estudiantes y el plan de estudios al que pertenecen.

| Columna | Tipo | ¿Nulo? | Valor por defecto | Descripción |
|---|---|---|---|---|
| `estudiante_id` | integer | No | identidad (autoincremental) | Llave primaria. |
| `codigo` | character varying(15) | No |  | Código estudiantil. |
| `documento` | character varying(20) | No |  |  |
| `nombres` | character varying(60) | No |  |  |
| `apellidos` | character varying(60) | No |  |  |
| `email` | character varying(150) | No |  |  |
| `plan_id` | integer | No |  | Referencia a `academico.plan_estudio`. |
| `estado` | character varying(10) | No | `'ACTIVO'::character varying` | ACTIVO (puede matricular), INACTIVO o GRADUADO. |
| `max_creditos` | smallint | No | `20` | Tope de créditos que puede matricular por período. |
| `fecha_ingreso` | date | No | `CURRENT_DATE` |  |

**Restricciones**

| Nombre | Tipo | Definición |
|---|---|---|
| `pk_estudiante` | Llave primaria | `PRIMARY KEY (estudiante_id)` |
| `fk_estudiante_plan` | Llave foránea | `FOREIGN KEY (plan_id) REFERENCES academico.plan_estudio(plan_id)` |
| `uq_estudiante_codigo` | Única | `UNIQUE (codigo)` |
| `uq_estudiante_documento` | Única | `UNIQUE (documento)` |
| `uq_estudiante_email` | Única | `UNIQUE (email)` |
| `chk_estudiante_email` | Check | `CHECK (((email)::text ~~ '%_@_%'::text))` |
| `chk_estudiante_estado` | Check | `CHECK (((estado)::text = ANY ((ARRAY['ACTIVO'::character varying, 'INACTIVO'::character varying, 'GRADUADO'::character varying])::text[])))` |
| `chk_estudiante_max_creditos` | Check | `CHECK (((max_creditos >= 1) AND (max_creditos <= 25)))` |

**Índices adicionales**

| Nombre | Definición |
|---|---|
| `idx_estudiante_plan` | `CREATE INDEX idx_estudiante_plan ON estudiantes.estudiante USING btree (plan_id)` |

## `estudiantes.historial_academico`

Notas definitivas por asignatura y período.

| Columna | Tipo | ¿Nulo? | Valor por defecto | Descripción |
|---|---|---|---|---|
| `historial_id` | integer | No | identidad (autoincremental) | Llave primaria. |
| `estudiante_id` | integer | No |  | Referencia a `estudiantes.estudiante`. |
| `asignatura_id` | integer | No |  | Referencia a `academico.asignatura`. |
| `periodo_id` | integer | No |  | Referencia a `academico.periodo_academico`. |
| `nota` | numeric(2,1) | No |  | Nota definitiva de 0.0 a 5.0. |
| `aprobada` | boolean | Sí | calculada: `(nota >= 3.0)` | Calculada: TRUE si la nota es mayor o igual a 3.0. |

**Restricciones**

| Nombre | Tipo | Definición |
|---|---|---|
| `pk_historial_academico` | Llave primaria | `PRIMARY KEY (historial_id)` |
| `fk_historial_academico_asignatura` | Llave foránea | `FOREIGN KEY (asignatura_id) REFERENCES academico.asignatura(asignatura_id)` |
| `fk_historial_academico_estudiante` | Llave foránea | `FOREIGN KEY (estudiante_id) REFERENCES estudiantes.estudiante(estudiante_id)` |
| `fk_historial_academico_periodo` | Llave foránea | `FOREIGN KEY (periodo_id) REFERENCES academico.periodo_academico(periodo_id)` |
| `uq_historial_academico_estudiante_asignatura_periodo` | Única | `UNIQUE (estudiante_id, asignatura_id, periodo_id)` |
| `chk_historial_academico_nota` | Check | `CHECK (((nota >= (0)::numeric) AND (nota <= (5)::numeric)))` |

**Índices adicionales**

| Nombre | Definición |
|---|---|
| `idx_historial_estudiante_asignatura` | `CREATE INDEX idx_historial_estudiante_asignatura ON estudiantes.historial_academico USING btree (estudiante_id, asignatura_id)` |

## `matricula.auditoria_matricula`

Bitácora automática de matrículas, cancelaciones y calificaciones.

| Columna | Tipo | ¿Nulo? | Valor por defecto | Descripción |
|---|---|---|---|---|
| `auditoria_id` | bigint | No | identidad (autoincremental) | Llave primaria. |
| `matricula_id` | integer | No |  |  |
| `accion` | character varying(12) | No |  |  |
| `estado_anterior` | character varying(12) | Sí |  |  |
| `estado_nuevo` | character varying(12) | Sí |  |  |
| `nota_anterior` | numeric(2,1) | Sí |  |  |
| `nota_nueva` | numeric(2,1) | Sí |  |  |
| `usuario` | name | No | `SESSION_USER` | Usuario real de la sesión que hizo el cambio. |
| `fecha` | timestamp with time zone | No | `now()` |  |

**Restricciones**

| Nombre | Tipo | Definición |
|---|---|---|
| `pk_auditoria_matricula` | Llave primaria | `PRIMARY KEY (auditoria_id)` |
| `chk_auditoria_matricula_accion` | Check | `CHECK (((accion)::text = ANY ((ARRAY['MATRICULA'::character varying, 'CANCELACION'::character varying, 'CALIFICACION'::character varying])::text[])))` |

## `matricula.disponibilidad`

Asignaturas que el estudiante disponibilizó (habilitó) en un período. Requisito para matricular.

| Columna | Tipo | ¿Nulo? | Valor por defecto | Descripción |
|---|---|---|---|---|
| `disponibilidad_id` | integer | No | identidad (autoincremental) | Llave primaria. |
| `estudiante_id` | integer | No |  | Referencia a `estudiantes.estudiante`. |
| `asignatura_id` | integer | No |  | Referencia a `academico.asignatura`. |
| `periodo_id` | integer | No |  | Referencia a `academico.periodo_academico`. |
| `fecha` | timestamp with time zone | No | `now()` |  |

**Restricciones**

| Nombre | Tipo | Definición |
|---|---|---|
| `pk_disponibilidad` | Llave primaria | `PRIMARY KEY (disponibilidad_id)` |
| `fk_disponibilidad_asignatura` | Llave foránea | `FOREIGN KEY (asignatura_id) REFERENCES academico.asignatura(asignatura_id)` |
| `fk_disponibilidad_estudiante` | Llave foránea | `FOREIGN KEY (estudiante_id) REFERENCES estudiantes.estudiante(estudiante_id)` |
| `fk_disponibilidad_periodo` | Llave foránea | `FOREIGN KEY (periodo_id) REFERENCES academico.periodo_academico(periodo_id)` |
| `uq_disponibilidad_estudiante_asignatura_periodo` | Única | `UNIQUE (estudiante_id, asignatura_id, periodo_id)` |

## `matricula.matricula`

Matrícula de un estudiante en un grupo. No se elimina: se cancela.

| Columna | Tipo | ¿Nulo? | Valor por defecto | Descripción |
|---|---|---|---|---|
| `matricula_id` | integer | No | identidad (autoincremental) | Llave primaria. |
| `estudiante_id` | integer | No |  | Referencia a `matricula.disponibilidad`. |
| `grupo_id` | integer | No |  | Referencia a `academico.grupo`. |
| `asignatura_id` | integer | No |  | Referencia a `academico.grupo`. Referencia a `matricula.disponibilidad`. |
| `periodo_id` | integer | No |  | Referencia a `academico.grupo`. Referencia a `matricula.disponibilidad`. |
| `estado` | character varying(12) | No | `'MATRICULADA'::character varying` | MATRICULADA o CANCELADA. |
| `fecha_matricula` | timestamp with time zone | No | `now()` |  |
| `fecha_cancelacion` | timestamp with time zone | Sí |  | Se llena automáticamente al cancelar. |
| `nota` | numeric(2,1) | Sí |  | Nota definitiva asignada por el docente (0.0 a 5.0). |

**Restricciones**

| Nombre | Tipo | Definición |
|---|---|---|
| `pk_matricula` | Llave primaria | `PRIMARY KEY (matricula_id)` |
| `fk_matricula_disponibilidad` | Llave foránea | `FOREIGN KEY (estudiante_id, asignatura_id, periodo_id) REFERENCES matricula.disponibilidad(estudiante_id, asignatura_id, periodo_id)` |
| `fk_matricula_grupo` | Llave foránea | `FOREIGN KEY (grupo_id, asignatura_id, periodo_id) REFERENCES academico.grupo(grupo_id, asignatura_id, periodo_id)` |
| `uq_matricula_estudiante_asignatura_periodo` | Única | `UNIQUE (estudiante_id, asignatura_id, periodo_id)` |
| `chk_matricula_cancelacion` | Check | `CHECK ((((estado)::text = 'CANCELADA'::text) = (fecha_cancelacion IS NOT NULL)))` |
| `chk_matricula_estado` | Check | `CHECK (((estado)::text = ANY ((ARRAY['MATRICULADA'::character varying, 'CANCELADA'::character varying])::text[])))` |
| `chk_matricula_nota` | Check | `CHECK (((nota IS NULL) OR ((nota >= (0)::numeric) AND (nota <= (5)::numeric))))` |
| `chk_matricula_nota_solo_activa` | Check | `CHECK ((((estado)::text = 'MATRICULADA'::text) OR (nota IS NULL)))` |

**Índices adicionales**

| Nombre | Definición |
|---|---|
| `idx_matricula_estudiante_periodo` | `CREATE INDEX idx_matricula_estudiante_periodo ON matricula.matricula USING btree (estudiante_id, periodo_id)` |
| `idx_matricula_grupo_activa` | `CREATE INDEX idx_matricula_grupo_activa ON matricula.matricula USING btree (grupo_id) WHERE ((estado)::text = 'MATRICULADA'::text)` |

