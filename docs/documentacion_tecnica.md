# Documentación técnica – Sistema de Matrícula Académica

**Proyecto final – Bases de Datos – Ingeniería de Sistemas y Computación – UTP**
**Integrantes:** Daniel Suaza Cortes · Samuel Steven Tabares Rivas · Juan Camilo Marulanda Pérez
DBMS: PostgreSQL 16 (compatible desde la versión 13).

Documentos relacionados: [diagrama entidad-relación](diagrama_er.md) · [diccionario de datos](diccionario_datos.md) · [README](../README.md)

---

## 1. Objetivo y alcance

La base de datos `matricula_utp` representa los procesos académicos del programa de Ingeniería de Sistemas y Computación:

1. **Consulta de disponibilidad**: qué asignaturas del plan puede tomar el estudiante.
2. **Asignación de docentes** a grupos de asignaturas.
3. **Disponibilización y matrícula** de asignaturas.
4. **Cancelación** de asignaturas matriculadas.
5. **Calificación** y actualización del historial académico.
6. **Consulta del estado** de matrícula de cada estudiante y de la oferta de cada período (reportes).

**Fuera de alcance** (acordado en clase): horarios y cruces de horario, y cambio de grupo.

---

## 2. Arquitectura de la base de datos

### 2.1 Visión general

```
                         ┌───────────────────────── matricula_utp ─────────────────────────┐
  usr_registro ─► rol_registro ──► academico (CRUD) · docentes (CRUD) · estudiantes (CRUD)  │
                                   matricula (solo lectura)                                 │
  usr_docente ──► rol_docente ───► fn_calificar() ─────────────┐                            │
  usr_estudiante► rol_estudiante ► fn_disponibilizar()         │  funciones SECURITY        │
                                   fn_matricular()             ├─ DEFINER (dueño app_owner) │
                                   fn_cancelar()               │  validan con triggers      │
                                   fn_asignaturas_disponibilizables()                       │
  usr_bi ───────► rol_bi ────────► reportes (solo vistas)                                   │
                                                                                            │
  app_owner: dueño de schemas, tablas, funciones, triggers y vistas (NO superusuario)       │
  postgres:  solo crea la BD, los roles y los schemas (sql/00)                              │
                         └──────────────────────────────────────────────────────────────────┘
```

### 2.2 Distribución en schemas

| Schema | Tablas / objetos | Por qué está separado |
|---|---|---|
| `academico` | programa, plan_estudio, asignatura, plan_asignatura, prerrequisito, periodo_academico, grupo, vista `v_oferta_grupos` | Catálogo y oferta académica. Cambia poco y lo administra la oficina de registro |
| `docentes` | docente, docente_asignatura | Datos del personal docente. Se pueden restringir sin afectar el catálogo |
| `estudiantes` | estudiante, historial_academico | Datos personales e historial: son los más sensibles (documento, email, notas) |
| `matricula` | disponibilidad, matricula, auditoria_matricula y las funciones del proceso | Información transaccional: es donde se concentran las reglas de negocio y la concurrencia |
| `reportes` | solo vistas | Capa externa (vista del usuario, nivel externo ANSI/SPARC visto en clase): BI ve información resumida sin acceso a las tablas |

El schema `public` **no se usa**: el script `00` le quita todos los permisos (`REVOKE ALL ON SCHEMA public FROM PUBLIC`).

### 2.3 Roles y permisos (mínimo privilegio)

| Rol | Usuario | Permisos | Justificación |
|---|---|---|---|
| `app_owner` | (es usuario) | Dueño de todos los objetos. `NOSUPERUSER NOCREATEDB NOCREATEROLE` | La rúbrica prohíbe operar con `postgres`. Un dueño sin superpoderes limita el daño si se compromete |
| `rol_registro` | `usr_registro` | CRUD en `academico` y `docentes`; SELECT/INSERT/UPDATE en `estudiante`; solo SELECT en `historial_academico` y en `matricula` | Registro administra la oferta y los datos maestros, pero **no** altera matrículas ni notas |
| `rol_docente` | `usr_docente` | SELECT de grupos y matrículas; SELECT **por columna** de estudiante (id, código, nombres, apellidos); EXECUTE de `fn_calificar` | El docente califica, pero no ve el documento ni el email del estudiante y no puede matricular |
| `rol_estudiante` | `usr_estudiante` | SELECT del catálogo y de `v_oferta_grupos`; EXECUTE de las funciones de disponibilidad, matrícula y cancelación. **Ningún** INSERT/UPDATE directo | Todo cambio pasa por funciones que aplican las reglas: no hay forma de saltárselas |
| `rol_bi` | `usr_bi` | USAGE y SELECT solo en `reportes` (y en las vistas futuras de ese schema) | Las vistas se ejecutan con los permisos de su dueño, así que BI no necesita acceso a las tablas base |

