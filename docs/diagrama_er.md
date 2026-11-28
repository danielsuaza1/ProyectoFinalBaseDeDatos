# Diagrama entidad-relación – matricula_utp

GitHub dibuja el diagrama automáticamente. También se puede generar en DBeaver:
clic derecho sobre la base `matricula_utp` → *View Diagram*.

## Entidades por schema

| Schema | Entidades |
|---|---|
| `academico` | PROGRAMA, PLAN_ESTUDIO, ASIGNATURA, PLAN_ASIGNATURA, PRERREQUISITO, PERIODO_ACADEMICO, GRUPO |
| `docentes` | DOCENTE, DOCENTE_ASIGNATURA |
| `estudiantes` | ESTUDIANTE, HISTORIAL_ACADEMICO |
| `matricula` | DISPONIBILIDAD, MATRICULA, AUDITORIA_MATRICULA |

## Diagrama

```mermaid
erDiagram
    PROGRAMA ||--|{ PLAN_ESTUDIO : "tiene"
    PLAN_ESTUDIO ||--|{ PLAN_ASIGNATURA : "incluye"
    ASIGNATURA ||--o{ PLAN_ASIGNATURA : "aparece en"
    ASIGNATURA ||--o{ PRERREQUISITO : "requiere"
    ASIGNATURA ||--o{ PRERREQUISITO : "es requisito de"
    ASIGNATURA ||--o{ GRUPO : "se oferta en"
    PERIODO_ACADEMICO ||--o{ GRUPO : "contiene"
    DOCENTE |o--o{ GRUPO : "dicta"
    DOCENTE ||--o{ DOCENTE_ASIGNATURA : "está habilitado"
    ASIGNATURA ||--o{ DOCENTE_ASIGNATURA : "puede dictarla"
    PLAN_ESTUDIO ||--o{ ESTUDIANTE : "sigue"
    ESTUDIANTE ||--o{ HISTORIAL_ACADEMICO : "tiene"
    ASIGNATURA ||--o{ HISTORIAL_ACADEMICO : "calificada en"
    PERIODO_ACADEMICO ||--o{ HISTORIAL_ACADEMICO : "durante"
    ESTUDIANTE ||--o{ DISPONIBILIDAD : "disponibiliza"
    ASIGNATURA ||--o{ DISPONIBILIDAD : "disponibilizada"
    PERIODO_ACADEMICO ||--o{ DISPONIBILIDAD : "en"
    DISPONIBILIDAD ||--o| MATRICULA : "permite"
    GRUPO ||--o{ MATRICULA : "recibe"
    MATRICULA ||--o{ AUDITORIA_MATRICULA : "registra"

    PROGRAMA {
        int programa_id PK
        varchar codigo UK
        varchar nombre UK
        varchar facultad
    }
    PLAN_ESTUDIO {
        int plan_id PK
        int programa_id FK
        varchar codigo UK
        smallint anio_inicio
        boolean vigente
    }
    ASIGNATURA {
        int asignatura_id PK
        varchar codigo UK
        varchar nombre
        smallint creditos "1 a 10"
    }
    PLAN_ASIGNATURA {
        int plan_id PK,FK
        int asignatura_id PK,FK
        smallint semestre
    }
    PRERREQUISITO {
        int asignatura_id PK,FK
        int prerrequisito_id PK,FK
    }
    PERIODO_ACADEMICO {
        int periodo_id PK
        varchar codigo UK "AAAA-S"
        date fecha_inicio
        date fecha_fin
        date fecha_limite_cancelacion
        boolean es_vigente "solo uno TRUE"
    }
    GRUPO {
        int grupo_id PK
        int asignatura_id FK
        int periodo_id FK
        smallint numero
        smallint capacidad "1 a 60"
        int docente_id FK "obligatorio si OFERTADO"
        varchar estado "PLANEADO OFERTADO CERRADO"
    }
    DOCENTE {
        int docente_id PK
        varchar documento UK
        varchar nombres
        varchar apellidos
        varchar email UK
        varchar tipo_vinculacion
        boolean activo
        smallint max_grupos_periodo
    }
    DOCENTE_ASIGNATURA {
        int docente_id PK,FK
        int asignatura_id PK,FK
    }
    ESTUDIANTE {
        int estudiante_id PK
        varchar codigo UK
        varchar documento UK
        varchar nombres
        varchar apellidos
        varchar email UK
        int plan_id FK
        varchar estado "ACTIVO INACTIVO GRADUADO"
        smallint max_creditos
        date fecha_ingreso
    }
    HISTORIAL_ACADEMICO {
        int historial_id PK
        int estudiante_id FK
        int asignatura_id FK
        int periodo_id FK
        numeric nota "0.0 a 5.0"
        boolean aprobada "calculada nota >= 3.0"
    }
    DISPONIBILIDAD {
        int disponibilidad_id PK
        int estudiante_id FK
        int asignatura_id FK
        int periodo_id FK
        timestamptz fecha
    }
    MATRICULA {
        int matricula_id PK
        int estudiante_id FK
        int grupo_id FK
        int asignatura_id FK
        int periodo_id FK
        varchar estado "MATRICULADA CANCELADA"
        timestamptz fecha_matricula
        timestamptz fecha_cancelacion
        numeric nota
    }
    AUDITORIA_MATRICULA {
        bigint auditoria_id PK
        int matricula_id
        varchar accion
        varchar estado_anterior
        varchar estado_nuevo
        numeric nota_anterior
        numeric nota_nueva
        name usuario
        timestamptz fecha
    }
```

## Cardinalidades principales

| Relación | Cardinalidad | Explicación |
|---|---|---|
| Programa → Plan de estudio | 1 : N | Un programa puede tener varias versiones de plan |
| Plan de estudio ↔ Asignatura | N : M | Se resuelve con `plan_asignatura` (una asignatura puede estar en varios planes) |
| Asignatura ↔ Asignatura (prerrequisito) | N : M | Relación de la tabla consigo misma, resuelta con `prerrequisito` |
| Asignatura → Grupo | 1 : N | Una asignatura puede tener varios grupos en un período |
| Período → Grupo | 1 : N | Cada grupo pertenece a un solo período |
| Docente → Grupo | 0..1 : N | Un grupo tiene a lo sumo un docente; un docente, hasta `max_grupos_periodo` grupos por período |
| Docente ↔ Asignatura | N : M | `docente_asignatura`: qué materias está habilitado para dictar |
| Plan de estudio → Estudiante | 1 : N | Cada estudiante pertenece a un plan (y por ende a un programa) |
| Estudiante → Disponibilidad | 1 : N | Una por asignatura y período (`UNIQUE`) |
| Disponibilidad → Matrícula | 1 : 0..1 | Solo se matricula lo disponibilizado (FK compuesta), una vez por período |
| Grupo → Matrícula | 1 : N | Hasta `capacidad` matrículas activas |
| Matrícula → Auditoría | 1 : N | Cada matrícula, cancelación o calificación deja un registro |
