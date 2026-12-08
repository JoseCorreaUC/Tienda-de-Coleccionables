"""Interfaz de la tienda de coleccionables. Ejecutar: streamlit run app/app.py"""
from pathlib import Path

import pandas as pd
import streamlit as st
from PIL import Image, ImageOps

import datos
import rag

RAIZ = Path(__file__).resolve().parent.parent
ESTRATEGIAS = ["fixed-size", "sentence-aware", "semantic"]
TIPOS = {"Todos": None, "Fichas": "ficha", "Guías": "guia", "Políticas": "politica", "Reseñas": "resena"}
IDIOMAS = {"Todos": None, "Español": "es", "Inglés": "en"}

st.set_page_config(page_title="Tienda de coleccionables", page_icon="🃏", layout="wide")


@st.cache_data
def recorte(ruta_absoluta):
    """Todas las fotos con la misma proporción, para que las tarjetas queden alineadas."""
    with Image.open(ruta_absoluta) as imagen:
        return ImageOps.fit(imagen.convert("RGB"), (480, 360))


def foto(ruta, pie=None):
    """Muestra la foto del repositorio; solo acepta rutas dentro de la carpeta del proyecto."""
    archivo = (RAIZ / ruta).resolve() if ruta else None
    if archivo and archivo.is_relative_to(RAIZ) and archivo.is_file():
        st.image(recorte(str(archivo)), caption=pie, width="stretch")
    else:
        st.caption("Sin foto")


def pesos(valor):
    return "$ " + f"{valor:,.0f}".replace(",", ".")


def hay_secreto(nombre):
    """st.secrets lanza una excepción si todavía no existe el archivo de claves."""
    try:
        return bool(st.secrets.get(nombre))
    except FileNotFoundError:
        return False


def pagina_catalogo():
    st.title("Catálogo")
    c1, c2 = st.columns([1, 2])
    categoria = c1.selectbox("Categoría", ["Todas"] + datos.categorias())
    texto = c2.text_input("Buscar por nombre")
    productos = datos.catalogo(None if categoria == "Todas" else categoria, texto)
    st.caption(f"{len(productos)} productos. Las fotos son representativas, no del producto exacto.")
    with st.container(horizontal=True, gap="medium"):
        for p in productos:
            with st.container(border=True, width=240, height=420):
                foto(p["ruta_archivo"])
                st.markdown(f"**{p['nombre']}**")
                st.markdown(f"#### {pesos(p['precio'])}")
                existencias = f"{p['stock']} disponibles" if p["stock"] > 0 else "Agotado"
                st.caption(f"{existencias} · {p['sku']} · {p['categoria']}")


def pagina_asistente():
    st.title("Asistente de la tienda")
    st.caption("Pregunta en español o inglés. Cada consulta queda registrada en la base de datos.")
    with st.form("pregunta"):
        pregunta = st.text_input("Tu pregunta", placeholder="¿Cómo guardo mis cartas para que no se dañen?")
        c1, c2, c3 = st.columns(3)
        estrategia = c1.selectbox("Estrategia de chunking", ESTRATEGIAS)
        idioma = c2.selectbox("Idioma de los documentos", list(IDIOMAS))
        tipo = c3.selectbox("Tipo de documento", list(TIPOS))
        enviar = st.form_submit_button("Preguntar", type="primary")
    if not enviar:
        return
    if not pregunta.strip():
        st.warning("Escribe una pregunta.")
        return
    if not hay_secreto("GROQ_API_KEY"):
        st.error("Falta GROQ_API_KEY en .streamlit/secrets.toml")
        return
    with st.spinner("Buscando y generando la respuesta..."):
        r = rag.preguntar(pregunta.strip(), estrategia, IDIOMAS[idioma], TIPOS[tipo])
    st.subheader("Respuesta")
    st.write(r["respuesta"])
    st.caption(f"Consulta {r['id_consulta']} · {estrategia} · {r['ms']} ms del modelo")
    st.subheader("Fuentes usadas")
    for i, f in enumerate(r["fragmentos"], 1):
        with st.expander(f"[{i}] {f['titulo']} · {f['tipo_documento']} · similitud {f['score']:.3f}"):
            st.write(f["chunk_texto"])
    if r["imagenes"]:
        st.subheader("Fotos relacionadas")
        for columna, imagen in zip(st.columns(len(r["imagenes"])), r["imagenes"]):
            with columna:
                foto(imagen["ruta_archivo"], f"{imagen['nombre']} · {imagen['score']:.3f}")


def pagina_resultados():
    st.title("Comparación de estrategias")
    st.caption("Métricas RAGAS del experimento, leídas de las vistas de la base de datos.")
    generales = pd.DataFrame(datos.metricas())
    if generales.empty:
        st.info("Todavía no hay evaluaciones registradas.")
        return
    metricas = ["faithfulness", "answer_relevancy", "context_recall"]
    generales[metricas] = generales[metricas].astype(float)
    st.dataframe(generales, hide_index=True, width="stretch")
    st.bar_chart(generales.set_index("estrategia")[metricas], stack=False)
    st.subheader("Por tipo de documento")
    por_tipo = pd.DataFrame(datos.metricas_por_tipo())
    por_tipo[metricas] = por_tipo[metricas].astype(float)
    st.dataframe(por_tipo, hide_index=True, width="stretch")


if not hay_secreto("SUPABASE_DB_URL"):
    st.title("Falta configurar la conexión")
    st.write("Copia `.streamlit/secrets.toml.example` como `.streamlit/secrets.toml` y completa los datos.")
    st.stop()

pagina = st.navigation([
    st.Page(pagina_catalogo, title="Catálogo", icon="🗂️", default=True),
    st.Page(pagina_asistente, title="Asistente", icon="💬", url_path="asistente"),
    st.Page(pagina_resultados, title="Resultados", icon="📊", url_path="resultados"),
])

try:
    pagina.run()
except Exception as error:  # el mensaje de psycopg puede incluir la cadena de conexión
    st.error(f"No se pudo completar la operación ({type(error).__name__}). Revisa la consola.")
    print(repr(error))
