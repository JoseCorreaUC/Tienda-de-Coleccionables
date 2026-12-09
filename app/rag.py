"""Pipeline RAG: el mismo flujo que consulta_libre en notebooks/E2_datos.ipynb."""
import time

import streamlit as st

import datos

MODELO_CLIP_TEXTO = "clip-ViT-B-32-multilingual-v1"


@st.cache_resource(show_spinner="Cargando los modelos (la primera vez tarda varios minutos)...")
def _modelos(nombre_texto):
    from sentence_transformers import SentenceTransformer

    return (
        SentenceTransformer(nombre_texto),
        SentenceTransformer("sentence-transformers/clip-ViT-B-32-multilingual-v1"),
    )


def _vector(v):
    return "[" + ",".join(f"{x:.6f}" for x in v) + "]"


def _generar(prompt, protocolo):
    from groq import Groq

    cliente = Groq(api_key=st.secrets["GROQ_API_KEY"])
    r = cliente.chat.completions.create(
        model=protocolo["modelo_llm"],
        messages=[{"role": "user", "content": prompt}],
        temperature=float(protocolo["temperatura"]),
        max_tokens=protocolo["max_tokens"],
        reasoning_effort="low",
    )
    return (r.choices[0].message.content or "").strip()


def preguntar(pregunta, estrategia="fixed-size", idioma=None, tipo_documento=None):
    """Recupera, genera y registra una consulta libre. Devuelve lo necesario para mostrarla."""
    protocolo = datos.experimento()
    modelo_texto, modelo_clip = _modelos(protocolo["modelo_embedding"])
    v_texto = _vector(modelo_texto.encode("query: " + pregunta, normalize_embeddings=True))
    v_clip = _vector(modelo_clip.encode(pregunta, normalize_embeddings=True))

    with datos.conexion() as conn:
        fragmentos = conn.execute(
            """
            SELECT e.id_embedding, d.titulo, d.tipo_documento, e.chunk_texto,
                   1 - (e.vector_embedding <=> %(v)s::extensions.vector) AS score
            FROM Embeddings_Texto e
            JOIN Documentos d ON d.id_doc = e.id_doc
            WHERE e.estrategia_chunking = %(estrategia)s
              AND (%(idioma)s::text IS NULL OR d.idioma = %(idioma)s)
              AND (%(tipo)s::text IS NULL OR d.tipo_documento = %(tipo)s)
            ORDER BY e.vector_embedding <=> %(v)s::extensions.vector
            LIMIT %(k)s
            """,
            {"v": v_texto, "estrategia": estrategia, "idioma": idioma,
             "tipo": tipo_documento, "k": protocolo["top_k_texto"]},
        ).fetchall()
        imagenes = conn.execute(
            """
            SELECT i.id_img, i.ruta_archivo, i.descripcion, c.sku, c.nombre,
                   1 - (e.vector_embedding <=> %(v)s::extensions.vector) AS score
            FROM Embeddings_Imagen e
            JOIN Imagenes i ON i.id_img = e.id_img
            JOIN Coleccionables c ON c.id_coleccionable = i.id_coleccionable
            WHERE e.tipo_vector = 'combinado'
            ORDER BY e.vector_embedding <=> %(v)s::extensions.vector
            LIMIT %(k)s
            """,
            {"v": v_clip, "k": protocolo["top_k_imagen"]},
        ).fetchall()

    # El modelo se llama fuera de la transacción para no dejarla abierta mientras responde.
    if fragmentos:
        contexto = "\n\n".join(f"[{i}] {f['chunk_texto']}" for i, f in enumerate(fragmentos, 1))
        inicio = time.time()
        respuesta = _generar(
            protocolo["prompt_plantilla"].format(contexto=contexto, pregunta=pregunta), protocolo
        )
        milisegundos = int((time.time() - inicio) * 1000)
        if not respuesta:
            raise RuntimeError("El modelo no devolvió respuesta. Intente de nuevo.")
    else:
        respuesta, milisegundos = "No hay documentos que cumplan los filtros.", 0

    id_consulta = _registrar(pregunta, estrategia, respuesta, milisegundos,
                             v_texto, protocolo["modelo_embedding"], v_clip, fragmentos, imagenes)
    return {"id_consulta": id_consulta, "respuesta": respuesta, "ms": milisegundos,
            "fragmentos": fragmentos, "imagenes": imagenes}


