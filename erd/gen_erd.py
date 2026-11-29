"""Genera los diagramas Mermaid del ERD a partir de una sola definición.

Salida (en esta carpeta):
  erd_completo.mmd        todas las entidades con atributos y llaves
  erd_general.mmd         todas las entidades y relaciones, sin atributos
  erd_transaccional.mmd   zona de usuarios, catálogo y transacciones
  erd_rag_vectorial.mmd   zona de contenido, experimento y vectores

Render: npx mmdc -i archivo.mmd -o archivo.png -s 3 -b white
"""
from pathlib import Path

AQUI = Path(__file__).parent

# zona -> (relleno, borde)
ZONAS = {
    "usuarios": ("#E8EEF9", "#3A5BA0"),
    "catalogo": ("#EAF6EC", "#2E7D32"),
    "transaccion": ("#FFF3E0", "#E65100"),
    "contenido": ("#F3E8F9", "#6A1B9A"),
    "experimento": ("#E0F4F4", "#00695C"),
    "vectorial": ("#FDECEC", "#B71C1C"),
}

ENTIDADES = {
    "USUARIO": ("usuarios", [
        ("bigint", "id_usuario", "PK"), ("varchar", "nombre", ""),
        ("varchar", "email", "UK"), ("varchar", "rol", ""),
        ("timestamptz", "fecha_registro", "")]),
    "CLIENTE": ("usuarios", [
        ("bigint", "id_cliente", "PK, FK"), ("varchar", "documento_identidad", "UK"),
        ("varchar", "telefono", ""), ("varchar", "direccion", ""), ("varchar", "ciudad", "")]),
    "CATEGORIA": ("catalogo", [("bigint", "id_categoria", "PK"), ("varchar", "nombre", "UK")]),
    "EDITORIAL": ("catalogo", [("bigint", "id_editorial", "PK"), ("varchar", "nombre", "UK"),
                               ("varchar", "pais", "")]),
    "COLECCIONABLE": ("catalogo", [
        ("bigint", "id_coleccionable", "PK"), ("varchar", "sku", "UK"), ("varchar", "nombre", ""),
        ("bigint", "id_categoria", "FK"), ("bigint", "id_editorial", "FK"), ("int", "anio", ""),
        ("numeric", "precio", ""), ("bool", "activo", "")]),
    "PEDIDO": ("transaccion", [
        ("bigint", "id_pedido", "PK"), ("bigint", "id_cliente", "FK"), ("timestamptz", "fecha", ""),
        ("varchar", "estado", ""), ("varchar", "direccion_envio", "")]),
    "DETALLE_PEDIDO": ("transaccion", [
        ("bigint", "id_detalle", "PK"), ("bigint", "id_pedido", "FK"),
        ("bigint", "id_coleccionable", "FK"), ("int", "cantidad", ""),
        ("numeric", "precio_unitario", "")]),
    "PAGO": ("transaccion", [
        ("bigint", "id_pago", "PK"), ("bigint", "id_pedido", "FK"), ("timestamptz", "fecha", ""),
        ("numeric", "monto", ""), ("varchar", "metodo", ""), ("varchar", "estado", ""),
        ("varchar", "referencia", "UK")]),
    "MOVIMIENTO_INVENTARIO": ("transaccion", [
        ("bigint", "id_movimiento", "PK"), ("bigint", "id_coleccionable", "FK"),
        ("varchar", "tipo", ""), ("int", "cantidad", ""), ("timestamptz", "fecha", ""),
        ("bigint", "id_detalle", "FK"), ("bigint", "id_usuario", "FK"),
        ("varchar", "observacion", "")]),
    "RESENA": ("transaccion", [
        ("bigint", "id_resena", "PK"), ("bigint", "id_detalle", "FK, UK"),
        ("bigint", "id_doc", "FK, UK"), ("smallint", "calificacion", "")]),
    "DOCUMENTO": ("contenido", [
        ("bigint", "id_doc", "PK"), ("varchar", "titulo", ""), ("varchar", "tipo_documento", ""),
        ("char", "idioma", ""), ("date", "fecha", ""), ("varchar", "fuente", ""),
        ("text", "contenido_texto", ""), ("bigint", "id_coleccionable", "FK")]),
    "IMAGEN": ("contenido", [
        ("bigint", "id_img", "PK"), ("bigint", "id_coleccionable", "FK"),
        ("varchar", "ruta_archivo", "UK"), ("text", "descripcion", ""),
        ("timestamptz", "fecha_carga", "")]),
    "ETIQUETA": ("contenido", [("bigint", "id_etiqueta", "PK"), ("varchar", "nombre", "UK")]),
    "IMAGEN_ETIQUETA": ("contenido", [("bigint", "id_img", "PK, FK"), ("bigint", "id_etiqueta", "PK, FK")]),
    "ESTRATEGIA_CHUNKING": ("experimento", [
        ("varchar", "estrategia_chunking", "PK"), ("varchar", "descripcion", ""),
        ("int", "chunk_size_tokens", ""), ("int", "overlap_tokens", ""),
        ("int", "max_oraciones", ""), ("int", "overlap_oraciones", ""),
        ("numeric", "umbral_similitud", ""), ("varchar", "herramienta", "")]),
    "EXPERIMENTO": ("experimento", [
        ("bigint", "id_experimento", "PK"), ("varchar", "nombre", "UK"), ("text", "descripcion", ""),
        ("int", "top_k_texto", ""), ("int", "top_k_imagen", ""), ("varchar", "modelo_embedding", ""),
        ("varchar", "modelo_llm", ""), ("numeric", "temperatura", ""), ("int", "max_tokens", ""),
        ("text", "prompt_plantilla", ""), ("timestamptz", "fecha", "")]),
    "PREGUNTA": ("experimento", [
        ("bigint", "id_pregunta", "PK"), ("text", "texto_pregunta", "UK"), ("text", "ground_truth", ""),
        ("char", "idioma", ""), ("varchar", "tipo_documento_objetivo", "")]),
    "CONSULTA": ("experimento", [
        ("bigint", "id_consulta", "PK"), ("bigint", "id_usuario", "FK"), ("timestamptz", "fecha", ""),
        ("text", "texto_pregunta", ""), ("bigint", "id_pregunta", "FK"),
        ("bigint", "id_experimento", "FK"), ("varchar", "estrategia_chunking", "FK"),
        ("text", "respuesta_generada", ""), ("int", "tiempo_respuesta_ms", "")]),
    "RESULTADO": ("experimento", [
        ("bigint", "id_resultado", "PK"), ("bigint", "id_consulta", "FK"),
        ("bigint", "id_embedding_texto", "FK"), ("bigint", "id_img", "FK"),
        ("smallint", "posicion", ""), ("float", "score_similitud", "")]),
    "EVALUACION": ("experimento", [
        ("bigint", "id_eval", "PK"), ("bigint", "id_consulta", "FK, UK"), ("float", "faithfulness", ""),
        ("float", "answer_relevancy", ""), ("float", "context_recall", ""),
        ("float", "context_precision", ""), ("float", "answer_correctness", ""),
        ("varchar", "modelo_eval", ""), ("timestamptz", "fecha", "")]),
    "EMBEDDING_TEXTO": ("vectorial", [
        ("bigint", "id_embedding", "PK"), ("bigint", "id_doc", "FK"),
        ("varchar", "estrategia_chunking", "FK"), ("int", "chunk_id", ""), ("text", "chunk_texto", ""),
        ("vector384", "vector_embedding", ""), ("varchar", "modelo", "")]),
    "EMBEDDING_IMAGEN": ("vectorial", [
        ("bigint", "id_embedding", "PK"), ("bigint", "id_img", "FK"), ("varchar", "tipo_vector", ""),
        ("vector512", "vector_embedding", ""), ("varchar", "modelo", ""), ("numeric", "peso_imagen", "")]),
    "QUERY_EMBEDDING": ("vectorial", [
        ("bigint", "id_qemb", "PK"), ("bigint", "id_consulta", "FK, UK"),
        ("vector384", "vector_embedding", ""), ("varchar", "modelo_texto", ""),
        ("vector512", "vector_clip", ""), ("varchar", "modelo_clip", "")]),
}

