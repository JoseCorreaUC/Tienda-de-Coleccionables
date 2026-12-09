"""Consola SQL de solo lectura y traducción de lenguaje natural a SQL."""
import re
import time

import psycopg
import streamlit as st
from psycopg.rows import dict_row

LIMITE_FILAS = 500
TIMEOUT_MS = 10_000
MODELO_SQL = "openai/gpt-oss-20b"

# Defensa extra: la protección real es la transacción de solo lectura (ver ejecutar).
_PROHIBIDAS = re.compile(
    r"\b(insert|update|delete|drop|alter|create|truncate|grant|revoke|copy|call|do|merge|"
    r"vacuum|reindex|cluster|refresh|comment|lock|listen|notify|begin|commit|rollback|set|reset|"
    r"set_config|dblink|lo_import|lo_export|pg_read_file|pg_read_binary_file|pg_ls_dir|"
    r"pg_terminate_backend|pg_cancel_backend|pg_sleep)\b",
    re.IGNORECASE,
)


def validar(sql):
    """Devuelve la consulta lista para ejecutar o lanza ValueError con el motivo."""
    limpia = (sql or "").strip()
    while limpia.endswith(";"):
        limpia = limpia[:-1].rstrip()
    if not limpia:
        raise ValueError("Escribe una consulta.")
    # Se quitan comentarios y textos entre comillas solo para revisar la estructura.
    esqueleto = re.sub(r"'(?:[^']|'')*'|--[^\n]*|/\*.*?\*/",
                       lambda m: "''" if m.group(0).startswith("'") else " ", limpia, flags=re.DOTALL)
    if ";" in esqueleto:
        raise ValueError("Solo se permite una consulta a la vez.")
    if not re.match(r"\s*(select|with)\b", esqueleto, re.IGNORECASE):
        raise ValueError("Solo se permiten consultas que empiecen con SELECT o WITH.")
    prohibida = _PROHIBIDAS.search(esqueleto)
    if prohibida:
        raise ValueError(f"Palabra no permitida en la consola de solo lectura: {prohibida.group(0).upper()}.")
    return limpia


def ejecutar(sql):
    """Ejecuta una consulta de lectura. Devuelve (filas, columnas, ms, truncado)."""
    sql = validar(sql)
    inicio = time.perf_counter()
    try:
        with psycopg.connect(st.secrets["SUPABASE_DB_URL"], row_factory=dict_row) as conn:
            conn.read_only = True  # la base rechaza cualquier escritura, aunque el texto lo intente
            conn.execute(f"SET LOCAL statement_timeout = {TIMEOUT_MS}")
            cursor = conn.execute(sql)
            columnas = [c.name for c in cursor.description] if cursor.description else []
            filas = cursor.fetchmany(LIMITE_FILAS + 1)
            conn.rollback()
    except psycopg.Error as error:
        # Solo el mensaje de la base (nunca la cadena de conexión).
        motivo = error.diag.message_primary or type(error).__name__
        raise ValueError(f"La base rechazó la consulta: {motivo}") from None
    ms = int((time.perf_counter() - inicio) * 1000)
    return filas[:LIMITE_FILAS], columnas, ms, len(filas) > LIMITE_FILAS


@st.cache_data(ttl=600)
def esquema():
    """Tablas y columnas de la base, en texto compacto (sin las columnas vectoriales)."""
    with psycopg.connect(st.secrets["SUPABASE_DB_URL"], row_factory=dict_row) as conn:
        tablas = conn.execute(
            """
            SELECT c.table_name AS tabla,
                   string_agg(c.column_name || ' ' || c.data_type, ', ' ORDER BY c.ordinal_position) AS columnas
            FROM information_schema.columns c
            WHERE c.table_schema = 'public' AND c.data_type <> 'USER-DEFINED'
            GROUP BY c.table_name ORDER BY c.table_name
            """
        ).fetchall()
        relaciones = conn.execute(
            """
            SELECT conrelid::regclass::text AS origen, pg_get_constraintdef(oid) AS definicion
            FROM pg_constraint WHERE contype = 'f' AND connamespace = 'public'::regnamespace
            ORDER BY 1
            """
        ).fetchall()
    texto = "\n".join(f"{t['tabla']}({t['columnas']})" for t in tablas)
    claves = "\n".join(f"{r['origen']}: {r['definicion']}" for r in relaciones)
    return texto, claves


_REGLAS = """Eres un asistente que traduce preguntas en español a una consulta SQL para PostgreSQL.
Responde SOLO con la consulta SQL, sin explicaciones ni formato markdown.

Reglas:
- Una sola consulta de lectura (SELECT o WITH). Nunca escribas, borres ni modifiques datos.
- Usa solo las tablas y columnas del esquema. No uses las columnas vectoriales (vector_embedding, vector_clip).
- Añade LIMIT 50 si la pregunta no pide una cantidad concreta.
- Los nombres de categoría están en minúscula: carta, comic, figura, manga, otro.
- El stock actual está en la vista v_stock_coleccionables (columna stock). El total y lo pagado de cada pedido está en v_total_pedidos.
- Detalle_Pedido.precio_unitario es el precio al momento de la venta; Coleccionables.precio es el precio actual.
- Los clientes son filas de Usuarios con rol 'cliente' enlazadas por Clientes.id_cliente = Usuarios.id_usuario.
- Valores: Pedidos.estado en (pagado, enviado, entregado); Movimientos_Inventario.tipo en (entrada, salida).
"""


def a_sql(pregunta):
    """Convierte una pregunta en lenguaje natural en una consulta SQL validada."""
    from groq import Groq

    texto, claves = esquema()
    sistema = f"{_REGLAS}\nEsquema (tabla(columna tipo, ...)):\n{texto}\n\nRelaciones:\n{claves}"
    cliente = Groq(api_key=st.secrets["GROQ_API_KEY"])
    r = cliente.chat.completions.create(
        model=MODELO_SQL,
        messages=[{"role": "system", "content": sistema}, {"role": "user", "content": pregunta.strip()}],
        temperature=0,
        max_tokens=2048,
        reasoning_effort="low",
    )
    bruto = (r.choices[0].message.content or "").strip()
    bruto = re.sub(r"^```(?:sql)?\s*|\s*```$", "", bruto, flags=re.IGNORECASE).strip()
    return validar(bruto)