Medidas adicionales:

- `REVOKE ALL ON DATABASE ... FROM PUBLIC`: solo los roles autorizados pueden conectarse.
- `ALTER DEFAULT PRIVILEGES REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC`: por defecto PostgreSQL deja ejecutar cualquier función a todos; aquí se quita y se concede función por función.
- Las funciones `SECURITY DEFINER` fijan `SET search_path = pg_catalog, pg_temp` y usan nombres calificados (`schema.tabla`), para evitar que alguien suplante una tabla creando otra con el mismo nombre.
- Roles de grupo (`NOLOGIN`) separados de los usuarios (`LOGIN`): para agregar otro estudiante o docente basta crear un usuario `IN ROLE` del grupo.

---

## 3. Modelo de datos y decisiones de diseño

El modelo completo está en el [diagrama ER](diagrama_er.md) y el detalle de cada columna en el [diccionario de datos](diccionario_datos.md). Decisiones importantes:

| Decisión | Alternativa descartada | Por qué |
|---|---|---|
| Llaves primarias `integer GENERATED ALWAYS AS IDENTITY` | `serial` o llaves naturales (código) | Es el estándar SQL moderno; los códigos pueden cambiar y se guardan aparte como `UNIQUE` |
| Tabla `disponibilidad` separada de `matricula` | Una sola tabla con estado "DISPONIBILIZADA" | La rúbrica exige que no se matricule sin disponibilizar. Con una **FK compuesta** `matricula(estudiante, asignatura, periodo) → disponibilidad` la base de datos lo garantiza aunque se salte el trigger |
| `matricula` guarda `asignatura_id` y `periodo_id` (además de `grupo_id`) | Obtenerlos siempre por join con grupo | Permite el `UNIQUE (estudiante, asignatura, periodo)` que impide matricular dos veces la misma asignatura. La coherencia con el grupo la asegura otra FK compuesta `(grupo_id, asignatura_id, periodo_id) → grupo` y el trigger que las llena automáticamente |
| Cupos **calculados** en la vista `v_oferta_grupos` | Columna `cupos_disponibles` que se resta y se suma | Un contador guardado se puede desincronizar. Calculándolo, una cancelación libera el cupo sin código extra (RN-16) |
| Las matrículas se **cancelan**, nunca se borran | `DELETE` | Conserva la historia y permite medir cancelaciones (reporte R6) |
| `historial_academico.aprobada` es columna **calculada** (`nota >= 3.0`) | Guardarla a mano | No puede quedar inconsistente con la nota |
| Prerrequisitos por asignatura (no por plan) | Prerrequisitos distintos en cada plan | Simplifica el modelo: en la universidad el prerrequisito suele depender de la asignatura |
| Período vigente con índice único parcial (`WHERE es_vigente`) | Validarlo en un trigger | Lo garantiza el motor de forma declarativa: nunca hay dos períodos vigentes |
| Fechas de los períodos de prueba relativas a la fecha actual | Fechas fijas | Las pruebas de plazo de cancelación funcionan cualquier día que se ejecuten |

---

## 4. Reglas de negocio y su implementación

Defensa en dos capas: las **restricciones declarativas** (CHECK, UNIQUE, FK) son la última barrera, y los **triggers** dan mensajes claros (`RN-xx: ...`) y validan lo que una restricción no puede expresar. Las reglas marcadas con ➕ son adicionales a la rúbrica, propuestas por el grupo o pedidas en clase.

### Disponibilidad de asignaturas

