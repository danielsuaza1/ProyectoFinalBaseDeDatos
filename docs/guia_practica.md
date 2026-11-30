# Guía práctica: cómo usar el Sistema de Matrícula UTP

Esta guía te lleva paso a paso por el sistema, como si fueras cada uno de sus usuarios: la oficina de registro, un estudiante, un docente y alguien de BI. Todos los comandos están probados y los resultados que se muestran son reales.

**Integrantes:** Daniel Suaza Cortes · Samuel Steven Tabares Rivas · Juan Camilo Marulanda Pérez

> Tranquilo con los errores: en esta guía **muchos errores son a propósito**. Cuando la base dice `ERROR: RN-12 ...` significa que la regla funcionó.

---

## 0. Qué es "el programa"

El proyecto es una **base de datos PostgreSQL** llamada `matricula_utp`. No tiene pantallas propias: se usa escribiendo consultas SQL con alguna de estas dos herramientas:

| Herramienta | Qué es | Cuándo usarla |
|---|---|---|
| **psql** | La terminal de PostgreSQL (texto) | Para seguir esta guía y para la demo de la sustentación |
| **DBeaver** | Programa con ventanas (lo vimos en clase) | Para ver el diagrama, explorar tablas y escribir consultas con autocompletado |

Hay **5 usuarios**, y cada uno puede hacer cosas distintas:

| Usuario | Contraseña (solo pruebas) | Es como... |
|---|---|---|
| `app_owner` | `OwnerUTP2026` | El administrador técnico: dueño de todo |
| `usr_registro` | `RegistroUTP2026` | La oficina de registro |
| `usr_estudiante` | `EstudianteUTP2026` | Un estudiante |
| `usr_docente` | `DocenteUTP2026` | Un docente |
| `usr_bi` | `BiUTP2026` | Alguien que solo mira reportes |

---

## 1. Montar la base de datos (una sola vez, o cuando quieras empezar de cero)

Abre la **Terminal** (en Mac: `Cmd + Espacio`, escribe "Terminal"), entra a la carpeta del proyecto y ejecuta el script:

```bash
cd ~/Documents/ProyectoFinalBaseDeDatos
SUPERUSUARIO=$(whoami) ./ejecutar_todo.sh
```

> En Windows o si tu superusuario se llama `postgres`, mira la sección "Cómo montarla" del README.

**Qué deberías ver** al final: una tabla con 51 pruebas, todas con ✅, y este resumen:

```
 total | aprobadas | fallidas
    51 |        51 |        0
```

Ese mismo comando **borra todo y lo vuelve a crear**, así que si en algún momento dañas los datos practicando, solo vuelve a ejecutarlo.

---

## 2. Entrar a la base y moverse por ella

Entra como el administrador:

```bash
psql -h localhost -U app_owner -d matricula_utp
```

Si te pide contraseña, escribe `OwnerUTP2026` (no se ve mientras escribes; es normal). Vas a ver algo así:

```
matricula_utp=>
```