# (A, cardinalidad Mermaid, B, verbo). Lectura: "A <verbo> B".
RELACIONES = [
    ("USUARIO", "||--o|", "CLIENTE", "se especializa en"),
    ("CLIENTE", "||--o{", "PEDIDO", "realiza"),
    ("PEDIDO", "||--|{", "DETALLE_PEDIDO", "incluye"),
    ("COLECCIONABLE", "||--o{", "DETALLE_PEDIDO", "se vende en"),
    ("PEDIDO", "||--o{", "PAGO", "se paga con"),
    ("COLECCIONABLE", "||--o{", "MOVIMIENTO_INVENTARIO", "modifica el stock en"),
    ("DETALLE_PEDIDO", "|o--o{", "MOVIMIENTO_INVENTARIO", "origina salida"),
    ("USUARIO", "|o--o{", "MOVIMIENTO_INVENTARIO", "registra"),
    ("DETALLE_PEDIDO", "||--o|", "RESENA", "es reseñado en"),
    ("DOCUMENTO", "||--o|", "RESENA", "guarda el texto de"),
    ("CATEGORIA", "||--o{", "COLECCIONABLE", "clasifica"),
    ("EDITORIAL", "|o--o{", "COLECCIONABLE", "publica"),
    ("COLECCIONABLE", "|o--o{", "DOCUMENTO", "es descrito en"),
    ("COLECCIONABLE", "||--o{", "IMAGEN", "aparece en"),
    ("IMAGEN", "||--o{", "IMAGEN_ETIQUETA", "lleva"),
    ("ETIQUETA", "||--o{", "IMAGEN_ETIQUETA", "se asigna en"),
    ("USUARIO", "||--o{", "CONSULTA", "formula"),
    ("PREGUNTA", "|o--o{", "CONSULTA", "se ejecuta como"),
    ("EXPERIMENTO", "|o--o{", "CONSULTA", "agrupa"),
    ("ESTRATEGIA_CHUNKING", "|o--o{", "CONSULTA", "se aplica en"),
    ("CONSULTA", "||--o|", "EVALUACION", "se evalúa en"),
    ("CONSULTA", "||--o{", "RESULTADO", "obtiene"),
    ("EMBEDDING_TEXTO", "|o--o{", "RESULTADO", "se recupera como chunk en"),
    ("IMAGEN", "|o--o{", "RESULTADO", "se recupera como imagen en"),
    ("DOCUMENTO", "||--o{", "EMBEDDING_TEXTO", "se fragmenta en"),
    ("ESTRATEGIA_CHUNKING", "||--o{", "EMBEDDING_TEXTO", "produce"),
    ("IMAGEN", "||--o{", "EMBEDDING_IMAGEN", "se vectoriza en"),
    ("CONSULTA", "||--o|", "QUERY_EMBEDDING", "se codifica en"),
]

