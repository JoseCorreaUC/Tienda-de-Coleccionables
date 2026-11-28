"""Genera E1_entorno_supabase.ipynb (notebook de Colab de la Entrega 1)."""
import json
from pathlib import Path

REPO_RAW = "https://raw.githubusercontent.com/ValeR000/Tienda-de-Coleccionables/main"


def md(texto):
    return {"cell_type": "markdown", "metadata": {}, "source": texto.strip().splitlines(keepends=True)}


def code(texto):
    return {"cell_type": "code", "metadata": {}, "execution_count": None, "outputs": [],
            "source": texto.strip().splitlines(keepends=True)}


CELDAS = [
    md("""
# Tienda de coleccionables · Entrega 1 · Entorno ejecutable

Este notebook levanta y verifica el entorno del proyecto en **Supabase** desde **Google Colab**:

1. Instala las librerías de conexión.
2. Se conecta a la base de Supabase con la cadena guardada en *Secretos* de Colab.
3. Ejecuta `sql/schema.sql` desde el repositorio (el script es re-ejecutable).
4. Muestra las versiones de PostgreSQL y pgvector y lista las tablas.
5. Corre `sql/pruebas_integridad.sql`, que valida las reglas del modelo y termina en `ROLLBACK`.
6. (Opcional) Comprueba que los modelos de embeddings dan las dimensiones del esquema (384 y 512).

**Antes de empezar:** en Colab abra el panel 🔑 *Secrets* y cree `SUPABASE_DB_URL` con la cadena
*Session pooler* de Supabase (Project Settings → Database → Connection string → URI), por ejemplo
`postgresql://postgres.<ref>:<contraseña>@aws-0-<región>.pooler.supabase.com:5432/postgres`.
La contraseña no se escribe en el notebook.
"""),
    code("""
!pip -q install "psycopg[binary]>=3.1"
"""),
    md("## 1. Conexión"),
    code(f"""
import os, urllib.request
import psycopg

try:
    from google.colab import userdata          # en Colab
    DB_URL = userdata.get("SUPABASE_DB_URL")
except ImportError:                            # fuera de Colab (por ejemplo, Docker local)
    DB_URL = os.environ["SUPABASE_DB_URL"]

REPO_RAW = "{REPO_RAW}"

def leer_sql(ruta):
    \"\"\"Lee un script del repositorio (o del disco si existe la ruta local).\"\"\"
    if os.path.exists(ruta):
        return open(ruta, encoding="utf-8").read()
    with urllib.request.urlopen(f"{{REPO_RAW}}/{{ruta}}") as r:
        return r.read().decode("utf-8")

def ejecutar_sql(conn, ruta):
    \"\"\"Ejecuta un script completo y devuelve los NOTICE que emitió.\"\"\"
    avisos = []
    manejador = lambda d: avisos.append(d.message_primary)
    conn.add_notice_handler(manejador)
    try:
        with conn.cursor() as cur:
            cur.execute(leer_sql(ruta))  # sin parámetros: admite varias sentencias
    finally:
        conn.remove_notice_handler(manejador)
    return avisos

# autocommit: cada script controla sus propias transacciones (BEGIN/ROLLBACK)
conn = psycopg.connect(DB_URL, autocommit=True)
print("Conectado:", conn.info.host)
"""),
    md("## 2. Crear el esquema"),
    code("""
ejecutar_sql(conn, "sql/schema.sql")
print("schema.sql ejecutado sin errores")
"""),
    md("## 3. Versiones y tablas"),
    code("""
with conn.cursor() as cur:
    cur.execute("SHOW server_version")
    print("PostgreSQL:", cur.fetchone()[0])
    cur.execute("SELECT extversion FROM pg_extension WHERE extname = 'vector'")
    print("pgvector  :", cur.fetchone()[0])
    cur.execute(\"\"\"
        SELECT table_name FROM information_schema.tables
        WHERE table_schema = 'public' AND table_type = 'BASE TABLE' ORDER BY 1\"\"\")
    tablas = [t for (t,) in cur.fetchall()]
print(len(tablas), "tablas:", ", ".join(tablas))
"""),
    md("## 4. Pruebas de integridad\nCada línea `OK` es una regla del modelo que rechazó un dato inválido. El script termina en `ROLLBACK` y no deja datos."),
    code("""
for aviso in ejecutar_sql(conn, "sql/pruebas_integridad.sql"):
    print(aviso)
"""),
    md("## 5. (Opcional) Modelos de embeddings\nComprueba que las dimensiones coinciden con `VECTOR(384)` y `VECTOR(512)` del esquema. Descarga unos 600 MB."),
    code("""
!pip -q install sentence-transformers
from sentence_transformers import SentenceTransformer
from PIL import Image

texto = SentenceTransformer("intfloat/multilingual-e5-small")
clip_img = SentenceTransformer("clip-ViT-B-32")
clip_txt = SentenceTransformer("sentence-transformers/clip-ViT-B-32-multilingual-v1")

print("e5 (texto)        :", texto.encode(["query: ¿cómo guardo mis cartas?"]).shape)
print("CLIP (imagen)     :", clip_img.encode([Image.new("RGB", (224, 224))]).shape)
print("CLIP (texto, es)  :", clip_txt.encode(["figura de dragón en caja original"]).shape)
"""),
    code("""
conn.close()
"""),
]

nb = {
    "cells": CELDAS,
    "metadata": {"colab": {"provenance": []},
                 "kernelspec": {"display_name": "Python 3", "name": "python3"},
                 "language_info": {"name": "python"}},
    "nbformat": 4, "nbformat_minor": 0,
}
destino = Path(__file__).parent / "E1_entorno_supabase.ipynb"
destino.write_text(json.dumps(nb, ensure_ascii=False, indent=1), encoding="utf-8")
print("Escrito", destino.name)
