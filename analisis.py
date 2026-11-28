"""
Ejecuta las consultas de sql/consultas_analisis_bc.sql, guarda cada
resultado en resultados/<nombre>.csv y genera las gráficas en graficas/.

Conexión: usa las variables de entorno estándar de PostgreSQL
(PGHOST, PGPORT, PGDATABASE, PGUSER, PGPASSWORD).

Uso:
    python analisis.py
    python analisis.py --anio-corte 2019 --min-localidad 30
"""

import argparse
import re
import warnings
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd
import psycopg2

# Nombres de las tablas fuera del DENUE. Cámbialos por los de tu base.
TABLA_PRECIOS = "precios"
TABLA_NOTICIAS = "noticias"

BASE = Path(__file__).parent
ARCHIVO_SQL = BASE / "sql" / "consultas_analisis_bc.sql"
DIR_RESULTADOS = BASE / "resultados"
DIR_GRAFICAS = BASE / "graficas"

warnings.filterwarnings("ignore", message="pandas only supports SQLAlchemy")


def leer_consultas(ruta, parametros):
    """Separa el archivo SQL en bloques por la marca '-- name: <nombre>'."""
    texto = ruta.read_text(encoding="utf-8")
    partes = re.split(r"^-- name:\s*(\w+)\s*$", texto, flags=re.MULTILINE)
    consultas = {}
    for nombre, cuerpo in zip(partes[1::2], partes[2::2]):
        # Se reemplazan solo los marcadores conocidos; no se usa str.format
        # porque el SQL tiene llaves propias, como la expresión '(\d{4})'.
        for clave, valor in parametros.items():
            cuerpo = cuerpo.replace("{" + clave + "}", str(valor))
        consultas[nombre] = cuerpo.strip()
    return consultas


def tabla_existe(conexion, nombre):
    with conexion.cursor() as cur:
        cur.execute("SELECT to_regclass(%s) IS NOT NULL", (nombre,))
        return cur.fetchone()[0]


def ejecutar(conexion, consultas):
    resultados = {}
    for nombre, sql in consultas.items():
        if nombre == "h6_precios_vs_brecha" and not tabla_existe(conexion, TABLA_PRECIOS):
            print(f"  [omitida] {nombre}: no existe la tabla '{TABLA_PRECIOS}'")
            continue
        if nombre == "h7_noticias_por_municipio" and not tabla_existe(conexion, TABLA_NOTICIAS):
            print(f"  [omitida] {nombre}: no existe la tabla '{TABLA_NOTICIAS}'")
            continue
        try:
            if sql.lstrip().upper().startswith("CREATE"):
                with conexion.cursor() as cur:
                    cur.execute(sql)
                print(f"  [ok] {nombre}")
                continue
            df = pd.read_sql(sql, conexion)
        except Exception as error:
            conexion.rollback()
            print(f"  [error] {nombre}: {error}".strip())
            continue
        df.to_csv(DIR_RESULTADOS / f"{nombre}.csv", index=False, encoding="utf-8-sig")
        resultados[nombre] = df
        print(f"  [ok] {nombre}: {len(df)} filas")
    return resultados


def grafica_brecha(df):
    datos = df.dropna(subset=["razon_turismo_inmob"]).sort_values("razon_turismo_inmob")
    fig, ax = plt.subplots(figsize=(8, 0.5 * len(datos) + 1.5))
    ax.barh(datos["municipio"], datos["razon_turismo_inmob"], color="#4C72B0")
    for y, valor in enumerate(datos["razon_turismo_inmob"]):
        ax.text(valor, y, f" {valor:g}", va="center", fontsize=9)
    ax.set_xlabel("Negocios turísticos por cada negocio inmobiliario")
    ax.set_title("Brecha entre actividad turística y oferta inmobiliaria por municipio")
    ax.spines[["top", "right"]].set_visible(False)
    fig.tight_layout()
    fig.savefig(DIR_GRAFICAS / "g1_brecha_municipio.png", dpi=200)
    plt.close(fig)


