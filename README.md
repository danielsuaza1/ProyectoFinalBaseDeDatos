# Sistema de Matrícula Académica – Proyecto Final Bases de Datos (UTP)

Base de datos en **PostgreSQL** para los procesos de matrícula del programa de Ingeniería de Sistemas y Computación:
disponibilidad de asignaturas, asignación de docentes, matrícula, cancelación, calificación y reportes.

**Integrantes:** Daniel Suaza Cortes · Samuel Steven Tabares Rivas · Juan Camilo Marulanda Pérez

## Cómo montarla

Requisitos: PostgreSQL 13 o superior (probado en 16) y `psql`.

### macOS / Linux (un solo comando)

```bash
./ejecutar_todo.sh
```

Si su superusuario no se llama `postgres` (en Mac con Homebrew suele ser su usuario de macOS):

```bash
SUPERUSUARIO=$(whoami) ./ejecutar_todo.sh
```

### Windows (PowerShell, desde la carpeta del proyecto)

```powershell
psql -U postgres -d postgres -f sql/00_setup_superusuario.sql
$env:PGPASSWORD = "OwnerUTP2026"
psql -h localhost -U app_owner -d matricula_utp -f sql/01_tablas.sql
psql -h localhost -U app_owner -d matricula_utp -f sql/02_funciones_triggers.sql
psql -h localhost -U app_owner -d matricula_utp -f sql/03_vistas.sql
psql -h localhost -U app_owner -d matricula_utp -f sql/04_permisos.sql
psql -h localhost -U app_owner -d matricula_utp -f sql/05_datos_prueba.sql
psql -h localhost -U app_owner -d matricula_utp -f sql/06_casos_prueba.sql
```

> El script `00` **borra y vuelve a crear** la base `matricula_utp`, así que se puede correr cuantas veces se quiera.

### DBeaver

Nueva conexión PostgreSQL → host `localhost`, puerto `5432`, base `matricula_utp`, usuario `app_owner`.
El diagrama ER sale con clic derecho sobre la base → *View Diagram*.

## Usuarios de prueba

Las contraseñas son **solo para el entorno local del proyecto**.

| Usuario | Contraseña | Rol | Qué puede hacer |
|---|---|---|---|
| `app_owner` | `OwnerUTP2026` | dueño | Crear y administrar todos los objetos (no es superusuario) |
| `usr_registro` | `RegistroUTP2026` | `rol_registro` | Catálogo, grupos, docentes y estudiantes; solo **ve** las matrículas |
| `usr_docente` | `DocenteUTP2026` | `rol_docente` | Ver sus grupos y calificar con `fn_calificar` |
| `usr_estudiante` | `EstudianteUTP2026` | `rol_estudiante` | Consultar la oferta; disponibilizar, matricular y cancelar **solo con funciones** |
| `usr_bi` | `BiUTP2026` | `rol_bi` | Leer **solo** las vistas del schema `reportes` |

## Estructura

```
sql/
  00_setup_superusuario.sql   Único script con superusuario: BD, roles y schemas
  01_tablas.sql               Tablas, PK, FK, CHECK, UNIQUE y comentarios
  02_funciones_triggers.sql   Reglas de negocio (triggers) y funciones API
  03_vistas.sql               Oferta con cupos y vistas de reportes (BI)
  04_permisos.sql             GRANT por rol (mínimo privilegio)
  05_datos_prueba.sql         Datos ficticios: 5 períodos, 2 programas, 12 estudiantes, 7 docentes
  06_casos_prueba.sql         51 pruebas automáticas (✅/❌) que terminan en ROLLBACK
docs/
  guia_practica.md            Paso a paso para usar el sistema con cada rol
  documentacion_tecnica.md    Arquitectura, schemas, roles, reglas y decisiones de diseño
  diagrama_er.md              Diagrama entidad-relación (GitHub lo dibuja) y cardinalidades
  diccionario_datos.md        Todas las tablas, columnas y restricciones (generado)
presentacion/
  Sustentacion_Matricula_UTP.pptx   Presentación de la sustentación (con notas del expositor)
  Sustentacion_Matricula_UTP.pdf    La misma presentación en PDF
  ejemplos_demo_dbeaver.txt         Ejemplos de uso para ejecutar en DBeaver, bloque por bloque
scripts/
  generar_diccionario.sql     Regenera docs/diccionario_datos.md desde la base
ejecutar_todo.sh              Corre todo en orden
PLAN_PROYECTO.md              Rúbrica cruzada con lo visto en clase
```

Para regenerar el diccionario después de cambiar tablas:

```bash
PGPASSWORD=OwnerUTP2026 psql -h localhost -U app_owner -d matricula_utp -At -f scripts/generar_diccionario.sql -o docs/diccionario_datos.md
```

## Schemas

| Schema | Contenido |
|---|---|
| `academico` | programa, plan_estudio, asignatura, plan_asignatura, prerrequisito, periodo_academico, grupo |
| `docentes` | docente, docente_asignatura |
| `estudiantes` | estudiante, historial_academico |
| `matricula` | disponibilidad, matricula, auditoria_matricula + funciones API |
| `reportes` | solo vistas: oferta, estado de matrícula, resumen del período, carga docente, rendimiento, cancelaciones |

## Funciones principales

```sql
-- ¿Qué puede disponibilizar el estudiante?
SELECT * FROM matricula.fn_asignaturas_disponibilizables(<estudiante_id>);
SELECT matricula.fn_disponibilizar(<estudiante_id>, <asignatura_id>);
SELECT matricula.fn_matricular(<estudiante_id>, <grupo_id>);
SELECT matricula.fn_cancelar(<matricula_id>);
SELECT matricula.fn_calificar(<matricula_id>, <nota>);
```

## Reportes (con `usr_bi`)

```sql
SELECT * FROM reportes.v_resumen_periodo;
SELECT * FROM reportes.v_oferta_academica WHERE periodo = '2026-2';
SELECT * FROM reportes.v_estado_matricula_estudiante WHERE periodo = '2026-2';
SELECT * FROM reportes.v_carga_docente;
SELECT * FROM reportes.v_rendimiento_asignatura_docente;
SELECT * FROM reportes.v_cancelaciones_asignatura;
```

## Estado de los entregables

- [x] Scripts SQL: schemas, roles, permisos, tablas, restricciones, vistas, funciones y triggers
- [x] Datos de prueba
- [x] Casos de prueba automáticos (51/51 aprobados)
- [x] [Diagrama entidad-relación](docs/diagrama_er.md)
- [x] [Diccionario de datos](docs/diccionario_datos.md)
- [x] [Documentación técnica](docs/documentacion_tecnica.md) (justificación de decisiones)
- [x] [Presentación para la sustentación](presentacion/Sustentacion_Matricula_UTP.pptx) ([PDF](presentacion/Sustentacion_Matricula_UTP.pdf))
- [x] [Guía práctica paso a paso](docs/guia_practica.md)