VISTAS = {
    "erd_completo": (set(ENTIDADES), True),
    "erd_general": (set(ENTIDADES), False),
    "erd_transaccional": ({"USUARIO", "CLIENTE", "CATEGORIA", "EDITORIAL", "COLECCIONABLE", "PEDIDO",
                           "DETALLE_PEDIDO", "PAGO", "MOVIMIENTO_INVENTARIO", "RESENA", "DOCUMENTO",
                           "IMAGEN"}, True),
    "erd_rag_vectorial": ({"USUARIO", "DOCUMENTO", "IMAGEN", "ETIQUETA", "IMAGEN_ETIQUETA",
                           "ESTRATEGIA_CHUNKING", "EXPERIMENTO", "PREGUNTA", "CONSULTA", "RESULTADO",
                           "EVALUACION", "EMBEDDING_TEXTO", "EMBEDDING_IMAGEN", "QUERY_EMBEDDING"}, True),
}

# Entidades que aparecen en una vista solo como referencia (sin atributos).
REFERENCIA = {
    "erd_transaccional": {"DOCUMENTO", "IMAGEN"},
    "erd_rag_vectorial": {"USUARIO"},
}


def generar(nombre, entidades, con_atributos):
    ref = REFERENCIA.get(nombre, set())
    lineas = ["---", "config:", "  er:", "    layoutDirection: TB", "---", "erDiagram"]
    for a, card, b, verbo in RELACIONES:
        if a in entidades and b in entidades:
            lineas.append(f'    {a} {card} {b} : "{verbo}"')
    for ent in sorted(entidades):
        zona, attrs = ENTIDADES[ent]
        if con_atributos and ent not in ref:
            lineas.append(f"    {ent} {{")
            for tipo, campo, llave in attrs:
                lineas.append(f"        {tipo} {campo} {llave}".rstrip())
            lineas.append("    }")
        else:
            # Vista general o entidad de referencia: solo la llave primaria.
            lineas.append(f"    {ent} {{")
            for tipo, campo, llave in attrs:
                if "PK" in llave:
                    lineas.append(f"        {tipo} {campo} {llave}")
            lineas.append("    }")
    for zona, (relleno, borde) in ZONAS.items():
        lineas.append(f"    classDef {zona} fill:{relleno},stroke:{borde},stroke-width:2px")
    for ent in sorted(entidades):
        lineas.append(f"    class {ent} {ENTIDADES[ent][0]}")
    (AQUI / f"{nombre}.mmd").write_text("\n".join(lineas) + "\n", encoding="utf-8")


if __name__ == "__main__":
    for nombre, (ents, attrs) in VISTAS.items():
        generar(nombre, ents, attrs)
    print(f"{len(ENTIDADES)} entidades, {len(RELACIONES)} relaciones")