Eso significa que ya estás dentro. Prueba estos comandos de psql (empiezan con `\` y **no** llevan punto y coma):

| Comando | Qué hace |
|---|---|
| `\dn` | Lista los schemas (deberías ver academico, docentes, estudiantes, matricula, reportes) |
| `\dt academico.*` | Lista las tablas del schema academico |
| `\d estudiantes.estudiante` | Muestra las columnas y restricciones de una tabla |
| `\dv reportes.*` | Lista las vistas de reportes |
| `\x` | Activa/desactiva la vista vertical (útil cuando una tabla es muy ancha) |
| `\q` | Salir |

Las consultas SQL **sí** terminan en punto y coma `;`. Si se te olvida, psql espera más texto: escribe `;` y Enter.

---

## 3. Conocer los datos de prueba

Todavía como `app_owner`, mira quién está en el sistema:

```sql
SELECT estudiante_id, codigo, nombres, apellidos, estado, max_creditos
FROM estudiantes.estudiante ORDER BY estudiante_id;
```

Vas a ver 12 estudiantes. Los importantes para esta guía:

| id | Estudiante | Situación |
|---|---|---|
| 9 | Isabel Correa | Aprobó el primer semestre y **no ha hecho nada este período** → la usaremos de ejemplo |
| 3 | Luis Montoya | Quiere Bases de Datos, pero el grupo ya está lleno |
| 5 | Felipe Aristizábal | Está **INACTIVO** |

Las asignaturas y sus ids:

```sql
SELECT asignatura_id, codigo, nombre, creditos FROM academico.asignatura ORDER BY asignatura_id;
```

| id | Código | Asignatura |
|---|---|---|
| 4 | IS201 | Matemáticas II |
| 5 | IS202 | Programación II |
| 8 | IS301 | Estructuras de Datos |
| 10 | IS401 | Bases de Datos |

Y la oferta de grupos del semestre actual, con sus cupos:

```sql
SELECT grupo_id, asignatura_codigo, grupo, docente, capacidad, inscritos, cupos_disponibles
FROM academico.v_oferta_grupos WHERE es_vigente ORDER BY asignatura_codigo, grupo;
```

| grupo_id | Asignatura | Docente | Cupos |
|---|---|---|---|
| 13 | IS201 grupo 1 | Carlos Ramírez | 27 |
| 15 | IS202 grupo 1 | Laura Gómez | 28 |
| 21 | IS401 grupo 1 | Marcela Torres | **0 (lleno)** |
| 12 | IS101 grupo 2 | *(sin docente)* | 25, pero no se puede matricular |

> `grupo_id` es el número que se usa para matricular. No confundir con el número de grupo (1, 2...).

---

## 4. Caso práctico: Isabel se matricula

### 4.1 Consultar qué puede tomar

```sql
SELECT * FROM matricula.fn_asignaturas_disponibilizables(9);
```

Resultado (resumido):

```
 codigo | asignatura      | ya_aprobada | cumple_prerrequisitos | puede_disponibilizar
--------+-----------------+-------------+-----------------------+---------------------
 IS101  | Matemáticas I   | t           | t                     | f
 IS201  | Matemáticas II  | f           | t                     | t
 IS202  | Programación II | f           | t                     | t
 IS301  | Estructuras ... | f           | f                     | f
```

Se lee así: IS101 ya la aprobó, así que no puede volver a tomarla. IS201 e IS202 sí puede tomarlas. IS301 todavía no, porque le faltan prerrequisitos.

### 4.2 Disponibilizar (paso obligatorio antes de matricular)

```sql
SELECT matricula.fn_disponibilizar(9, 4);   -- Matemáticas II
SELECT matricula.fn_disponibilizar(9, 5);   -- Programación II
```

Cada una devuelve un número (el id de la disponibilidad). Eso significa que funcionó.

### 4.3 Provocar un error a propósito: prerrequisitos

```sql
SELECT matricula.fn_disponibilizar(9, 8);   -- Estructuras de Datos
```

```
ERROR:  RN-04: el estudiante no ha aprobado los prerrequisitos de la asignatura
```

La base no lo deja, porque Isabel no ha aprobado Programación II ni Matemáticas Discretas.

### 4.4 Matricular en un grupo

```sql
SELECT matricula.fn_matricular(9, 13);   -- IS201 grupo 1
SELECT matricula.fn_matricular(9, 15);   -- IS202 grupo 1
```

Cada una devuelve el **id de la matrícula**, por ejemplo `63` y `64`. **Anota esos dos números**, los vas a usar en los pasos 5 y 6. Tus números pueden ser diferentes; usa los que te salgan a ti.

### 4.5 Más errores a propósito

Matricular otra vez la misma materia:

```sql
SELECT matricula.fn_matricular(9, 13);
```

```
ERROR:  RN-11: el estudiante ya matriculó (o canceló) esta asignatura en el período
```

Luis intenta entrar a Bases de Datos, que está lleno:

```sql
SELECT matricula.fn_matricular(3, 21);
```

```
ERROR:  RN-12: el grupo no tiene cupos disponibles (capacidad 2)
```

Isabel intenta entrar a un grupo sin docente (IS101 grupo 2):

```sql
SELECT matricula.fn_matricular(9, 12);
```

```
ERROR:  RN-13: el grupo no está ofertado (estado: PLANEADO)
```

Un grupo sin docente queda en estado PLANEADO y nadie se puede matricular en él.

### 4.6 Ver cómo quedó

```sql
SELECT m.matricula_id, a.codigo, a.nombre, m.estado, m.nota
FROM matricula.matricula m JOIN academico.asignatura a USING (asignatura_id)
WHERE m.estudiante_id = 9 AND m.periodo_id = academico.fn_periodo_vigente();
```

```
 matricula_id | codigo |     nombre      |   estado    | nota
--------------+--------+-----------------+-------------+------
           63 | IS201  | Matemáticas II  | MATRICULADA |
           64 | IS202  | Programación II | MATRICULADA |
```

Sal de psql con `\q`.

---

## 5. Ahora eres un estudiante: cancelar una materia

Entra como estudiante:

```bash
psql -h localhost -U usr_estudiante -d matricula_utp
```

(contraseña `EstudianteUTP2026`)

Cancela Programación II (usa el número que anotaste, aquí `64`):

```sql
SELECT matricula.fn_cancelar(64);
```

Mira cómo el cupo se liberó solo:

```sql
SELECT asignatura_codigo, grupo, inscritos, cupos_disponibles
FROM academico.v_oferta_grupos WHERE grupo_id = 15;
```

Intenta cancelarla otra vez:

```sql
SELECT matricula.fn_cancelar(64);
```

```
ERROR:  RN-15: la matrícula 64 ya está cancelada y no admite cambios
```

Y ahora intenta "hacer trampa" escribiendo directo en la tabla:

```sql
INSERT INTO matricula.matricula (estudiante_id, grupo_id) VALUES (9, 18);
```

```
ERROR:  permission denied for table matricula
```

El estudiante **solo** puede usar las funciones, que revisan todas las reglas. Sal con `\q`.

---

## 6. Ahora eres un docente: calificar

```bash
psql -h localhost -U usr_docente -d matricula_utp
```

(contraseña `DocenteUTP2026`)

Mira los estudiantes del grupo de Matemáticas II (grupo_id 13):

```sql
SELECT m.matricula_id, e.codigo, e.nombres, e.apellidos, m.estado, m.nota
FROM matricula.matricula m JOIN estudiantes.estudiante e USING (estudiante_id)
WHERE m.grupo_id = 13 ORDER BY e.apellidos;
```

Califica a Isabel con 4.3 (usa su matricula_id, aquí `63`):

```sql
SELECT matricula.fn_calificar(63, 4.3);
```

Prueba que el docente **no** puede matricular:

```sql
SELECT matricula.fn_matricular(9, 18);
```

```
ERROR:  permission denied for function fn_matricular
```

> Si intentas `SELECT email FROM estudiantes.estudiante;` también te dirá permiso denegado: el docente solo ve código y nombre de los estudiantes. Sal con `\q`.

---

## 7. De vuelta como administrador: historial y auditoría

```bash
psql -h localhost -U app_owner -d matricula_utp
```

La nota pasó sola al historial académico (lo hizo un trigger):

```sql
SELECT a.codigo, h.nota, h.aprobada
FROM estudiantes.historial_academico h JOIN academico.asignatura a USING (asignatura_id)
WHERE h.estudiante_id = 9 ORDER BY a.codigo;
```

```
 codigo | nota | aprobada
--------+------+----------
 IS101  |  3.9 | t
 IS102  |  4.1 | t
 IS103  |  4.0 | t
 IS201  |  4.3 | t
```

Y la auditoría guardó **quién** hizo cada cosa:

```sql
SELECT matricula_id, accion, estado_anterior, estado_nuevo, nota_nueva, usuario, fecha
FROM matricula.auditoria_matricula WHERE matricula_id IN (63, 64) ORDER BY auditoria_id;
```

```
 matricula_id |    accion    | estado_anterior | estado_nuevo | nota_nueva |    usuario
--------------+--------------+-----------------+--------------+------------+----------------
           63 | MATRICULA    |                 | MATRICULADA  |            | app_owner
           64 | MATRICULA    |                 | MATRICULADA  |            | app_owner
           64 | CANCELACION  | MATRICULADA     | CANCELADA    |            | usr_estudiante
           63 | CALIFICACION |                 |              |        4.3 | usr_docente
```

Fíjate en la columna `usuario`: la cancelación quedó a nombre de `usr_estudiante` y la nota a nombre de `usr_docente`. Sal con `\q`.

---

## 8. Ahora eres BI: ver reportes

```bash
psql -h localhost -U usr_bi -d matricula_utp
```

(contraseña `BiUTP2026`)

```sql
SELECT * FROM v_resumen_periodo;
SELECT * FROM v_oferta_academica WHERE periodo = '2026-2';
SELECT * FROM v_estado_matricula_estudiante WHERE periodo = '2026-2';
SELECT * FROM v_carga_docente;
SELECT * FROM v_rendimiento_asignatura_docente;
SELECT * FROM v_cancelaciones_asignatura;
```

> Truco: si una tabla se ve muy apretada, escribe `\x` antes de la consulta.

Después de lo que hiciste, el resumen de 2026-2 debería mostrar **una matrícula activa y una cancelación más** que al principio.

Intenta ver los datos crudos:

```sql
SELECT * FROM matricula.matricula;
```

```
ERROR:  permission denied for schema matricula
```

BI solo ve las vistas de resumen. Sal con `\q`.

---

## 9. Usar DBeaver (la versión con ventanas)

1. Abre DBeaver → botón **Nueva conexión** (el enchufe con un +) → **PostgreSQL** → Siguiente.
2. Llena: **Host** `localhost`, **Puerto** `5432`, **Base de datos** `matricula_utp`, **Usuario** `app_owner`, **Contraseña** `OwnerUTP2026`. Clic en **Probar conexión** y luego **Finalizar**.
3. En el panel izquierdo despliega `matricula_utp` → `Schemas`: verás los 5 schemas con sus tablas, vistas y funciones.
4. **Diagrama:** clic derecho sobre un schema (o sobre la base) → **Ver diagrama**.
5. **Escribir consultas:** clic derecho en la conexión → **Editor SQL** → **Nuevo script**. Pega cualquier consulta de esta guía y ejecútala con `Ctrl + Enter` (`Cmd + Enter` en Mac).

Para practicar los roles en DBeaver, crea otra conexión igual pero con el usuario `usr_estudiante`, `usr_docente` o `usr_bi`.

---

## 10. Volver a empezar

Cuando termines de practicar (o antes de la sustentación), deja la base como nueva:

```bash
cd ~/Documents/ProyectoFinalBaseDeDatos
SUPERUSUARIO=$(whoami) ./ejecutar_todo.sh
```

> Si DBeaver está conectado, el script lo desconecta solo: el script 00 usa `DROP DATABASE ... WITH (FORCE)`. Después, en DBeaver, vuelve a conectar.

---

## 11. Chuleta: qué significa cada error

| Código | Significa |
|---|---|
| RN-01 | El estudiante no está ACTIVO |
| RN-02 | No es el período vigente |
| RN-03 | La materia no está en el plan del estudiante |
| RN-04 | Faltan prerrequisitos aprobados |
| RN-05 | La materia ya fue aprobada |
| RN-06 | `chk_grupo_ofertado_con_docente`: un grupo sin docente no se puede ofertar |
| RN-07 | El docente está inactivo o no está habilitado para esa materia |
| RN-08 | El docente ya tiene su máximo de grupos en el período |
| RN-09 | No se puede bajar la capacidad por debajo de los inscritos |
| RN-10 | La materia no fue disponibilizada (o ya se había disponibilizado) |
| RN-11 | Ya matriculó (o canceló) esa materia en el período |
| RN-12 | El grupo no tiene cupos |
| RN-13 | El grupo no está ofertado |
| RN-14 | Supera el tope de créditos |
| RN-15 | La matrícula ya está cancelada o no existe |
| RN-17 | Venció el plazo de cancelación |
| RN-18 | No se cancela una materia ya calificada |
| RN-19 | Problema al calificar (cancelada, otro período o nota borrada) |
| RN-20 | Las matrículas no se borran ni se les cambia el grupo |
| `permission denied` | Ese usuario no tiene permiso para eso (también es a propósito) |
