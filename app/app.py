"""Interfaz de la tienda de coleccionables. Ejecutar: streamlit run app/app.py"""
from html import escape
from pathlib import Path

import pandas as pd
import streamlit as st
from PIL import Image, ImageOps

import consola
import datos
import rag

RAIZ = Path(__file__).resolve().parent.parent
ESTRATEGIAS = ["fixed-size", "sentence-aware", "semantic"]
TIPOS = {"Todos": None, "Fichas": "ficha", "Guías": "guia", "Políticas": "politica", "Reseñas": "resena"}
IDIOMAS = {"Todos": None, "Español": "es", "Inglés": "en"}
ETIQUETAS = {"carta": "CARTA", "comic": "CÓMIC", "manga": "MANGA", "figura": "FIGURA", "otro": "OTRO"}
COLORES = ["#6C2BD9", "#FF9F1C", "#2EC4B6"]

st.set_page_config(page_title="Tienda de coleccionables", page_icon="🃏", layout="wide")
st.markdown(f"<style>{(Path(__file__).parent / 'estilos.css').read_text(encoding='utf-8')}</style>",
            unsafe_allow_html=True)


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


def encabezado(icono, titulo, subtitulo):
    st.html(f'<div class="hero"><h1><span class="icono">{icono}</span> {escape(titulo)}</h1>'
            f"<p>{escape(subtitulo)}</p></div>")


def insignia_stock(stock):
    if stock <= 0:
        return '<span class="insignia nada">Agotado</span>'
    clase = "poco" if stock <= 5 else "ok"
    return f'<span class="insignia {clase}">{stock} disponibles</span>'


def pagina_catalogo():
    encabezado("🗂️", "Catálogo", "Cartas, cómics, manga y figuras para tu colección.")
    c1, c2 = st.columns([1, 2])
    categoria = c1.selectbox("Categoría", ["Todas"] + datos.categorias())
    texto = c2.text_input("Buscar por nombre", placeholder="Pikachu, One Piece, Magic...")
    productos = datos.catalogo(None if categoria == "Todas" else categoria, texto)
    st.html(f'<div class="fichas"><span class="ficha">📦 {len(productos)} productos</span>'
            '<span class="ficha">📷 Las fotos son representativas, no del producto exacto</span></div>')
    with st.container(horizontal=True, gap="medium"):
        for p in productos:
            with st.container(key=f"card_{p['sku']}", width=240):
                foto(p["ruta_archivo"])
                st.html(
                    f'<div class="nombre">{escape(p["nombre"])}</div>'
                    f'<div class="tipo tipo-{escape(p["categoria"])}">{escape(ETIQUETAS.get(p["categoria"], p["categoria"]))}</div>'
                    f'<div class="precio">{pesos(p["precio"])}</div>'
                    f'{insignia_stock(p["stock"])}'
                    f'<div class="detalle">{escape(p["sku"])}</div>'
                )


def pagina_asistente():
    encabezado("💬", "Asistente de la tienda",
               "Pregunta en español o inglés. Cada consulta queda registrada en la base de datos.")
    with st.form("pregunta"):
        pregunta = st.text_input("Tu pregunta", placeholder="¿Cómo guardo mis cartas para que no se dañen?")
        c1, c2, c3 = st.columns(3)
        estrategia = c1.selectbox("Estrategia de chunking", ESTRATEGIAS)
        idioma = c2.selectbox("Idioma de los documentos", list(IDIOMAS))
        tipo = c3.selectbox("Tipo de documento", list(TIPOS))
        enviar = st.form_submit_button("✨ Preguntar", type="primary")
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
    st.toast("Respuesta lista", icon="✨")
    st.subheader("🤖 Respuesta")
    with st.container(key="respuesta"):
        st.write(r["respuesta"])
    st.html(f'<div class="fichas"><span class="ficha">Consulta {r["id_consulta"]}</span>'
            f'<span class="ficha">{escape(estrategia)}</span>'
            f'<span class="ficha">⏱️ {r["ms"]} ms del modelo</span></div>')
    st.subheader("📚 Fuentes usadas")
    for i, f in enumerate(r["fragmentos"], 1):
        with st.expander(f"[{i}] {f['titulo']} · {f['tipo_documento']} · similitud {f['score']:.3f}"):
            st.write(f["chunk_texto"])
    if r["imagenes"]:
        st.subheader("🖼️ Fotos relacionadas")
        for i, (columna, imagen) in enumerate(zip(st.columns(len(r["imagenes"])), r["imagenes"])):
            with columna.container(key=f"foto_{i}"):
                foto(imagen["ruta_archivo"], f"{imagen['nombre']} · {imagen['score']:.3f}")


