"""Acceso a la base de datos. Todas las consultas de la interfaz están aquí."""
from contextlib import contextmanager

import psycopg
import streamlit as st
from psycopg.rows import dict_row

NOMBRE_EXPERIMENTO = "E2-comparacion-chunking"


@contextmanager
def conexion():
    """Una conexión por operación: se confirma al salir y se deshace si algo falla."""
    with psycopg.connect(st.secrets["SUPABASE_DB_URL"], row_factory=dict_row) as conn:
        yield conn


def _consultar(sql, parametros=None):
    with conexion() as conn:
        return conn.execute(sql, parametros).fetchall()


@st.cache_data(ttl=300)
def categorias():
    return [f["nombre"] for f in _consultar("SELECT nombre FROM Categorias ORDER BY nombre")]


@st.cache_data(ttl=60)
def catalogo(categoria=None, texto=""):
    return _consultar(
        """
        SELECT c.sku, c.nombre, cat.nombre AS categoria, e.nombre AS editorial,
               c.anio, c.precio, s.stock, foto.ruta_archivo, foto.descripcion
        FROM Coleccionables c
        JOIN Categorias cat ON cat.id_categoria = c.id_categoria
        LEFT JOIN Editoriales e ON e.id_editorial = c.id_editorial
        JOIN v_stock_coleccionables s ON s.id_coleccionable = c.id_coleccionable
        LEFT JOIN LATERAL (
            SELECT i.ruta_archivo, i.descripcion FROM Imagenes i
            WHERE i.id_coleccionable = c.id_coleccionable
            ORDER BY i.id_img LIMIT 1
        ) foto ON TRUE
        WHERE c.activo
          AND (%(categoria)s::text IS NULL OR cat.nombre = %(categoria)s)
          AND (%(texto)s = '' OR c.nombre ILIKE '%%' || %(texto)s || '%%')
        ORDER BY c.sku
        """,
        {"categoria": categoria, "texto": texto.strip()},
    )


@st.cache_data(ttl=300)
def experimento():
    """El asistente usa el mismo protocolo (k, modelo, prompt) que el experimento."""
    filas = _consultar(
        """
        SELECT top_k_texto, top_k_imagen, prompt_plantilla, temperatura,
               max_tokens, modelo_llm, modelo_embedding
        FROM Experimentos WHERE nombre = %s
        """,
        (NOMBRE_EXPERIMENTO,),
    )
    return filas[0]


@st.cache_data(ttl=60)
def metricas():
    return _consultar(
        """
        SELECT estrategia_chunking AS estrategia, n_consultas AS consultas,
               faithfulness, answer_relevancy, context_recall
        FROM v_metricas_por_estrategia WHERE experimento = %s
        ORDER BY estrategia_chunking
        """,
        (NOMBRE_EXPERIMENTO,),
    )


@st.cache_data(ttl=60)
def metricas_por_tipo():
    return _consultar(
        """
        SELECT m.tipo_documento_objetivo AS tipo, m.estrategia_chunking AS estrategia,
               m.n_consultas AS consultas, m.faithfulness, m.answer_relevancy, m.context_recall
        FROM v_metricas_por_estrategia_y_tipo m
        JOIN Experimentos x ON x.id_experimento = m.id_experimento
        WHERE x.nombre = %s
        ORDER BY 1, 2
        """,
        (NOMBRE_EXPERIMENTO,),
    )


@st.cache_data(ttl=300)
def anios_documentos():
    return [f["anio"] for f in _consultar(
        "SELECT DISTINCT EXTRACT(YEAR FROM fecha)::int AS anio FROM Documentos WHERE fecha IS NOT NULL ORDER BY 1"
    )]
