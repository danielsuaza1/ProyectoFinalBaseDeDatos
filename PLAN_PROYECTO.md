# Proyecto Final – Bases de Datos (UTP)
## Rúbrica cruzada con lo visto en clase + plan de trabajo

> Fuentes: `rubric.pdf` y las transcripciones de clase en `transcripciones/` (en especial la del **2026-10-28**, donde el profe presentó el proyecto).
> Vale **40 %** de la nota final (talleres 30 %, parcial 1 30 %). Interfaz funcional = **+1 unidad** de bono.
> **Sustentación: semana del 30 de nov al 5 de dic.** Hoy es 28 de nov → el tiempo es muy corto.

---

## 1. Qué pide exactamente (checklist)

### Parte I – Modelamiento
- [ ] Entidades: estudiantes, docentes, asignaturas, programas, planes de estudio, períodos académicos (mínimo).
- [ ] Atributos con PK y FK de cada entidad.
- [ ] Relaciones con cardinalidad (ej. una asignatura → varios grupos).
- [ ] Reglas de negocio documentadas (las 16 de la sección 4 de este archivo, como mínimo).
- [ ] La BD organizada en **varios schemas** según la naturaleza de la información.

### Parte II – Implementación
- [ ] DBMS: PostgreSQL (recomendado y el que usó el profe en clase).
- [ ] **Nada en `public` ni con el usuario `postgres`**, salvo la creación inicial de BD, roles y schemas.
- [ ] Roles, schemas y permisos **justificados**.
- [ ] Tablas, PK, FK y restricciones en cada schema.
- [ ] Vistas de resumen para alguien que no conoce la BD ("estado de la matrícula en un semestre").
- [ ] Reglas de negocio **implementadas y verificables con casos de prueba** (documentarlas no basta).
- [ ] Datos de prueba que cubran casos de éxito **y** casos en los que el sistema debe rechazar la operación.

### Entregables
- [ ] Diagrama entidad-relación + diccionario de datos.
- [ ] Scripts SQL: schemas, roles, permisos, tablas, restricciones, vistas, funciones, triggers.
- [ ] Scripts de datos de prueba.
- [ ] Documentación técnica: arquitectura, schemas, roles y justificación de decisiones.
- [ ] Sustentación: presentar el modelo, explicar la implementación y demostrar los casos de prueba.

---

## 2. Diferencias entre la rúbrica y lo que dijo el profe en clase

| Tema | Rúbrica | En clase (28-oct) | Qué hacer |
|---|---|---|---|
| Paso de **"disponibilizar"** | Obligatorio: no se puede matricular sin haber disponibilizado antes | No se mencionó | **Seguir la rúbrica**: tabla `disponibilidad` + función para disponibilizar |
| Programas | Datos de prueba con **diferentes programas y planes** | "Solo Ingeniería de Sistemas" | Modelar programas genéricos; datos reales de Sistemas + un 2.º programa pequeño de prueba |
| Períodos académicos | Explícitos, solo se matricula en el período **vigente** | Implícito | Tabla `periodo_academico` con período vigente |
| Plazos de cancelación | Obligatorio | No se mencionó | Fecha límite de cancelación por período |
| Tope de créditos | No aparece | Sí lo pidió | **Implementarlo igual** (es barato y el profe lo dijo) |
| Máx. de grupos por docente | "Respetar las restricciones definidas" | "Un docente puede tener ~2 grupos" | Regla: máx. 2 grupos por docente por período |
| Calificaciones y aprobado/reprobado | No aparece | Sí lo pidió | Implementarlo: es lo que alimenta los prerrequisitos |
| Schema de BI/reportes | "Vistas de resumen" | Schema aparte con rol que **solo** ve vistas | Schema `reportes` + rol `rol_bi` |
| Horarios / cambio de grupo | No | Explícitamente **no** se piden | No hacerlos |
| Interfaz | No | Opcional, +1 de bono (CLI o Python sirve) | Solo si sobra tiempo |

**Conviene preguntarle al profe:** la fecha exacta de su sustentación, si es obligatorio un segundo programa y si debe haber calificaciones y BI (lo dijo en clase, pero no está en la rúbrica).

---

## 3. Diseño propuesto

### 3.1 Schemas (5) y por qué

| Schema | Contenido | Justificación |
|---|---|---|
| `academico` | programa, plan_estudio, asignatura, plan_asignatura, prerrequisito, periodo_academico, grupo | Catálogo y oferta: lo administra la oficina de registro |
| `docentes` | docente, docente_asignatura (qué materias puede dictar) | Información del personal docente |
| `estudiantes` | estudiante, historial_academico | Datos personales e historial del estudiante |
| `matricula` | disponibilidad, matricula, auditoria_matricula | Proceso transaccional: aquí viven los triggers |
| `reportes` | **solo vistas** | Para BI: no ve datos crudos (como explicó el profe el 21-oct) |

### 3.2 Roles