def pagina_resultados():
    encabezado("📊", "Comparación de estrategias",
               "Métricas RAGAS del experimento, leídas de las vistas de la base de datos.")
    generales = pd.DataFrame(datos.metricas())
    if generales.empty:
        st.info("Todavía no hay evaluaciones registradas.")
        return
    metricas = ["faithfulness", "answer_relevancy", "context_recall"]
    generales[metricas] = generales[metricas].astype(float)
    nombres = {"faithfulness": "Faithfulness", "answer_relevancy": "Answer relevancy",
               "context_recall": "Context recall"}
    for columna, metrica in zip(st.columns(3), metricas):
        mejor = generales.loc[generales[metrica].idxmax()]
        columna.metric(f"🏆 {nombres[metrica]}", f"{mejor[metrica]:.3f}".replace(".", ","),
                       mejor["estrategia"], delta_color="off", delta_arrow="off")
    st.dataframe(generales, hide_index=True, width="stretch")
    st.bar_chart(generales.set_index("estrategia")[metricas], stack=False, color=COLORES)
    st.subheader("Por tipo de documento")
    por_tipo = pd.DataFrame(datos.metricas_por_tipo())
    por_tipo[metricas] = por_tipo[metricas].astype(float)
    st.dataframe(por_tipo, hide_index=True, width="stretch")


def pagina_laboratorio():
    """Página oculta (/laboratorio): búsqueda vectorial/híbrida y consola SQL, ambas de solo lectura."""
    encabezado("🧪", "Laboratorio de consultas",
               "Busca por significado o consulta la base con SQL. Solo lectura: no guarda nada.")
    tab_busqueda, tab_sql = st.tabs(["🔎 Búsqueda vectorial / híbrida", "🗄️ Consola SQL"])
    with tab_busqueda:
        busqueda_vectorial()
    with tab_sql:
        consola_sql()


def consola_sql():
    st.caption("Escribe SQL o descríbelo en español y conviértelo. Solo SELECT/WITH, máximo "
               f"{consola.LIMITE_FILAS} filas y {consola.TIMEOUT_MS // 1000} s por consulta.")
    pregunta = st.text_input("Pregunta en lenguaje natural",
                             placeholder="¿Cuáles son los 5 productos más caros de la categoría carta?")
    if st.button("✨ Convertir a SQL"):
        if not pregunta.strip():
            st.warning("Escribe una pregunta.")
        else:
            try:
                with st.spinner("Generando la consulta..."):
                    st.session_state["sql_consola"] = consola.a_sql(pregunta)
                st.session_state.pop("resultado_sql", None)
            except ValueError as error:
                st.error(f"La consulta generada no es válida: {error} Reformula la pregunta.")
            except Exception as error:  # fallo del servicio de lenguaje; no mostrar detalles
                st.error(f"No se pudo generar la consulta ({type(error).__name__}).")
    st.session_state.setdefault(
        "sql_consola", "SELECT sku, nombre, precio\nFROM Coleccionables\nORDER BY precio DESC\nLIMIT 10")
    sql = st.text_area("Consulta SQL", key="sql_consola", height=180)
    if st.button("▶ Ejecutar", type="primary"):
        try:
            with st.spinner("Ejecutando..."):
                st.session_state["resultado_sql"] = consola.ejecutar(sql)
        except ValueError as error:
            st.session_state.pop("resultado_sql", None)
            st.error(str(error))
    if "resultado_sql" in st.session_state:
        filas, columnas, ms, truncado = st.session_state["resultado_sql"]
        st.success(f"{len(filas)} fila(s) en {ms} ms" + (f" (se muestran las primeras {consola.LIMITE_FILAS})" if truncado else ""))
        tabla = pd.DataFrame(filas, columns=columnas)
        st.dataframe(tabla, hide_index=True, width="stretch")
        if filas:
            st.download_button("⬇ Descargar CSV", tabla.to_csv(index=False).encode("utf-8"), "consulta.csv", "text/csv")
    with st.expander("Tablas y columnas disponibles"):
        texto, claves = consola.esquema()
        st.code(texto, language="text")
        st.caption("Relaciones")
        st.code(claves, language="text")


