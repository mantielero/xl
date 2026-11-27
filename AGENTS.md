# AGENTS.md — Evolución de `xl` (Nim) hacia paridad con calamine / rust_xlsxwriter / umya / OpenXLSX / xlsxio

Este documento es la guía de trabajo para el agente que ejecuta el plan. Léelo entero antes de tocar código y consúltalo al empezar cada fase.

## 1. Objetivo

Ampliar `khchen/xl` (https://github.com/khchen/xl; librería Nim pura para leer, crear y modificar `.xlsx`/`.xltx`, dependencia actual: `zippy`) hasta cubrir, en Nim y sin bindings C obligatorios:

1. **Lectura en streaming** de ficheros grandes con memoria acotada (nivel calamine / xlsxio).
2. **Escritura en streaming** de memoria constante (nivel rust_xlsxwriter / libxlsxwriter).
3. **Edición sin pérdida** de ficheros existentes (abrir → modificar → guardar sin romper lo que no se entiende).
4. **Funcionalidad rica**: estilos completos, paneles, validación, formato condicional, tablas, imágenes, gráficos (preservar primero, crear después).
5. **Fórmulas**: lectura/escritura correctas; evaluador solo como paquete aparte.

### 1.1 Código de referencia (upstream)

El proyecto original está copiado en **`upstream/xl/`** (origen: https://github.com/khchen/xl). Es la **línea base y fuente de verdad del estado actual**:

- `upstream/xl/` es **solo lectura**: no lo modifiques, no lo reformatees y no lo borres. Si se necesita un cambio, se hace en `src/`.
- La librería evolucionada vive en `src/`. Puedes **reutilizar y adaptar código de `upstream/xl/`** al construir `src/`, conservando la atribución y la licencia originales (revisa `upstream/xl/LICENSE` y copia el aviso de copyright a `NOTICE`/cabeceras donde corresponda).
- Los benchmarks y los tests de paridad comparan siempre `src/` contra la línea base compilada desde `upstream/xl/` (por ejemplo con `--path:upstream/xl/src`; verifica la ruta real de su código fuente antes de usarla).
- Si el upstream se actualiza, no lo mezcles automáticamente: registra en `docs/DECISIONS.md` qué commit de upstream es la línea base (anota el hash en `upstream/BASELINE.md`) y qué cambios se absorben.
- Su API pública actual es el contrato de compatibilidad (regla 5 de la sección 2): los tests de la Fase 0 deben fijarla (*golden tests* de comportamiento) antes de refactorizar.

## 2. Reglas del agente (obligatorias)

- **Idioma:** todo el código, identificadores, comentarios, nombres de tests, mensajes de commit y documentación nueva deben estar en inglés. Los ficheros ya existentes en español (incluido este `AGENTS.md`) no se reescriben salvo petición explícita.
- **No asumas nada sobre el estado actual de `xl`.** Las "carencias" listadas en este plan son hipótesis. La Fase 0 las verifica leyendo el código de `upstream/xl/`. Si el código contradice este documento, manda el código; anota la discrepancia en `docs/AUDIT.md`.
- **Trabaja por fases y por tareas pequeñas.** Una tarea = un commit con tests. No empieces una fase sin que la anterior cumpla su criterio de salida (sección 8).
- **Tests continuos.** Después de cada cambio: `nimble test`. Nunca dejes el árbol en rojo al terminar una tarea.
- **Compatibilidad de API.** No rompas la API pública existente sin añadir un alias o deprecación (`{.deprecated: "usa X".}`) y una nota en `CHANGELOG.md`.
- **Lossless por defecto.** Lo que no se entiende, se conserva byte a byte. Perder datos de un fichero del usuario es el peor fallo posible.
- **Sin dependencias nuevas sin justificarlo** en `docs/DECISIONS.md`. Dependencias opcionales detrás de un flag `-d:`.
- **Seguridad desde el principio** (sección 7): todo fichero de entrada es hostil.
- **No inventes APIs de Nim ni de zippy.** Comprueba en el código fuente o la documentación instalada antes de usarlas. Si dudas, escribe un test mínimo que lo demuestre.
- **No afirmes rendimiento sin medirlo.** Todo cambio "de rendimiento" lleva un benchmark antes/después en `bench/`.
- Si una tarea es mucho mayor de lo estimado, **para y divídela** en `docs/TODO.md` en vez de entregar algo a medias.

## 3. Estructura objetivo del repositorio

```
upstream/
  xl/                         # copia de https://github.com/khchen/xl (SOLO LECTURA, línea base)
  BASELINE.md                 # commit/versión de upstream usado como base
xl.nimble
src/
  xl.nim                      # reexporta la API pública
  xl/
    zipio/                    # lectura/escritura ZIP (streaming, ZIP64)
    opc/                      # [Content_Types], .rels, partes, dirty tracking
    xmlio/
      tokenizer.nim           # pull-tokenizer sin DOM (camino crítico)
      spandom.nim             # DOM de spans para partes pequeñas
      writer.nim              # escritura XML por buffers con escape
    model/                    # workbook, sheet, cell, styles, names...
    reader/                   # lector streaming + lector completo
    writer/                   # escritor streaming + escritor completo
    features/                 # validation, condfmt, tables, drawing, chart...
    formula/                  # tokenizador/AST/refs/_xlfn
    util/                     # fechas, A1/R1C1, autofit, números
tests/
  unit/  integration/  roundtrip/  fuzz/  fixtures/
bench/                        # benchmarks reproducibles + scripts de comparación
docs/
  AUDIT.md  DECISIONS.md  COMPAT.md  TODO.md
tools/
  xl_cli.nim                  # info, dump, to-csv, diff, validate
```

Mueve el código existente a esta estructura de forma gradual (con reexports), no de golpe.

## 4. Comandos de referencia

Ajusta si el proyecto ya define otros; documenta cualquier cambio en `docs/DECISIONS.md`.

```bash
nimble test                                    # tests unitarios e integración
nim c -r -d:release --mm:orc tests/unit/ttokenizer.nim
nim c -d:release --mm:orc --threads:on bench/bench_read.nim
nim c -d:danger --mm:orc --threads:on bench/bench_read.nim   # medición final
```

Compila los tests también con `--mm:orc` y con `-d:useMalloc` + sanitizers (`--passC:-fsanitize=address,undefined --passL:-fsanitize=address,undefined`) en el job de CI de seguridad.

## 5. Decisión de XML (ya tomada; no la reabras sin datos)

No dependas de una librería XML genérica en el camino crítico.

1. **Camino crítico** (`sheetN.xml`, `sharedStrings.xml`): tokenizador pull propio en `xmlio/tokenizer.nim`.
   - Opera sobre un buffer (`ptr char` + `len`) y emite eventos como slices (inicio, longitud), sin crear `string` por evento.
   - Decodifica entidades solo si el slice contiene `&` (ruta rápida con `memchr`). Soporta `&amp; &lt; &gt; &quot; &apos;`, `&#N;`, `&#xH;` y los escapes `_xHHHH_` de OOXML en las cadenas.
   - Resuelve prefijos de namespace una vez en la raíz y compara por nombre local (algunos generadores usan `x:row`). Soporta **OOXML Strict** (URIs de namespace distintas, p. ej. `http://purl.oclc.org/ooxml/spreadsheetml/main`).
   - Maneja BOM UTF-8, `xml:space="preserve"`, CDATA, comentarios y PIs (se ignoran). Entrada UTF-8; UTF-16 se rechaza con error claro.
   - API de entrada incremental (trozos con acarreo) para soportar inflate en streaming.
2. **Partes pequeñas editables** (`workbook.xml`, `styles.xml`, `.rels`, `[Content_Types].xml`, drawings): `xmlio/spandom.nim`, un DOM donde cada nodo guarda índices al buffer original; los subárboles no modificados se reserializan como bytes crudos. Como puente inicial se puede usar `std/xmltree` o la librería `smelly` (guzba), anotándolo en `DECISIONS.md`.
3. **Escritura**: sin librería. Buffers `string` preasignados + función de escape con ruta rápida (si no hay caracteres especiales, un único `add`).

**Puerta de decisión (Fase 1, tarea 1.4):** benchmark del tokenizador propio contra `std/parsexml` y `smelly` sobre un `sheet.xml` de ≥1M filas. Registra los resultados en `DECISIONS.md`. Si el tokenizador propio no es claramente más rápido que `smelly` en el DOM de partes pequeñas, usa `smelly` ahí y reserva el tokenizador para streaming.

## 6. Fases y tareas

Cada tarea indica entregable y verificación. Marca con `[x]` en este fichero al completarla.

### Fase 0 — Cimientos (no añadir funcionalidad todavía)

- [x] **0.1 Auditoría.** Lee todo el código de `upstream/xl/` (fuentes, tests, ejemplos y README). Produce `docs/AUDIT.md` con una matriz *característica × (leer / escribir / preservar al guardar)* para: estilos, rich strings, fórmulas, hipervínculos, merged cells, insert/delete filas y columnas (¿ajusta fórmulas, merges, nombres, validaciones?), freeze panes, autofiltro, validación, formato condicional, tablas, imágenes, gráficos, comentarios, nombres definidos, macros, propiedades del documento. Incluye cómo usa `zippy` (¿carga el ZIP entero? ¿descomprime a `string`?) y cómo parsea XML (¿`std/xmlparser`?). *Verificación:* cada fila cita fichero y función.
- [ ] **0.2 Corpus de pruebas.** `tests/fixtures/`: ficheros reales de los repos de test de calamine, openpyxl, libxlsxwriter/rust_xlsxwriter, Apache POI y ClosedXML. **Comprueba la licencia de cada fixture** y documéntala en `tests/fixtures/LICENSES.md`; excluye lo que no pueda redistribuirse y descríbelo en un script de descarga. Incluye casos: prefijos de namespace distintos, Strict OOXML, hojas ocultas, celdas vacías/mixtas, sharedStrings con rich text, 1904, fechas, errores, fórmulas compartidas, arrays.
- [ ] **0.3 Harness de paridad XML.** Utilidad que compara dos XML elemento a elemento ignorando el orden de atributos y el espaciado. Es la base del método: generar el mismo fichero con `xl` y compararlo con uno creado por Excel (como hacen libxlsxwriter y rust_xlsxwriter).
- [ ] **0.4 Pruebas diferenciales de lectura.** Script que lee cada fixture con `xl` y con calamine/openpyxl (en un entorno aparte) y compara valores de celda. Los datos de referencia pueden precalcularse y guardarse como JSON.
- [ ] **0.5 Benchmarks base.** `bench/`: conjuntos 1M filas × 10 columnas (números, cadenas, fechas). Medir `upstream/xl/` (línea base) contra calamine, xlsxio, libxlsxwriter, rust_xlsxwriter y OpenXLSX: tiempo, pico de RAM y tamaño de salida. Resultados en `bench/RESULTS.md`.
- [ ] **0.6 CI.** Compilar y testear en Linux, macOS y Windows. Job extra con sanitizers.
- [ ] **0.7 Congelar el contrato.** Registrar en `upstream/BASELINE.md` el commit de upstream. Convertir los tests y ejemplos de `upstream/xl/` en tests de comportamiento ejecutables contra `src/` (golden tests de la API pública actual).

**Salida de Fase 0:** `AUDIT.md`, corpus, harness y línea base de benchmarks commiteados.

### Fase 1 — ZIP, OPC y round-trip sin pérdida

- [ ] **1.1 Capa ZIP.** `zipio`: abrir por mmap o lectura acotada; directorio central; **ZIP64**; entradas *stored* y *deflate*; data descriptors (bit 3). Si `zippy` no ofrece inflate incremental, implementa **inflate en streaming** (ventana de 32 KB) o propón una API a zippy; documenta la decisión. CRC32 rápido (slicing-by-8).
- [ ] **1.2 Capa OPC.** Partes, `[Content_Types].xml`, relaciones, resolución de rutas relativas. Todas las partes desconocidas se almacenan como bytes crudos.
- [ ] **1.3 Dirty tracking.** Solo se reserializan las partes modificadas; el resto se copia tal cual (si es posible, sin recomprimir).
- [ ] **1.4 Tokenizador y spandom.** Según la sección 5, con tests unitarios exhaustivos de entidades, namespaces, Strict, BOM y chunk boundaries (el tokenizador debe dar el mismo resultado partiendo la entrada en trozos de 1 byte, 7 bytes, 4 KB…). Incluye la puerta de decisión con benchmark.
- [ ] **1.5 Migrar el código de `upstream/xl/` a `src/`** sobre el nuevo núcleo sin cambiar la API pública; los golden tests de 0.7 deben pasar.
- [ ] **1.6 Round-trip.** Test: abrir → guardar sin cambios cada fixture → las partes no modificadas son idénticas byte a byte; abrir → modificar una celda → solo cambian las partes afectadas.

**Salida:** round-trip sin pérdida del corpus completo; tests y fuzzing básico del tokenizador sin crashes.

### Fase 2 — Lector en streaming

- [ ] **2.1 Iterador de filas** (`for row in sheet.rows`) con celdas tipadas: `s`, `str`, `inlineStr`, `b`, `e`, `d`, `n`; celdas vacías y huecos.
- [ ] **2.2 SharedStrings en tres modos:** en memoria, índice de offsets perezoso, y mmap. Selección por opción.
- [ ] **2.3 Fechas.** Detectar celdas de fecha por `numFmtId` (integrados 14–22 y 45–47) y análisis de formatos personalizados; soporte 1900 y 1904; conversión a `DateTime`/`Time` de Nim sin ambigüedad de huso horario.
- [ ] **2.4 Fórmulas.** Leer texto de fórmula, valor cacheado, fórmulas compartidas (`t="shared"`, expandir con traducción de referencias relativas) y de matriz (`t="array"`).
- [ ] **2.5 Metadatos de hoja:** merged cells, hojas ocultas, filas/columnas ocultas, nombres definidos, dimensión.
- [ ] **2.6 Parsing rápido de números.** Medir `parseFloat` frente a una implementación Eisel-Lemire; adoptar la mejor con test de equivalencia contra `strtod` sobre ≥1M valores aleatorios.
- [ ] **2.7 Lectura paralela por hoja** (`--threads:on`, sin estado compartido mutable).
- [ ] **2.8 Diferenciales.** Todos los fixtures coinciden con calamine/openpyxl.

**Salida:** lectura de 1M × 10 con RAM acotada (objetivo: pico independiente del número de filas, salvo el modo de sharedStrings en memoria) y tiempo del mismo orden que calamine. Si no se alcanza, documenta la brecha y el motivo en `bench/RESULTS.md`.

### Fase 3 — Escritor de memoria constante

- [ ] **3.1 Registro de formatos** con deduplicación (fuente, relleno, borde, alineación, protección, numFmt) y volcado de `styles.xml` al cierre.
- [ ] **3.2 Escritor streaming.** Filas ascendentes escritas directamente a la entrada ZIP. Cadenas con `inlineStr` (modo constante) o sharedStrings en fichero temporal (modo normal).
- [ ] **3.3 Orden de elementos del esquema.** Antes de `sheetData` (sheetViews, cols, sheetFormatPr) se fijan antes de la primera fila. Después (mergeCells, autoFilter, conditionalFormatting, dataValidations, hyperlinks, pageSetup, drawing, tableParts) se bufferizan y se emiten al cierre. Respeta el orden del esquema ECMA-376.
- [ ] **3.4 Validación de límites de Excel:** 1 048 576 filas × 16 384 columnas, 32 767 caracteres por celda, nombres de hoja ≤31 caracteres sin `[]:*?/\`, sin duplicados (insensible a mayúsculas).
- [ ] **3.5 Números.** Formateo float *shortest round-trip* y enteros rápidos; enteros >2^53 con opción de escribir como cadena.
- [ ] **3.6 Paridad.** Para cada característica escrita, un test de paridad XML contra un fichero de referencia creado en Excel (harness 0.3).
- [ ] **3.7 Compresión por bloques en paralelo** (opcional, solo si el benchmark lo justifica).

**Salida:** escribir 1M × 10 con memoria constante; el fichero abre sin reparaciones en LibreOffice (verificación automática en CI) y pasa la paridad XML.

### Fase 4 — Ergonomía Nim

- [ ] **4.1 Mapeo de tipos:** `toSheet[T](seq[T])` y `fromSheet[T](sheet)` para `object`/tuplas por macros, con pragma `{.xlColumn: "Nombre".}`; `Option[T]` para celdas vacías; `DateTime`/`Time`.
- [ ] **4.2 Autofit** sin cargar fuentes: tablas embebidas de anchos de carácter (Calibri 11 por defecto, Arial) y la fórmula de ancho de columna de la especificación; caracteres CJK a doble ancho; saltos de línea para alto de fila.
- [ ] **4.3 CLI `xl`:** `info`, `dump`, `to-csv`, `diff`, `validate`.
- [ ] **4.4 Documentación:** `docs/COMPAT.md` con la matriz final de características y ejemplos ejecutables.

### Fase 5 — Funcionalidad de hoja (orden por valor/coste)

Para cada elemento: leer, escribir y **preservar al editar**; test de round-trip y de paridad XML.

- [ ] **5.1 Estilos completos:** `cellXfs`, `dxfs`, estilos con nombre, colores de tema e indexados, rich strings.
- [ ] **5.2 Vista y página:** freeze y split panes, autofiltro con columnas filtradas, filas/columnas ocultas, outline/agrupación, configuración de página, cabeceras/pies, áreas y títulos de impresión.
- [ ] **5.3 Reglas:** data validation (lista, rango, numérica, fecha, personalizada), formato condicional (`cellIs`, expresión, `colorScale`, `dataBar`, `iconSet`; extensiones x14 se **preservan**), nombres definidos.
- [ ] **5.4 Tablas** (`tableN.xml`), incluidas referencias estructuradas.
- [ ] **5.5 Comentarios:** notas legacy (comments + VML). Comentarios hilados: solo preservar.
- [ ] **5.6 Imágenes:** `drawingN.xml` con anclajes oneCell/twoCell/absolute; dimensiones leídas de la cabecera PNG/JPEG/GIF/BMP.
- [ ] **5.7 Gráficos:** **primero preservarlos al editar**; después, crear barras/columnas, líneas, tarta y dispersión.
- [ ] **5.8 Solo preservar:** tablas dinámicas, slicers, controles de formulario, objetos incrustados, enlaces externos, `vbaProject.bin` (`.xlsm`) con sus relaciones y content types.
- [ ] **5.9 Propiedades del documento:** `core.xml`, `app.xml`, `custom.xml`.
- [ ] **5.10 Sparklines** (extensión x14).

### Fase 6 — Seguridad avanzada y cifrado

- [ ] **6.1 Lectura de ficheros cifrados** con contraseña (MS-OFFCRYPTO: contenedor CFB + cifrado agile AES). Evalúa dependencias criptográficas (p. ej. `nimcrypto`) y justifícalo en `DECISIONS.md`.
- [ ] **6.2 Protección de hoja y libro** (hash legacy y SHA-512).

### Fase 7 — Fórmulas

- [ ] **7.1 Reescritura de referencias.** Insertar/eliminar filas y columnas debe reescribir: fórmulas, merged cells, nombres definidos, rangos de formato condicional y validación, tablas, hipervínculos y anclajes de dibujos. Tests con casos borde (rangos que se parten, referencias absolutas/relativas, hojas externas).
- [ ] **7.2 Prefijos de funciones modernas** al escribir (`_xlfn.`, `_xlfn._xlws.`, `_xlpm.`) con una tabla mantenida en un único fichero; sin ellos Excel muestra `#NAME?`.
- [ ] **7.3 Fórmulas de matriz y arrays dinámicos** (`t="array"`, atributo `cm`, `metadata.xml`).
- [ ] **7.4 Parser de fórmulas:** tokenizador + AST para A1, R1C1, referencias 3D y estructuradas.
- [ ] **7.5 `fullCalcOnLoad`** como opción de escritura.
- [ ] **7.6 Evaluador como paquete aparte `xl_calc`** (grafo de dependencias + funciones núcleo). **Fuera del alcance del núcleo**; no empezar sin aprobación explícita.

## 7. Seguridad (aplica a todas las fases)

- Límites configurables con valores por defecto conservadores: tamaño máximo descomprimido por parte y total, ratio máximo de compresión, número máximo de entradas ZIP, profundidad máxima de XML, número máximo de entidades, longitud máxima de atributo.
- Rutas de entradas ZIP: rechazar `..`, rutas absolutas y nombres duplicados.
- Nunca resolver entidades externas ni DTD (se ignoran o se rechazan).
- Todo `raise` en el lector usa tipos de error propios (`XlError`, `XlLimitError`, `XlFormatError`), con mensaje y parte/posición.
- **Fuzzing:** mutador propio sobre el corpus y/o AFL++/libFuzzer sobre tokenizador, lector ZIP y lector de estilos. Criterio: sin crashes, sin consumo de memoria no acotado.

## 8. Criterios de salida por hito

| Hito | Fases | Se considera cumplido cuando |
|---|---|---|
| 1 | 0–1 | Round-trip sin pérdida del corpus; fuzzing del tokenizador/ZIP sin crashes; benchmarks base publicados |
| 2 | 2 | Lectura 1M × 10 con RAM acotada; diferenciales OK con calamine/openpyxl |
| 3 | 3–4 | Escritura 1M × 10 en memoria constante; paridad XML con ficheros de Excel; ficheros abren limpios en LibreOffice |
| 4 | 5 | Estilos, paneles, validación, formato condicional, tablas e imágenes verificados; gráficos y macros preservados al editar |
| 5 | 6–7 | Cifrado de lectura; reescritura de referencias; prefijos `_xlfn` |

## 9. Estilo de código y documentación

- Idioma: inglés para código, comentarios y documentación nueva (regla 2).
- Nim idiomático: `std/` primero, `func` cuando no haya efectos, `{.inline.}` solo con benchmark que lo justifique. Compila sin warnings.
- Nombres de tipos en `PascalCase`, procs en `camelCase`; API pública documentada con `##`.
- Cada módulo público incluye `runnableExamples`.
- `CHANGELOG.md` actualizado en cada fase; `docs/DECISIONS.md` con fecha, alternativa descartada y motivo.

## 10. Qué NO hacer

- No reescribir `xl` de cero ni cambiar su API pública de golpe.
- No añadir creación de gráficos completos ni evaluador de fórmulas antes de que preservación, streaming y paridad estén cerrados.
- No usar bindings C como atajo en el núcleo (se admiten como extras opcionales detrás de un flag y documentados).
- No dar por buena una característica sin test de round-trip y, cuando se escriba, test de paridad XML.
- No subir fixtures con licencia incompatible o datos personales.

## 11. Preguntas abiertas (resolver en Fase 0 y anotar en `DECISIONS.md`)

1. ¿`zippy` permite lectura incremental o mmap? Si no, ¿inflate propio o contribución a zippy?
2. ¿Qué parser XML usa `xl` hoy y qué parte del rendimiento actual se le debe?
3. ¿Qué características de las listadas ya existen (por ejemplo freeze panes) y con qué fidelidad?
4. ¿Licencia de `upstream/xl/` (revisa `upstream/xl/LICENSE`) y compatibilidad con los fixtures y dependencias previstas?
5. ¿Soporte de Nim mínimo (versión y gestor de memoria soportados)?
