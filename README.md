# Tienda de coleccionables: sistema híbrido relacional-vectorial para RAG

Proyecto final de Bases de Datos Relacionales, Universidad de Caldas.
José Miguel Correa Gutiérrez · Valery Restrepo.

La tienda vende cartas, cómics, manga y figuras. El sistema registra las ventas (clientes, pedidos,
pagos e inventario) y responde preguntas en lenguaje natural sobre reglas de juego, guías de
conservación, reseñas de compradores y políticas, con recuperación híbrida (SQL + pgvector) y un LLM.

## Contenido

| Ruta | Qué es |
|---|---|
| `sql/schema.sql` | Esquema completo: 23 tablas, triggers de reglas de negocio, índices HNSW, vistas y RLS. Re-ejecutable. |
| `sql/pruebas_integridad.sql` | 13 pruebas de las reglas del modelo. Corre dentro de una transacción con `ROLLBACK`. |
| `erd/erd_general.png` | ERD de todas las entidades y relaciones (notación pata de gallo). |
| `erd/erd_transaccional.png` | ERD con atributos: usuarios, catálogo y transacciones. |
| `erd/erd_rag_vectorial.png` | ERD con atributos: contenido, experimento y zona vectorial. |
| `erd/erd_completo.png` / `.svg` | ERD completo en alta resolución. |
| `erd/*.mmd`, `erd/gen_erd.py` | Fuente Mermaid del ERD (se edita en `gen_erd.py`). |
| `notebooks/E1_entorno_supabase.ipynb` | Notebook de Colab que crea el esquema en Supabase y lo verifica. |
| `notebooks/E2_datos.ipynb` | Carga de datos, ventas, estrategias de chunking y piloto del umbral. |
| `sql/consultas.sql` | Consultas SQL, vectoriales e híbridas de la Entrega 2. |
| `datos/` | Catálogo, documentos, reseñas, preguntas y fotos (con fuente y licencia) en CSV. |
| `docs/` | Documento de la Entrega 1 e informe de la Entrega 2. |
| `app/` | Interfaz web en Streamlit (ver [app/README.md](app/README.md)). |

## Interfaz

| Pantalla | Qué muestra |
|---|---|
| Catálogo | Los productos con foto, tipo, precio y existencias, con filtro por categoría y búsqueda por nombre. |
| Asistente | Preguntas en lenguaje natural respondidas con RAG, con sus fuentes y las fotos relacionadas. |
| Resultados | Comparación de las tres estrategias de chunking con las métricas de RAGAS. |

Con las dependencias instaladas y `.streamlit/secrets.toml` completo, desde la raíz del repositorio:

```powershell
& "$HOME\venv-tienda\Scripts\python.exe" -m streamlit run app\app.py
```

La instalación paso a paso está en [app/README.md](app/README.md).

## Cómo levantar el entorno

**Supabase + Colab (entorno oficial del proyecto)**

1. Abrir `notebooks/E1_entorno_supabase.ipynb` en Colab.
2. Guardar en *Secrets* la variable `SUPABASE_DB_URL` (cadena *Session pooler* del proyecto de Supabase).
3. Ejecutar todas las celdas. El notebook corre `schema.sql`, muestra las versiones y ejecuta las pruebas.

También se puede pegar `sql/schema.sql` en el SQL Editor de Supabase y ejecutarlo.

**Docker (alternativa local)**

```bash
docker run -d --name coleccionables -e POSTGRES_PASSWORD=postgres -p 5432:5432 pgvector/pgvector:pg17
docker exec -i coleccionables psql -U postgres -v ON_ERROR_STOP=1 < sql/schema.sql
docker exec -i coleccionables psql -U postgres -v ON_ERROR_STOP=1 < sql/pruebas_integridad.sql
```

Requiere PostgreSQL 15 o superior (las vistas usan `security_invoker`).

## Modelos

| Uso | Modelo | Dimensión |
|---|---|---|
| Chunks y preguntas (texto ↔ texto, ES/EN) | `intfloat/multilingual-e5-small` | 384 |
| Imágenes (píxeles) | `clip-ViT-B-32` (codificador de imagen) | 512 |
| Pregunta y metadatos de imagen (texto → imagen, ES/EN) | `sentence-transformers/clip-ViT-B-32-multilingual-v1` | 512 |
| Generación | Groq `openai/gpt-oss-20b`, temperatura 0, máximo 1.024 tokens | — |
| Evaluación RAGAS 0.2.15 | Groq `openai/gpt-oss-120b` | — |