def busqueda_vectorial():
    c1, c2 = st.columns(2)
    donde = c1.radio("Buscar en", ["Textos", "Fotos"], horizontal=True)
    modo = c2.radio("Tipo de consulta", ["Vectorial", "Híbrida (filtros SQL + vector)"], horizontal=True)
    hibrida = modo.startswith("Híbrida")
    with st.form("laboratorio"):
        texto = st.text_input("Consulta", placeholder="proteger cartas de la humedad")
        a, b = st.columns(2)
        k = a.slider("Resultados", 1, 10, 5)
        filtros = {}
        if donde == "Textos":
            filtros["estrategia"] = b.selectbox("Estrategia de chunking", ESTRATEGIAS)
        else:
            filtros["tipo_vector"] = b.selectbox("Vector de la foto", ["combinado", "imagen", "metadatos"])
        if hibrida:
            st.caption("Filtros SQL (déjalos en «Todos» para no aplicarlos)")
            f1, f2, f3, f4 = st.columns(4)
            categoria = f1.selectbox("Categoría del producto", ["Todas"] + datos.categorias())
            filtros["categoria"] = None if categoria == "Todas" else categoria
            if donde == "Textos":
                idioma = f2.selectbox("Idioma", list(IDIOMAS))
                tipo = f3.selectbox("Tipo de documento", list(TIPOS))
                anio = f4.selectbox("Año", ["Todos"] + datos.anios_documentos())
                calificacion = st.select_slider("Calificación mínima (solo reseñas)", [0, 1, 2, 3, 4, 5])
                filtros.update(idioma=IDIOMAS[idioma], tipo=TIPOS[tipo],
                               anio=None if anio == "Todos" else anio, calificacion=calificacion or None)
        enviar = st.form_submit_button("🔎 Buscar", type="primary")
    if not enviar:
        return
    if not texto.strip():
        st.warning("Escribe una consulta.")
        return
    with st.spinner("Convirtiendo a vector y buscando..."):
        sql, filas = rag.buscar(texto.strip(), "fotos" if donde == "Fotos" else "textos", filtros, k)
    st.subheader("Consulta SQL generada")
    st.code(sql, language="sql")
    st.subheader(f"Resultados ({len(filas)})")
    if not filas:
        st.info("Ningún resultado cumple los filtros.")
    elif donde == "Fotos":
        for inicio in range(0, len(filas), 4):
            grupo = filas[inicio:inicio + 4]
            for i, (columna, f) in enumerate(zip(st.columns(4), grupo)):
                with columna.container(key=f"foto_{inicio + i}"):
                    foto(f["ruta_archivo"], f"{f['sku']} · {f['nombre']} · {f['score']:.3f}")
    else:
        for i, f in enumerate(filas, 1):
            extra = f" · {f['calificacion']}★" if f["calificacion"] else ""
            with st.expander(f"[{i}] {f['titulo']} · {f['tipo_documento']} · {f['idioma']} · "
                             f"similitud {f['score']:.3f}{extra}", expanded=i == 1):
                st.caption(f"Fecha: {f['fecha']} · Categoría: {f['categoria'] or '—'}")
                st.write(f["chunk_texto"])


if not hay_secreto("SUPABASE_DB_URL"):
    st.title("Falta configurar la conexión")
    st.write("Copia `.streamlit/secrets.toml.example` como `.streamlit/secrets.toml` y completa los datos.")
    st.stop()

pagina = st.navigation([
    st.Page(pagina_catalogo, title="Catálogo", icon="🗂️", default=True),
    st.Page(pagina_asistente, title="Asistente", icon="💬", url_path="asistente"),
    st.Page(pagina_resultados, title="Resultados", icon="📊", url_path="resultados"),
    st.Page(pagina_laboratorio, title="Laboratorio", icon="🧪", url_path="laboratorio", visibility="hidden"),
])
st.sidebar.html('<div class="marca"><b>🃏 Tienda de coleccionables</b>'
                "Supabase · pgvector · RAG</div>")

try:
    pagina.run()
except Exception as error:  # el mensaje de psycopg puede incluir la cadena de conexión
    st.error(f"No se pudo completar la operación ({type(error).__name__}). Revisa la consola.")
    print(repr(error))