| Regla | Descripción | Mecanismo |
|---|---|---|
| RN-01 | Solo estudiantes ACTIVOS disponibilizan y matriculan | Triggers `trg_disponibilidad_validar` y `trg_matricula_validar_insert` |
| RN-02 | Solo en el período académico vigente | Mismos triggers + índice único parcial `uq_periodo_academico_un_vigente` |
| RN-03 | Solo asignaturas del plan de estudios del estudiante | Triggers (`fn_asignatura_en_plan`) |
| RN-04 | Se deben haber aprobado los prerrequisitos | Triggers (`fn_cumple_prerrequisitos`) |
| RN-05 ➕ | No se puede tomar una asignatura ya aprobada | Triggers (`fn_asignatura_aprobada`) |

### Asignación de docentes

| Regla | Descripción | Mecanismo |
|---|---|---|
| RN-06 | Un grupo debe tener docente antes de ofertarse | `CHECK chk_grupo_ofertado_con_docente` |
| RN-07 ➕ | El docente debe estar activo y habilitado para la asignatura | Trigger `trg_grupo_validar` + tabla `docente_asignatura` |
| RN-08 | Máximo de grupos por docente y período (2 por defecto, pedido en clase) | Trigger `trg_grupo_validar` con bloqueo `FOR UPDATE` del docente |
| RN-09 ➕ | No se puede reducir la capacidad por debajo de los inscritos | Trigger `trg_grupo_validar` |

### Matrícula académica

| Regla | Descripción | Mecanismo |
|---|---|---|
| RN-10 | No se matricula lo que no se disponibilizó | Trigger + **FK compuesta** `fk_matricula_disponibilidad` |
| RN-11 | No se matricula dos veces la misma asignatura en el período (tampoco después de cancelarla) | Trigger + `UNIQUE uq_matricula_estudiante_asignatura_periodo` |
| RN-12 | No se matricula un grupo lleno | Trigger con **bloqueo `FOR UPDATE` del grupo** |
| RN-13 ➕ | Solo grupos en estado OFERTADO | Trigger |
| RN-14 ➕ | No superar el tope de créditos del estudiante (pedido en clase) | Trigger con bloqueo `FOR UPDATE` del estudiante |
| RN-02/03/04 | Período vigente, plan y prerrequisitos (se revalidan al matricular) | Trigger |

### Cancelación de asignaturas

| Regla | Descripción | Mecanismo |
|---|---|---|
| RN-15 | Solo se cancela una matrícula activa; no se cancela dos veces | Trigger `trg_matricula_validar_cambio` (una matrícula cancelada queda congelada) |
| RN-16 | La cancelación libera el cupo | Cupos calculados en `academico.v_oferta_grupos` |
| RN-17 | Respetar la fecha límite de cancelación del período | Trigger (`periodo_academico.fecha_limite_cancelacion`) |
| RN-18 ➕ | No se cancela una asignatura ya calificada | Trigger |

### Calificación e integridad

| Regla | Descripción | Mecanismo |
|---|---|---|
| RN-19 ➕ | Nota de 0.0 a 5.0, solo en matrículas activas del período vigente; al calificar se actualiza el historial | `CHECK` + trigger + trigger `trg_matricula_historial` (UPSERT al historial) |
| RN-20 ➕ | Las matrículas no se borran y sus datos clave (estudiante, grupo, asignatura, período) no se modifican | Trigger `trg_matricula_validar_cambio` |
| Auditoría ➕ | Cada matrícula, cancelación y calificación queda registrada con el usuario real (`session_user`) | Trigger `trg_matricula_auditoria` → `auditoria_matricula` |

---

## 5. Control de concurrencia

Si dos estudiantes intentan tomar **el último cupo al mismo tiempo**, ambos podrían ver "1 cupo libre" y los dos quedar matriculados. Para evitarlo, el trigger de matrícula toma un **bloqueo exclusivo de fila** (`SELECT ... FOR UPDATE`) sobre el grupo antes de contar los inscritos. La segunda transacción espera a que la primera termine y, cuando cuenta, ya ve el grupo lleno (RN-12).

Se usa la misma técnica sobre la fila del **estudiante** (tope de créditos, RN-14) y sobre la del **docente** (máximo de grupos, RN-08). El orden de los bloqueos es siempre el mismo (estudiante → grupo), lo que reduce el riesgo de *deadlocks*. Es la aplicación práctica del bloqueo exclusivo (X-lock) visto en la clase de concurrencia.

---