def grafica_cuadrantes(df):
    datos = df.dropna(subset=["razon_turismo_inmob", "pct_recientes"])
    if datos.empty:
        return
    colores = {"Oportunidad alta": "#C44E52", "Brecha sin auge": "#DD8452",
               "Auge ya atendido": "#55A868", "Baja prioridad": "#8C8C8C"}
    fig, ax = plt.subplots(figsize=(8, 6))
    for cuadrante, color in colores.items():
        grupo = datos[datos["cuadrante"] == cuadrante]
        if not grupo.empty:
            ax.scatter(grupo["pct_recientes"], grupo["razon_turismo_inmob"], s=80,
                       color=color, label=cuadrante)
    for _, fila in datos.iterrows():
        ax.annotate(fila["municipio"], (fila["pct_recientes"], fila["razon_turismo_inmob"]),
                    xytext=(6, 4), textcoords="offset points", fontsize=9)
    ax.axvline(datos["mediana_pct_recientes"].iloc[0], color="gray", ls="--", lw=1)
    ax.axhline(datos["mediana_razon"].iloc[0], color="gray", ls="--", lw=1)
    ax.set_xlabel("% de negocios turísticos dados de alta en el periodo reciente")
    ax.set_ylabel("Negocios turísticos por cada negocio inmobiliario")
    ax.set_title("Crecimiento contra brecha (líneas = mediana estatal)")
    ax.legend(frameon=False, fontsize=9)
    ax.spines[["top", "right"]].set_visible(False)
    fig.tight_layout()
    fig.savefig(DIR_GRAFICAS / "g2_cuadrantes.png", dpi=200)
    plt.close(fig)


def grafica_altas(df):
    if df.empty:
        return
    tabla = df.pivot_table(index="anio_alta", columns="municipio", values="altas", aggfunc="sum")
    fig, ax = plt.subplots(figsize=(9, 5))
    tabla.plot(ax=ax, marker="o", lw=1.5)
    ax.set_xlabel("Año de alta en el DENUE")
    ax.set_ylabel("Negocios turísticos dados de alta")
    ax.set_title("Altas de negocios turísticos y comerciales por año")
    ax.legend(frameon=False, fontsize=8, ncol=2)
    ax.spines[["top", "right"]].set_visible(False)
    fig.tight_layout()
    fig.savefig(DIR_GRAFICAS / "g3_altas_por_anio.png", dpi=200)
    plt.close(fig)


def grafica_localidades(df, cuantas=15):
    datos = df.dropna(subset=["razon_turismo_inmob"]).head(cuantas)
    if datos.empty:
        return
    datos = datos.iloc[::-1]
    etiquetas = datos["localidad"] + " (" + datos["municipio"] + ")"
    fig, ax = plt.subplots(figsize=(8, 0.45 * len(datos) + 1.5))
    ax.barh(etiquetas, datos["razon_turismo_inmob"], color="#4C72B0")
    ax.set_xlabel("Negocios turísticos por cada negocio inmobiliario")
    ax.set_title(f"Localidades con mayor brecha (top {len(datos)})")
    ax.spines[["top", "right"]].set_visible(False)
    fig.tight_layout()
    fig.savefig(DIR_GRAFICAS / "g4_brecha_localidad.png", dpi=200)
    plt.close(fig)


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--anio-corte", type=int, default=2020,
                        help="primer año que cuenta como alta reciente (default 2020)")
    parser.add_argument("--min-localidad", type=int, default=20,
                        help="mínimo de negocios turísticos por localidad (default 20)")
    args = parser.parse_args()

    DIR_RESULTADOS.mkdir(exist_ok=True)
    DIR_GRAFICAS.mkdir(exist_ok=True)

    parametros = {"anio_corte": args.anio_corte,
                  "min_turismo_localidad": args.min_localidad,
                  "tabla_precios": TABLA_PRECIOS,
                  "tabla_noticias": TABLA_NOTICIAS}
    consultas = leer_consultas(ARCHIVO_SQL, parametros)

    print("Ejecutando consultas...")
    with psycopg2.connect() as conexion:
        resultados = ejecutar(conexion, consultas)

    print("Generando gráficas...")
    if "h3_brecha_municipio" in resultados:
        grafica_brecha(resultados["h3_brecha_municipio"])
    if "h5_cuadrantes" in resultados:
        grafica_cuadrantes(resultados["h5_cuadrantes"])
    if "h2_altas_por_anio_municipio" in resultados:
        grafica_altas(resultados["h2_altas_por_anio_municipio"])
    if "h4_brecha_localidad" in resultados:
        grafica_localidades(resultados["h4_brecha_localidad"])
    print(f"Listo. CSV en {DIR_RESULTADOS}/ y gráficas en {DIR_GRAFICAS}/")


if __name__ == "__main__":
    main()