| Rol | Permisos | Por qué |
|---|---|---|
| `rol_owner` (con login) | Dueño de los schemas; crea tablas, funciones y triggers | Así no se usa `postgres` después del setup inicial |
| `rol_registro` | CRUD en `academico` y `docentes`; asigna docentes a grupos | Oficina de admisiones y registro |
| `rol_docente` | SELECT de sus grupos; UPDATE solo de la columna `nota` en matrícula | Califica, pero no matricula |
| `rol_estudiante` | SELECT de oferta y de su historial; **EXECUTE** de las funciones de disponibilizar, matricular y cancelar (sin INSERT directo) | Solo opera por funciones que validan las reglas |
| `rol_bi` | `USAGE` + `SELECT` **únicamente** en `reportes` | Mínimo privilegio |

Cada rol "grupo" (sin login) tiene uno o más usuarios con login que lo heredan (lo que se vio el 9-oct: un rol con LOGIN es un usuario y uno sin LOGIN es un grupo).

### 3.3 Tablas principales (borrador)

```
academico.programa            (programa_id PK, nombre UQ, codigo UQ)
academico.plan_estudio        (plan_id PK, programa_id FK, version, vigente)
academico.asignatura          (asignatura_id PK, codigo UQ, nombre, creditos CHECK 1..10)
academico.plan_asignatura     (plan_id FK, asignatura_id FK, semestre_sugerido)  PK(plan_id, asignatura_id)
academico.prerrequisito       (asignatura_id FK, prerrequisito_id FK)  PK(ambos), CHECK distintos
academico.periodo_academico   (periodo_id PK, codigo UQ '2026-2', fecha_inicio, fecha_fin,
                               fecha_limite_cancelacion, es_vigente)  -- índice único parcial: solo 1 vigente
academico.grupo               (grupo_id PK, asignatura_id FK, periodo_id FK, numero, capacidad CHECK > 0,
                               docente_id FK NULL, estado CHECK IN ('PLANEADO','OFERTADO','CERRADO'))
                               UQ(asignatura_id, periodo_id, numero)
                               CHECK (estado <> 'OFERTADO' OR docente_id IS NOT NULL)

docentes.docente              (docente_id PK, documento UQ, nombres, apellidos, email UQ, activo)
docentes.docente_asignatura   (docente_id FK, asignatura_id FK)  PK(ambos)

estudiantes.estudiante        (estudiante_id PK, documento UQ, nombres, apellidos, email UQ,
                               plan_id FK, estado CHECK IN ('ACTIVO','INACTIVO','TRANSICION'),
                               max_creditos CHECK > 0)
estudiantes.historial_academico (estudiante_id FK, asignatura_id FK, periodo_id FK, nota NUMERIC(3,2)
                               CHECK 0..5, aprobada GENERATED (nota >= 3.0))

matricula.disponibilidad      (disponibilidad_id PK, estudiante_id FK, asignatura_id FK, periodo_id FK, fecha)
                               UQ(estudiante_id, asignatura_id, periodo_id)
matricula.matricula           (matricula_id PK, estudiante_id FK, grupo_id FK, asignatura_id, periodo_id,
                               estado CHECK IN ('MATRICULADA','CANCELADA'), fecha_matricula,
                               fecha_cancelacion, nota NUMERIC(3,2) NULL CHECK 0..5)
                               -- índice único parcial: (estudiante_id, asignatura_id, periodo_id)
                               --   WHERE estado = 'MATRICULADA'
matricula.auditoria_matricula (auditoria_id PK, matricula_id, accion, estado_anterior, estado_nuevo,
                               usuario DEFAULT current_user, fecha DEFAULT now())
```

Convenciones del profe (clase del 23-oct): `pk_tabla`, `fk_tabla_ref`, `chk_tabla_campo` y `uq_tabla_campo` como nombres de constraints; snake_case; nombres descriptivos.

---

## 4. Cómo implementar cada regla de negocio

| # | Regla (rúbrica / clase) | Mecanismo |
|---|---|---|
| 1 | Solo disponibilizar asignaturas del plan del estudiante | Función `fn_disponibilizar` + trigger BEFORE INSERT en `disponibilidad` |
| 2 | Disponibilizar solo si cumple las condiciones del plan | Mismo trigger: estudiante ACTIVO, período vigente |
| 3 | Considerar prerrequisitos | Trigger: todos los prerrequisitos aprobados en `historial_academico` |
| 4 | No matricular sin disponibilizar | Trigger BEFORE INSERT en `matricula` (existe la fila en `disponibilidad`) |
| 5 | Grupo con docente antes de ofertarse | `CHECK (estado <> 'OFERTADO' OR docente_id IS NOT NULL)` |
| 6 | Docente con varios grupos, con límite | Trigger en `grupo`: máx. 2 por período y debe estar en `docente_asignatura` |
| 7 | No matricular dos veces en el mismo período | **Índice único parcial** `WHERE estado='MATRICULADA'` |
| 8 | No matricular un grupo lleno | Trigger con `SELECT ... FOR UPDATE` sobre el grupo (bloqueo exclusivo: tema de concurrencia del 9-nov, buen punto para la sustentación) |
| 9 | Solo grupos del período vigente | Trigger: `grupo.periodo_id` = período vigente |
| 10 | Asignatura del plan del estudiante | Trigger (verifica `plan_asignatura`) |
| 11 | Prerrequisitos cumplidos | Trigger (misma lógica que la regla 3; reutilizar una función) |
| 12 | Cancelar solo si está matriculado | Trigger BEFORE UPDATE: `OLD.estado = 'MATRICULADA'` |
| 13 | No cancelar dos veces | Misma regla: CANCELADA → CANCELADA se rechaza |
| 14 | La cancelación libera el cupo | Los cupos se **calculan** en una vista (`capacidad - matrículas activas`), sin contador guardado, así que se actualiza solo |
| 15 | Respetar plazos de cancelación | Trigger: `current_date <= fecha_limite_cancelacion` |
| 16 | Tope de créditos (clase) | Trigger: suma de créditos activos + nueva ≤ `max_creditos` |
| + | Auditoría (clase 28-oct) | Trigger AFTER INSERT/UPDATE en `matricula` que escribe en `auditoria_matricula` |