## 6. Vistas de reportes (schema `reportes`)

Pensadas para un usuario que no conoce la base de datos pero necesita ver el estado de la matrícula en un semestre:

| Vista | Qué muestra |
|---|---|
| `v_resumen_periodo` | Por período: grupos totales, ofertados, sin docente y llenos; cupos; matrículas activas; cancelaciones; estudiantes matriculados; tasa de cancelación |
| `v_oferta_academica` | Cada grupo con docente, capacidad, inscritos, cupos, % de ocupación y si está lleno |
| `v_estado_matricula_estudiante` | Por estudiante y período: asignaturas disponibilizadas, matriculadas y canceladas, créditos y un estado legible (MATRICULADO, SOLO CANCELACIONES, DISPONIBILIZÓ SIN MATRICULAR, SIN ACTIVIDAD) |
| `v_carga_docente` | Grupos y estudiantes a cargo de cada docente frente a su máximo permitido |
| `v_rendimiento_asignatura_docente` | Promedio, aprobados, reprobados y % de aprobación por grupo |
| `v_cancelaciones_asignatura` | Matrículas y % de cancelación por asignatura |

---

## 7. Datos de prueba

`sql/05_datos_prueba.sql` cumple cada punto exigido por la rúbrica:

| Requisito de la rúbrica | Cómo se cubre |
|---|---|
| Múltiples estudiantes | 12 estudiantes |
| Múltiples docentes | 7 docentes (uno inactivo) |
| Diferentes programas y planes | Ingeniería de Sistemas (ISC-2020) e Ingeniería Industrial (IIN-2019) |
| Asignaturas con y sin prerrequisitos | 14 asignaturas; 12 relaciones de prerrequisito en cadena |
| Diferentes períodos | 2025-1, 2025-2 (historial), 2026-1 (cerrado), 2026-2 (vigente), 2027-1 (futuro) |
| Grupos con distintas capacidades | Desde 2 hasta 40 cupos |
| Grupos con y sin cupos | Bases de Datos (IS401) lleno; los demás con cupos |
| Estudiantes en distintos estados | Matriculados, con cancelación, que solo disponibilizaron, sin actividad, en tope de créditos, inactivo |

El período 2026-1 no se carga con INSERT directos: se simula con las **mismas funciones** del sistema (disponibilizar → matricular → calificar), así que también pasó por todas las reglas.

---

## 8. Casos de prueba

`sql/06_casos_prueba.sql` ejecuta **51 pruebas automáticas** dentro de una transacción que termina en `ROLLBACK` (la base queda intacta) e imprime una tabla ✅/❌:

| Bloque | Pruebas | Qué verifica |
|---|---|---|
| A. Consulta de disponibilidad | 2 | `fn_asignaturas_disponibilizables` |
| B. Disponibilizar | 7 | RN-01 a RN-05, duplicados, período no vigente |
| C. Matrícula | 11 | Éxito + auditoría, RN-01, RN-02, RN-10 a RN-14, INSERT directo |
| D. Cancelación | 7 | Éxito, cupo liberado, auditoría, RN-15, RN-17, RN-18 |
| E. Calificación | 4 | Nota al historial, matrícula cancelada, nota fuera de rango |
| F. Docentes y grupos | 6 | RN-06 a RN-09 y asignación exitosa |
| G. Integridad | 4 | RN-20, dos períodos vigentes, autoprerrequisito |
| H. Permisos | 10 | Qué puede y qué no puede cada rol |

Resultado actual: **51 de 51 aprobadas**.

---

## 9. Limitaciones y trabajo futuro

- **Identidad del estudiante**: las funciones reciben el `estudiante_id` como parámetro. En producción se enlazaría cada usuario de base de datos con su estudiante (o se usaría *Row Level Security*) para que un estudiante solo pueda operar sobre sí mismo.
- **Horarios**: no se modelan (fuera de alcance). Se podría agregar una tabla `horario_grupo` y una regla de no cruce.
- **Cambio de grupo**: hoy equivale a cancelar y no permite volver a matricular la misma asignatura en el período (RN-11). Se podría agregar una función `fn_cambiar_grupo` que lo haga en una sola transacción.
- **Interfaz**: la operación es por SQL o funciones. Una interfaz de consola o web daría el bono de la rúbrica.
