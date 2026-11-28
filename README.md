# Oportunidades inmobiliarias en Baja California

Proyecto de consultoría de datos que busca zonas de Baja California donde la actividad turística y comercial (restaurantes, hoteles, vinícolas, boutiques) crece más rápido que la oferta de vivienda ejecutiva y oficinas de categoría media-alta.

**Alumna:** Alejandra Buelna Méndez
**Grupo:** 371
**Materia:** Patrones de comportamiento de datos
**Universidad:** Universidad Autónoma de Baja California (UABC)

## Cliente y pregunta de negocio

**Cliente:** inversionista privado del sector inmobiliario.

**Pregunta:** ¿En qué municipios o zonas de Baja California la actividad turística y comercial está creciendo más rápido que la oferta de vivienda residencial ejecutiva y de oficinas de categoría media-alta?

## Datos

| Tabla | Origen | Uso |
|---|---|---|
| `denue_inegi_oficial` | DENUE (INEGI), PostgreSQL | Negocios por giro SCIAN, municipio, localidad y año de alta |
| Precios de inmuebles | Por confirmar | Confirmar escasez de oferta |
| Noticias | Por confirmar | Detectar proyectos anunciados |

## Archivos

```
├── analisis.py                     # Ejecuta las consultas, guarda CSV y genera gráficas
├── requirements.txt
├── sql/consultas_analisis_bc.sql   # Todas las consultas, una por bloque "-- name:"
├── resultados/                     # CSV generados (uno por consulta)
└── graficas/                       # PNG generados
```

## Cómo ejecutarlo

```bash
pip install -r requirements.txt

# Datos de conexión a la base del curso
export PGHOST=...  PGPORT=5432  PGDATABASE=...  PGUSER=...  PGPASSWORD=...

python analisis.py
# Opcional: cambiar el año de corte o el mínimo por localidad
python analisis.py --anio-corte 2019 --min-localidad 30
```

Antes de correrlo, cambia `TABLA_PRECIOS` y `TABLA_NOTICIAS` al inicio de `analisis.py` por los nombres reales de esas tablas, y revisa que sus columnas coincidan con las del bloque `h6` y `h7` del SQL. Si una de esas tablas no existe, la consulta se omite y el resto se ejecuta normal.

## Qué mide cada consulta

| Bloque | Qué responde |
|---|---|
| `a1`–`a6` | Calidad de datos: tipos de columna, fechas sin año, duplicados, nombres de municipio, altas por año |
| `b0` | Vista base: un registro por establecimiento, año de alta, empleo estimado y giro clasificado |
| `h1` | Dónde se concentra la actividad turística y comercial |
| `h2`, `h3` | Qué municipios crecen más rápido y su razón turismo/inmobiliario |
| `h4` | Qué localidades concentran la brecha |
| `h5` | Matriz de cuadrantes contra la mediana estatal |
| `h6` | Cruce con precios de inmuebles |
| `h7` | Noticias sobre desarrollos y turismo por municipio |

## Avance

- [x] Definición del cliente, objetivo y pregunta de negocio
- [x] Revisión de la estructura de `denue_inegi_oficial`
- [x] Selección de columnas y clasificación de giros SCIAN
- [x] Consultas SQL y script de análisis (probados con datos de prueba)
- [x] Informe con metodología, calidad de datos, limitaciones, referencias y anexos
- [ ] Confirmar tablas de precios y noticias
- [ ] Ejecutar el análisis sobre la base del curso
- [ ] Completar hallazgos, recomendación y conclusiones con los resultados