Los errores se lanzan con `RAISE EXCEPTION 'mensaje claro'`, como el ejemplo de la factura negativa en clase.

---

## 5. Vistas para `reportes`

- `v_oferta_periodo`: grupo, asignatura, docente, capacidad, inscritos, cupos disponibles.
- `v_grupos_sin_cupo` y `v_grupos_sin_docente`.
- `v_estado_matricula_estudiante`: créditos matriculados, materias activas y canceladas.
- `v_resumen_periodo`: total de estudiantes, matrículas, cancelaciones y docentes por período.
- `v_promedio_asignatura_docente` (lo pidió el profe en clase).
- `v_tasa_cancelacion_asignatura`.

No hacer vistas tipo `SELECT * ... UNION ...` (el profe dijo que no cuentan).

---

## 6. Datos de prueba (lo que exige la rúbrica)

- 2 programas (Sistemas y otro pequeño), cada uno con su plan.
- Unas 12–15 asignaturas de Sistemas, varias con prerrequisitos en cadena (ej. Programación I → II → Estructuras de Datos → Bases de Datos).
- 3 períodos: 2026-1 (cerrado, con historial), 2026-2 (vigente) y 2027-1 (futuro).
- Unos 6 docentes (uno sin grupos, uno con 2 grupos al tope).
- Unos 10–12 estudiantes en distintos estados: nuevo sin historial, con prerrequisitos aprobados, con un prerrequisito reprobado, cerca del tope de créditos, INACTIVO, de otro programa.
- Grupos con capacidades distintas, **al menos uno lleno** (ej. capacidad 2 con 2 inscritos) y uno sin docente en estado PLANEADO.

## 7. Casos de prueba (script `07_casos_prueba.sql`)

Cada caso va en `BEGIN; ... ROLLBACK;` para no ensuciar la BD (lo que se vio el 23-oct):

| Caso | Resultado esperado |
|---|---|
| Matricular una materia disponibilizada, con cupo y prerrequisitos OK | ✅ |
| Matricular sin disponibilizar | ❌ error |
| Matricular dos veces la misma materia | ❌ error |
| Matricular en un grupo lleno | ❌ error |
| Matricular en un grupo de otro período | ❌ error |
| Matricular una materia de otro programa | ❌ error |
| Matricular sin el prerrequisito aprobado | ❌ error |
| Pasar el tope de créditos | ❌ error |
| Ofertar un grupo sin docente | ❌ error |
| Asignar un 3.er grupo a un docente | ❌ error |
| Cancelar una matrícula activa → el cupo se libera en la vista | ✅ |
| Cancelar dos veces | ❌ error |
| Cancelar después de la fecha límite | ❌ error |
| `rol_bi` intenta leer `matricula.matricula` | ❌ permiso denegado |
| `rol_estudiante` intenta un INSERT directo | ❌ permiso denegado |

---

## 8. Estructura sugerida del repositorio

```
ProyectoFinalBaseDeDatos/
├── sql/
│   ├── 00_setup_superusuario.sql   # ÚNICO script con postgres: BD, roles, schemas, GRANT al owner
│   ├── 01_tablas.sql               # con rol_owner
│   ├── 02_funciones_triggers.sql
│   ├── 03_vistas.sql
│   ├── 04_permisos.sql
│   ├── 05_datos_prueba.sql
│   └── 06_casos_prueba.sql
├── docs/
│   ├── diagrama_er.png
│   ├── diccionario_datos.md
│   └── documentacion_tecnica.md
├── transcripciones/
└── README.md                       # cómo ejecutar los scripts en orden
```

## 9. Orden de trabajo sugerido (para el poco tiempo que queda)

1. **Modelo y DDL** (`00`, `01`): schemas, roles y tablas con constraints.
2. **Triggers y funciones** (`02`): reglas 4, 7, 8, 12 y 13 primero (las que la rúbrica pone de ejemplo).
3. **Datos y casos de prueba** (`05`, `06`): es lo que se demuestra en la sustentación.
4. **Vistas y permisos** (`03`, `04`).
5. **Documentación**: diagrama ER (DBeaver lo genera solo con clic derecho → *View diagram*), diccionario y justificación.
6. Interfaz (bono), solo si sobra tiempo.