def _registrar(pregunta, estrategia, respuesta, ms, v_texto, modelo_texto, v_clip, fragmentos, imagenes):
    """Guarda la consulta, sus vectores y sus resultados en una sola transacción."""
    with datos.conexion() as conn:
        usuario = conn.execute(
            "SELECT id_usuario FROM Usuarios WHERE rol = 'empleado' ORDER BY id_usuario LIMIT 1"
        ).fetchone()["id_usuario"]
        id_consulta = conn.execute(
            """
            INSERT INTO Consultas (id_usuario, texto_pregunta, estrategia_chunking,
                                   respuesta_generada, tiempo_respuesta_ms)
            VALUES (%s, %s, %s, %s, %s) RETURNING id_consulta
            """,
            (usuario, pregunta, estrategia, respuesta, ms),
        ).fetchone()["id_consulta"]
        conn.execute(
            """
            INSERT INTO QueryEmbeddings (id_consulta, vector_embedding, modelo_texto, vector_clip, modelo_clip)
            VALUES (%s, %s::extensions.vector, %s, %s::extensions.vector, %s)
            """,
            (id_consulta, v_texto, modelo_texto, v_clip, MODELO_CLIP_TEXTO),
        )
        for posicion, f in enumerate(fragmentos, 1):
            conn.execute(
                "INSERT INTO Resultados (id_consulta, id_embedding_texto, posicion, score_similitud) "
                "VALUES (%s, %s, %s, %s)",
                (id_consulta, f["id_embedding"], posicion, f["score"]),
            )
        for posicion, i in enumerate(imagenes, 1):
            conn.execute(
                "INSERT INTO Resultados (id_consulta, id_img, posicion, score_similitud) "
                "VALUES (%s, %s, %s, %s)",
                (id_consulta, i["id_img"], posicion, i["score"]),
            )
    return id_consulta


# ---------------------------------------------------------------------------
# Laboratorio: búsqueda vectorial o híbrida de solo lectura (sin LLM, sin registrar nada)
# ---------------------------------------------------------------------------
def _sql_texto(filtros, k):
    condiciones = ["e.estrategia_chunking = %(estrategia)s"]
    params = {"estrategia": filtros["estrategia"], "k": k}
    for clave, condicion in (
        ("idioma", "d.idioma = %(idioma)s"),
        ("tipo", "d.tipo_documento = %(tipo)s"),
        ("categoria", "cat.nombre = %(categoria)s"),
        ("calificacion", "r.calificacion >= %(calificacion)s"),
        ("anio", "EXTRACT(YEAR FROM d.fecha) = %(anio)s"),
    ):
        if filtros.get(clave):
            condiciones.append(condicion)
            params[clave] = filtros[clave]
    sql = f"""SELECT d.titulo, d.tipo_documento, d.idioma, d.fecha, cat.nombre AS categoria,
       r.calificacion, e.chunk_texto,
       1 - (e.vector_embedding <=> %(v)s::extensions.vector) AS score
FROM Embeddings_Texto e
JOIN Documentos d ON d.id_doc = e.id_doc
LEFT JOIN Coleccionables c ON c.id_coleccionable = d.id_coleccionable
LEFT JOIN Categorias cat ON cat.id_categoria = c.id_categoria
LEFT JOIN Resenas r ON r.id_doc = d.id_doc
WHERE {' AND '.join(condiciones)}
ORDER BY e.vector_embedding <=> %(v)s::extensions.vector
LIMIT %(k)s"""
    return sql, params


def _sql_imagen(filtros, k):
    condiciones = ["e.tipo_vector = %(tipo_vector)s"]
    params = {"tipo_vector": filtros["tipo_vector"], "k": k}
    if filtros.get("categoria"):
        condiciones.append("cat.nombre = %(categoria)s")
        params["categoria"] = filtros["categoria"]
    sql = f"""SELECT c.sku, c.nombre, cat.nombre AS categoria, i.ruta_archivo,
       1 - (e.vector_embedding <=> %(v)s::extensions.vector) AS score
FROM Embeddings_Imagen e
JOIN Imagenes i ON i.id_img = e.id_img
JOIN Coleccionables c ON c.id_coleccionable = i.id_coleccionable
JOIN Categorias cat ON cat.id_categoria = c.id_categoria
WHERE {' AND '.join(condiciones)}
ORDER BY e.vector_embedding <=> %(v)s::extensions.vector
LIMIT %(k)s"""
    return sql, params


def _mostrar(sql, params):
    """La consulta como se escribiría a mano, con los valores en lugar de los parámetros."""
    texto = sql.replace("%(v)s::extensions.vector", ":vector_de_la_pregunta")
    for nombre, valor in params.items():
        literal = str(valor) if isinstance(valor, (int, float)) else "'" + str(valor).replace("'", "''") + "'"
        texto = texto.replace(f"%({nombre})s", literal)
    return texto


def buscar(texto, donde, filtros, k=5):
    """Convierte el texto en vector y busca. donde: 'textos' o 'fotos'. Devuelve (sql, filas)."""
    protocolo = datos.experimento()
    modelo_texto, modelo_clip = _modelos(protocolo["modelo_embedding"])
    if donde == "fotos":
        vector = _vector(modelo_clip.encode(texto, normalize_embeddings=True))
        sql, params = _sql_imagen(filtros, k)
    else:
        vector = _vector(modelo_texto.encode("query: " + texto, normalize_embeddings=True))
        sql, params = _sql_texto(filtros, k)
    with datos.conexion() as conn:
        filas = conn.execute(sql, {**params, "v": vector}).fetchall()
    return _mostrar(sql, params), filas
