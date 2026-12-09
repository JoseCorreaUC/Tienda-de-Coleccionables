-- =====================================================================
-- Tienda de coleccionables: esquema híbrido relacional-vectorial para RAG
-- Entrega 1 (versión corregida)
--
-- Destino: SQL Editor de Supabase (PostgreSQL 15 o superior, con pgvector).
-- También corre en Docker con la imagen pgvector/pgvector:pg17.
--
-- El script es re-ejecutable: usa IF NOT EXISTS, CREATE OR REPLACE y
-- ON CONFLICT DO NOTHING. Se puede correr varias veces sin errores.
-- Si cambia la definición de una tabla que ya existe, primero hay que
-- ejecutar el bloque de reinicio (sección 0).
--
-- Zonas del modelo:
--   A. Usuarios y clientes
--   B. Catálogo
--   C. Transacciones (pedidos, detalle, pagos, inventario)
--   D. Contenido para RAG (documentos, reseñas, imágenes, etiquetas)
--   E. Experimento y consultas (estrategias, experimentos, preguntas,
--      consultas, resultados, evaluaciones)
--   F. Zona vectorial (embeddings de texto, de imagen y de consulta)
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. Reinicio (opcional). Descomentar SOLO para borrar todo y empezar
--    de cero. Borra también los datos.
-- ---------------------------------------------------------------------
-- DROP VIEW  IF EXISTS public.v_metricas_por_estrategia,
--                      public.v_metricas_por_estrategia_y_tipo,
--                      public.v_consultas, public.v_total_pedidos,
--                      public.v_stock_coleccionables;
-- DROP TABLE IF EXISTS
--     public.QueryEmbeddings, public.Embeddings_Imagen, public.Resultados,
--     public.Evaluaciones, public.Embeddings_Texto, public.Consultas,
--     public.Preguntas, public.Experimentos, public.Estrategias_Chunking,
--     public.Imagen_Etiqueta, public.Etiquetas, public.Imagenes,
--     public.Resenas, public.Documentos, public.Movimientos_Inventario,
--     public.Pagos, public.Detalle_Pedido, public.Pedidos,
--     public.Coleccionables, public.Editoriales, public.Categorias,
--     public.Clientes, public.Usuarios
--     CASCADE;

-- ---------------------------------------------------------------------
-- 1. Extensión pgvector
--    Supabase instala las extensiones en el esquema "extensions", por eso
--    el tipo y las clases de operadores se califican con ese esquema.
-- ---------------------------------------------------------------------
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS vector WITH SCHEMA extensions;

-- =====================================================================
-- A. USUARIOS Y CLIENTES
-- =====================================================================

-- Toda persona que entra al sistema (cliente, empleado o administrador).
CREATE TABLE IF NOT EXISTS public.Usuarios (
    id_usuario      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre          VARCHAR(100) NOT NULL,
    email           VARCHAR(150) NOT NULL UNIQUE,
    rol             VARCHAR(20)  NOT NULL
                    CHECK (rol IN ('cliente', 'empleado', 'administrador')),
    fecha_registro  TIMESTAMPTZ  NOT NULL DEFAULT now()
);

-- Subtipo de Usuario: solo los usuarios con rol 'cliente' compran.
-- La PK es a la vez FK (relación 1:1 de especialización).
CREATE TABLE IF NOT EXISTS public.Clientes (
    id_cliente           BIGINT PRIMARY KEY
                         REFERENCES public.Usuarios(id_usuario) ON DELETE CASCADE,
    documento_identidad  VARCHAR(20)  NOT NULL UNIQUE,
    telefono             VARCHAR(20),
    direccion            VARCHAR(200) NOT NULL,
    ciudad               VARCHAR(80)  NOT NULL
);

-- =====================================================================
-- B. CATÁLOGO
-- =====================================================================
CREATE TABLE IF NOT EXISTS public.Categorias (
    id_categoria BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre       VARCHAR(50) NOT NULL UNIQUE      -- carta, cómic, manga, figura, otro
);

CREATE TABLE IF NOT EXISTS public.Editoriales (
    id_editorial BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre       VARCHAR(120) NOT NULL UNIQUE,
    pais         VARCHAR(60)
);

-- El stock NO se guarda aquí: se calcula a partir de Movimientos_Inventario
-- (vista v_stock_coleccionables), así no hay un número suelto que se
-- desincronice de las ventas.
CREATE TABLE IF NOT EXISTS public.Coleccionables (
    id_coleccionable BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sku              VARCHAR(30)  NOT NULL UNIQUE,
    nombre           VARCHAR(200) NOT NULL,
    id_categoria     BIGINT NOT NULL REFERENCES public.Categorias(id_categoria),
    id_editorial     BIGINT REFERENCES public.Editoriales(id_editorial),  -- opcional
    anio             INT CHECK (anio BETWEEN 1900 AND 2100),
    precio           NUMERIC(10,2) NOT NULL CHECK (precio >= 0),
    activo           BOOLEAN NOT NULL DEFAULT TRUE
);

-- =====================================================================
-- C. TRANSACCIONES
-- =====================================================================
CREATE TABLE IF NOT EXISTS public.Pedidos (
    id_pedido        BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_cliente       BIGINT NOT NULL REFERENCES public.Clientes(id_cliente),
    fecha            TIMESTAMPTZ NOT NULL DEFAULT now(),
    estado           VARCHAR(20) NOT NULL DEFAULT 'pendiente'
                     CHECK (estado IN ('pendiente', 'pagado', 'enviado',
                                       'entregado', 'cancelado')),
    direccion_envio  VARCHAR(200) NOT NULL   -- dirección de ESTE envío (puede
                                             -- diferir de la del cliente)
);

-- precio_unitario es el precio pactado en la venta. No es redundante con
-- Coleccionables.precio: el precio del catálogo cambia y el de la venta no.
CREATE TABLE IF NOT EXISTS public.Detalle_Pedido (
    id_detalle        BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_pedido         BIGINT NOT NULL REFERENCES public.Pedidos(id_pedido) ON DELETE CASCADE,
    id_coleccionable  BIGINT NOT NULL REFERENCES public.Coleccionables(id_coleccionable),
    cantidad          INT NOT NULL CHECK (cantidad > 0),
    precio_unitario   NUMERIC(10,2) NOT NULL CHECK (precio_unitario >= 0),
    UNIQUE (id_pedido, id_coleccionable)
);

CREATE TABLE IF NOT EXISTS public.Pagos (
    id_pago     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_pedido   BIGINT NOT NULL REFERENCES public.Pedidos(id_pedido),
    fecha       TIMESTAMPTZ NOT NULL DEFAULT now(),
    monto       NUMERIC(12,2) NOT NULL CHECK (monto > 0),
    metodo      VARCHAR(20) NOT NULL
                CHECK (metodo IN ('tarjeta', 'pse', 'transferencia', 'efectivo')),
    estado      VARCHAR(20) NOT NULL DEFAULT 'pendiente'
                CHECK (estado IN ('pendiente', 'aprobado', 'rechazado')),
    referencia  VARCHAR(60) UNIQUE        -- código de la pasarela, si existe
);

-- Libro de inventario. Convención de signo:
--   entrada, devolucion -> cantidad > 0
--   salida              -> cantidad < 0 y referencia a la línea vendida
--   ajuste              -> cualquier signo (conteo físico, pérdida, daño)
-- Stock disponible = SUM(cantidad) por coleccionable.
CREATE TABLE IF NOT EXISTS public.Movimientos_Inventario (
    id_movimiento     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_coleccionable  BIGINT NOT NULL REFERENCES public.Coleccionables(id_coleccionable),
    tipo              VARCHAR(20) NOT NULL
                      CHECK (tipo IN ('entrada', 'salida', 'devolucion', 'ajuste')),
    cantidad          INT NOT NULL CHECK (cantidad <> 0),
    fecha             TIMESTAMPTZ NOT NULL DEFAULT now(),
    id_detalle        BIGINT REFERENCES public.Detalle_Pedido(id_detalle),
    id_usuario        BIGINT REFERENCES public.Usuarios(id_usuario),   -- quien lo registra
    observacion       VARCHAR(200),
    CHECK (
        (tipo IN ('entrada', 'devolucion') AND cantidad > 0) OR
        (tipo = 'salida' AND cantidad < 0) OR
        (tipo = 'ajuste')
    ),
    -- Toda salida corresponde a una línea de pedido.
    CHECK (tipo <> 'salida' OR id_detalle IS NOT NULL)
);

-- =====================================================================
-- D. CONTENIDO PARA RAG
-- =====================================================================
CREATE TABLE IF NOT EXISTS public.Documentos (
    id_doc            BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    titulo            VARCHAR(200) NOT NULL,
    tipo_documento    VARCHAR(20)  NOT NULL
                      CHECK (tipo_documento IN ('ficha', 'resena', 'guia', 'politica')),
    idioma            CHAR(2) NOT NULL CHECK (idioma IN ('es', 'en')),
    fecha             DATE NOT NULL,
    fuente            VARCHAR(200),
    contenido_texto   TEXT NOT NULL,
    id_coleccionable  BIGINT REFERENCES public.Coleccionables(id_coleccionable),
    -- Fichas y reseñas siempre hablan de un producto; guías y políticas pueden no hacerlo.
    CHECK (tipo_documento NOT IN ('ficha', 'resena') OR id_coleccionable IS NOT NULL)
);

-- La reseña la escribe un cliente sobre un producto que compró: se liga a la
-- línea de pedido (Detalle_Pedido), de donde salen el cliente (vía Pedidos)
-- y el coleccionable. El texto vive en Documentos para poder vectorizarlo.
CREATE TABLE IF NOT EXISTS public.Resenas (
    id_resena     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_detalle    BIGINT NOT NULL UNIQUE REFERENCES public.Detalle_Pedido(id_detalle),
    id_doc        BIGINT NOT NULL UNIQUE REFERENCES public.Documentos(id_doc) ON DELETE CASCADE,
    calificacion  SMALLINT NOT NULL CHECK (calificacion BETWEEN 1 AND 5)
    -- La fecha de la reseña es Documentos.fecha (no se repite aquí).
);

-- La fotografía es de un coleccionable (no de un documento): borrar una
-- reseña o una ficha no borra la foto ni su embedding.
CREATE TABLE IF NOT EXISTS public.Imagenes (
    id_img            BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_coleccionable  BIGINT NOT NULL REFERENCES public.Coleccionables(id_coleccionable) ON DELETE CASCADE,
    ruta_archivo      VARCHAR(300) NOT NULL UNIQUE,   -- ruta en Supabase Storage
    descripcion       TEXT,
    fecha_carga       TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.Etiquetas (
    id_etiqueta BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre      VARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS public.Imagen_Etiqueta (
    id_img      BIGINT NOT NULL REFERENCES public.Imagenes(id_img) ON DELETE CASCADE,
    id_etiqueta BIGINT NOT NULL REFERENCES public.Etiquetas(id_etiqueta) ON DELETE CASCADE,
    PRIMARY KEY (id_img, id_etiqueta)
);

-- =====================================================================
-- E. EXPERIMENTO Y CONSULTAS
-- =====================================================================

-- Catálogo de estrategias con sus parámetros. La PK es el nombre, con los
-- mismos valores que usa la plantilla del curso.
CREATE TABLE IF NOT EXISTS public.Estrategias_Chunking (
    estrategia_chunking  VARCHAR(20) PRIMARY KEY
                         CHECK (estrategia_chunking IN ('fixed-size', 'sentence-aware', 'semantic')),
    descripcion          VARCHAR(200) NOT NULL,
    chunk_size_tokens    INT CHECK (chunk_size_tokens > 0),
    overlap_tokens       INT CHECK (overlap_tokens >= 0),
    max_oraciones        INT CHECK (max_oraciones > 0),
    overlap_oraciones    INT CHECK (overlap_oraciones >= 0),
    umbral_similitud     NUMERIC(3,2) CHECK (umbral_similitud BETWEEN 0.75 AND 0.85),
    herramienta          VARCHAR(150) NOT NULL
);

-- Protocolo constante de una corrida del experimento.
CREATE TABLE IF NOT EXISTS public.Experimentos (
    id_experimento     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre             VARCHAR(100) NOT NULL UNIQUE,
    descripcion        TEXT,
    top_k_texto        INT NOT NULL CHECK (top_k_texto BETWEEN 1 AND 20),
    top_k_imagen       INT NOT NULL CHECK (top_k_imagen BETWEEN 0 AND 20),
    modelo_embedding   VARCHAR(100) NOT NULL,
    modelo_llm         VARCHAR(100) NOT NULL,
    temperatura        NUMERIC(3,2) NOT NULL CHECK (temperatura BETWEEN 0 AND 2),
    max_tokens         INT NOT NULL CHECK (max_tokens > 0),
    prompt_plantilla   TEXT NOT NULL,
    -- El modelo evaluador se registra en Evaluaciones.modelo_eval.
    fecha              TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Conjunto de evaluación: pregunta + respuesta esperada (ground truth).
CREATE TABLE IF NOT EXISTS public.Preguntas (
    id_pregunta              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    texto_pregunta           TEXT NOT NULL UNIQUE,
    ground_truth             TEXT NOT NULL,
    idioma                   CHAR(2) NOT NULL CHECK (idioma IN ('es', 'en')),
    tipo_documento_objetivo  VARCHAR(20) NOT NULL
                             CHECK (tipo_documento_objetivo IN ('ficha', 'resena', 'guia',
                                                                'politica', 'mixta'))
);

-- Una consulta es libre (la escribe un usuario) o experimental (ejecuta una
-- Pregunta del conjunto de evaluación con una estrategia, dentro de un
-- Experimento). En las experimentales el texto sale de Preguntas y no se
-- repite aquí (evita la dependencia transitiva id_consulta -> id_pregunta -> texto).
CREATE TABLE IF NOT EXISTS public.Consultas (
    id_consulta          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_usuario           BIGINT NOT NULL REFERENCES public.Usuarios(id_usuario),
    fecha                TIMESTAMPTZ NOT NULL DEFAULT now(),
    texto_pregunta       TEXT,
    id_pregunta          BIGINT REFERENCES public.Preguntas(id_pregunta),
    id_experimento       BIGINT REFERENCES public.Experimentos(id_experimento),
    estrategia_chunking  VARCHAR(20) REFERENCES public.Estrategias_Chunking(estrategia_chunking),
    respuesta_generada   TEXT,
    tiempo_respuesta_ms  INT CHECK (tiempo_respuesta_ms >= 0),
    -- Exactamente una fuente para el texto: escrito o tomado de Preguntas.
    CHECK ((texto_pregunta IS NULL) <> (id_pregunta IS NULL)),
    -- Pregunta y experimento van juntos, y toda consulta experimental fija estrategia.
    CHECK ((id_pregunta IS NULL) = (id_experimento IS NULL)),
    CHECK (id_experimento IS NULL OR estrategia_chunking IS NOT NULL),
    -- Cada pregunta se ejecuta una sola vez por estrategia en cada experimento.
    UNIQUE (id_experimento, id_pregunta, estrategia_chunking)
);

-- =====================================================================
-- F. ZONA VECTORIAL
-- =====================================================================

-- Un chunk por fila: documento + estrategia + modelo + posición del chunk.
CREATE TABLE IF NOT EXISTS public.Embeddings_Texto (
    id_embedding         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_doc               BIGINT NOT NULL REFERENCES public.Documentos(id_doc) ON DELETE CASCADE,
    estrategia_chunking  VARCHAR(20) NOT NULL
                         REFERENCES public.Estrategias_Chunking(estrategia_chunking),
    chunk_id             INT NOT NULL CHECK (chunk_id >= 0),   -- orden dentro del documento
    chunk_texto          TEXT NOT NULL,                        -- se entrega al LLM
    vector_embedding     extensions.vector(384) NOT NULL,      -- multilingual-e5-small
    modelo               VARCHAR(100) NOT NULL,
    UNIQUE (id_doc, estrategia_chunking, modelo, chunk_id)
);

-- Tres vectores posibles por imagen y modelo:
--   imagen     -> píxeles con el codificador de imagen de CLIP
--   metadatos  -> descripción + etiquetas con el codificador de texto de CLIP
--   combinado  -> normalizar(peso_imagen * imagen + (1 - peso_imagen) * metadatos)
CREATE TABLE IF NOT EXISTS public.Embeddings_Imagen (
    id_embedding      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_img            BIGINT NOT NULL REFERENCES public.Imagenes(id_img) ON DELETE CASCADE,
    tipo_vector       VARCHAR(12) NOT NULL
                      CHECK (tipo_vector IN ('imagen', 'metadatos', 'combinado')),
    vector_embedding  extensions.vector(512) NOT NULL,          -- CLIP ViT-B/32
    modelo            VARCHAR(100) NOT NULL,
    peso_imagen       NUMERIC(3,2) CHECK (peso_imagen BETWEEN 0 AND 1),
    CHECK ((tipo_vector = 'combinado') = (peso_imagen IS NOT NULL)),
    UNIQUE (id_img, tipo_vector, modelo)
);

-- Lo que se recuperó en cada consulta. Un resultado es un CHUNK (no el
-- documento completo) o una imagen. posicion = puesto en el ranking de su
-- modalidad (los puntajes de texto y de imagen están en espacios distintos
-- y no se mezclan en un solo ranking).
CREATE TABLE IF NOT EXISTS public.Resultados (
    id_resultado        BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_consulta         BIGINT NOT NULL REFERENCES public.Consultas(id_consulta) ON DELETE CASCADE,
    id_embedding_texto  BIGINT REFERENCES public.Embeddings_Texto(id_embedding) ON DELETE CASCADE,
    id_img              BIGINT REFERENCES public.Imagenes(id_img) ON DELETE CASCADE,
    posicion            SMALLINT NOT NULL CHECK (posicion >= 1),
    score_similitud     DOUBLE PRECISION NOT NULL,
    -- Cada resultado apunta a exactamente un chunk o a exactamente una imagen.
    CHECK ((id_embedding_texto IS NULL) <> (id_img IS NULL)),
    UNIQUE (id_consulta, id_embedding_texto),
    UNIQUE (id_consulta, id_img)
);

CREATE TABLE IF NOT EXISTS public.Evaluaciones (
    id_eval             BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- UNIQUE + NOT NULL: como máximo una evaluación por consulta.
    id_consulta         BIGINT NOT NULL UNIQUE REFERENCES public.Consultas(id_consulta) ON DELETE CASCADE,
    faithfulness        DOUBLE PRECISION CHECK (faithfulness       BETWEEN 0 AND 1),
    answer_relevancy    DOUBLE PRECISION CHECK (answer_relevancy   BETWEEN 0 AND 1),
    context_recall      DOUBLE PRECISION CHECK (context_recall     BETWEEN 0 AND 1),
    context_precision   DOUBLE PRECISION CHECK (context_precision  BETWEEN 0 AND 1),
    answer_correctness  DOUBLE PRECISION CHECK (answer_correctness BETWEEN 0 AND 1),
    modelo_eval         VARCHAR(100) NOT NULL,
    fecha               TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Vectores de la pregunta: uno por espacio vectorial.
CREATE TABLE IF NOT EXISTS public.QueryEmbeddings (
    id_qemb           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_consulta       BIGINT NOT NULL UNIQUE REFERENCES public.Consultas(id_consulta) ON DELETE CASCADE,
    vector_embedding  extensions.vector(384),   -- texto -> texto (multilingual-e5-small)
    modelo_texto      VARCHAR(100),
    vector_clip       extensions.vector(512),   -- texto -> imagen (CLIP multilingüe, texto)
    modelo_clip       VARCHAR(100),
    CHECK (vector_embedding IS NOT NULL OR vector_clip IS NOT NULL),
    CHECK ((vector_embedding IS NULL) = (modelo_texto IS NULL)),
    CHECK ((vector_clip IS NULL) = (modelo_clip IS NULL))
);

-- =====================================================================
-- G. REGLAS DE NEGOCIO QUE UN CHECK NO PUEDE EXPRESAR (TRIGGERS)
--    Las funciones usan search_path vacío y nombres calificados, como
--    recomienda Supabase.
-- =====================================================================

-- G1. Un Cliente debe ser un Usuario con rol 'cliente'.
CREATE OR REPLACE FUNCTION public.fn_validar_cliente()
RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.Usuarios u
                   WHERE u.id_usuario = NEW.id_cliente AND u.rol = 'cliente') THEN
        RAISE EXCEPTION 'El usuario % no tiene rol cliente', NEW.id_cliente
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END $$;

CREATE OR REPLACE TRIGGER trg_validar_cliente
    BEFORE INSERT OR UPDATE ON public.Clientes
    FOR EACH ROW EXECUTE FUNCTION public.fn_validar_cliente();

-- G2. El inventario nunca queda negativo, y una salida descuenta el mismo
--     coleccionable de la línea de pedido que la origina.
CREATE OR REPLACE FUNCTION public.fn_validar_movimiento()
RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $$
DECLARE
    v_stock BIGINT;
BEGIN
    IF NEW.id_detalle IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM public.Detalle_Pedido d
        WHERE d.id_detalle = NEW.id_detalle
          AND d.id_coleccionable = NEW.id_coleccionable) THEN
        RAISE EXCEPTION 'El movimiento no corresponde al coleccionable de la línea %', NEW.id_detalle
            USING ERRCODE = 'check_violation';
    END IF;

    IF NEW.cantidad < 0 THEN
        -- Bloquea el producto para que dos ventas simultáneas no vendan la misma unidad.
        PERFORM 1 FROM public.Coleccionables c
        WHERE c.id_coleccionable = NEW.id_coleccionable FOR UPDATE;

        SELECT COALESCE(SUM(m.cantidad), 0) INTO v_stock
        FROM public.Movimientos_Inventario m
        WHERE m.id_coleccionable = NEW.id_coleccionable
          AND (TG_OP = 'INSERT' OR m.id_movimiento <> NEW.id_movimiento);

        IF v_stock + NEW.cantidad < 0 THEN
            RAISE EXCEPTION 'Stock insuficiente para el coleccionable %: disponible %, solicitado %',
                NEW.id_coleccionable, v_stock, -NEW.cantidad
                USING ERRCODE = 'check_violation';
        END IF;
    END IF;
    RETURN NEW;
END $$;

CREATE OR REPLACE TRIGGER trg_validar_movimiento
    BEFORE INSERT OR UPDATE ON public.Movimientos_Inventario
    FOR EACH ROW EXECUTE FUNCTION public.fn_validar_movimiento();

-- G3. Solo reseña quien compró y recibió el producto, y el documento de la
--     reseña habla del mismo producto que se compró.
CREATE OR REPLACE FUNCTION public.fn_validar_resena()
RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $$
DECLARE
    v_col_compra BIGINT;
    v_estado     VARCHAR(20);
    v_tipo_doc   VARCHAR(20);
    v_col_doc    BIGINT;
BEGIN
    SELECT d.id_coleccionable, p.estado INTO v_col_compra, v_estado
    FROM public.Detalle_Pedido d
    JOIN public.Pedidos p ON p.id_pedido = d.id_pedido
    WHERE d.id_detalle = NEW.id_detalle;

    IF v_estado IS DISTINCT FROM 'entregado' THEN
        RAISE EXCEPTION 'Solo se puede reseñar una compra entregada (estado actual: %)', v_estado
            USING ERRCODE = 'check_violation';
    END IF;

    SELECT doc.tipo_documento, doc.id_coleccionable INTO v_tipo_doc, v_col_doc
    FROM public.Documentos doc WHERE doc.id_doc = NEW.id_doc;

    IF v_tipo_doc IS DISTINCT FROM 'resena' THEN
        RAISE EXCEPTION 'El documento % no es de tipo resena', NEW.id_doc
            USING ERRCODE = 'check_violation';
    END IF;
    IF v_col_doc IS DISTINCT FROM v_col_compra THEN
        RAISE EXCEPTION 'La reseña debe ser del mismo coleccionable comprado (%)', v_col_compra
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END $$;

CREATE OR REPLACE TRIGGER trg_validar_resena
    BEFORE INSERT OR UPDATE ON public.Resenas
    FOR EACH ROW EXECUTE FUNCTION public.fn_validar_resena();

-- G4. En una consulta con estrategia fija, los chunks recuperados deben ser
--     de esa misma estrategia (si no, la comparación entre estrategias no vale).
CREATE OR REPLACE FUNCTION public.fn_validar_resultado()
RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $$
DECLARE
    v_estr_consulta VARCHAR(20);
    v_estr_chunk    VARCHAR(20);
BEGIN
    IF NEW.id_embedding_texto IS NOT NULL THEN
        SELECT c.estrategia_chunking INTO v_estr_consulta
        FROM public.Consultas c WHERE c.id_consulta = NEW.id_consulta;

        SELECT e.estrategia_chunking INTO v_estr_chunk
        FROM public.Embeddings_Texto e WHERE e.id_embedding = NEW.id_embedding_texto;

        IF v_estr_consulta IS NOT NULL AND v_estr_consulta <> v_estr_chunk THEN
            RAISE EXCEPTION 'Chunk de estrategia % en una consulta con estrategia %',
                v_estr_chunk, v_estr_consulta
                USING ERRCODE = 'check_violation';
        END IF;
    END IF;
    RETURN NEW;
END $$;

CREATE OR REPLACE TRIGGER trg_validar_resultado
    BEFORE INSERT OR UPDATE ON public.Resultados
    FOR EACH ROW EXECUTE FUNCTION public.fn_validar_resultado();

-- G5. context_recall y answer_correctness necesitan ground truth: solo se
--     registran en consultas experimentales (con id_pregunta).
CREATE OR REPLACE FUNCTION public.fn_validar_evaluacion()
RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
    IF (NEW.context_recall IS NOT NULL OR NEW.answer_correctness IS NOT NULL)
       AND NOT EXISTS (SELECT 1 FROM public.Consultas c
                       WHERE c.id_consulta = NEW.id_consulta
                         AND c.id_pregunta IS NOT NULL) THEN
        RAISE EXCEPTION 'context_recall y answer_correctness requieren una consulta con ground truth'
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END $$;

CREATE OR REPLACE TRIGGER trg_validar_evaluacion
    BEFORE INSERT OR UPDATE ON public.Evaluaciones
    FOR EACH ROW EXECUTE FUNCTION public.fn_validar_evaluacion();

-- =====================================================================
-- H. ÍNDICES
-- =====================================================================
-- Búsqueda vectorial aproximada (HNSW, distancia coseno). Un índice parcial
-- por estrategia: cada consulta experimental filtra por una sola estrategia.
CREATE INDEX IF NOT EXISTS idx_emb_texto_hnsw_fixed
    ON public.Embeddings_Texto USING hnsw (vector_embedding extensions.vector_cosine_ops)
    WHERE estrategia_chunking = 'fixed-size';
CREATE INDEX IF NOT EXISTS idx_emb_texto_hnsw_sentence
    ON public.Embeddings_Texto USING hnsw (vector_embedding extensions.vector_cosine_ops)
    WHERE estrategia_chunking = 'sentence-aware';
CREATE INDEX IF NOT EXISTS idx_emb_texto_hnsw_semantic
    ON public.Embeddings_Texto USING hnsw (vector_embedding extensions.vector_cosine_ops)
    WHERE estrategia_chunking = 'semantic';
CREATE INDEX IF NOT EXISTS idx_emb_imagen_hnsw
    ON public.Embeddings_Imagen USING hnsw (vector_embedding extensions.vector_cosine_ops);

-- Índices relacionales para filtros, joins y consultas híbridas.
CREATE INDEX IF NOT EXISTS idx_docs_idioma_fecha       ON public.Documentos (idioma, fecha);
CREATE INDEX IF NOT EXISTS idx_docs_tipo               ON public.Documentos (tipo_documento);
CREATE INDEX IF NOT EXISTS idx_docs_coleccionable      ON public.Documentos (id_coleccionable);
CREATE INDEX IF NOT EXISTS idx_coleccionables_cat      ON public.Coleccionables (id_categoria);
CREATE INDEX IF NOT EXISTS idx_imagenes_coleccionable  ON public.Imagenes (id_coleccionable);
CREATE INDEX IF NOT EXISTS idx_img_etiqueta_etiqueta   ON public.Imagen_Etiqueta (id_etiqueta);
CREATE INDEX IF NOT EXISTS idx_pedidos_cliente         ON public.Pedidos (id_cliente, fecha);
CREATE INDEX IF NOT EXISTS idx_detalle_coleccionable   ON public.Detalle_Pedido (id_coleccionable);
CREATE INDEX IF NOT EXISTS idx_pagos_pedido            ON public.Pagos (id_pedido);
CREATE INDEX IF NOT EXISTS idx_mov_coleccionable       ON public.Movimientos_Inventario (id_coleccionable);
CREATE INDEX IF NOT EXISTS idx_mov_detalle             ON public.Movimientos_Inventario (id_detalle);
CREATE INDEX IF NOT EXISTS idx_consultas_usuario       ON public.Consultas (id_usuario);
CREATE INDEX IF NOT EXISTS idx_consultas_experimento   ON public.Consultas (id_experimento, estrategia_chunking);
CREATE INDEX IF NOT EXISTS idx_resultados_consulta     ON public.Resultados (id_consulta);
CREATE INDEX IF NOT EXISTS idx_emb_texto_doc           ON public.Embeddings_Texto (id_doc);

-- =====================================================================
-- I. VISTAS (security_invoker: respetan el RLS de las tablas base)
-- =====================================================================
CREATE OR REPLACE VIEW public.v_stock_coleccionables
WITH (security_invoker = true) AS
SELECT c.id_coleccionable, c.sku, c.nombre,
       COALESCE(SUM(m.cantidad), 0) AS stock
FROM public.Coleccionables c
LEFT JOIN public.Movimientos_Inventario m ON m.id_coleccionable = c.id_coleccionable
GROUP BY c.id_coleccionable, c.sku, c.nombre;

CREATE OR REPLACE VIEW public.v_total_pedidos
WITH (security_invoker = true) AS
SELECT p.id_pedido, p.id_cliente, p.fecha, p.estado,
       SUM(d.cantidad * d.precio_unitario) AS total,
       COALESCE((SELECT SUM(pg.monto) FROM public.Pagos pg
                 WHERE pg.id_pedido = p.id_pedido AND pg.estado = 'aprobado'), 0) AS pagado
FROM public.Pedidos p
JOIN public.Detalle_Pedido d ON d.id_pedido = p.id_pedido
GROUP BY p.id_pedido, p.id_cliente, p.fecha, p.estado;

-- Texto efectivo de cada consulta (libre o tomado del conjunto de evaluación).
CREATE OR REPLACE VIEW public.v_consultas
WITH (security_invoker = true) AS
SELECT c.id_consulta, c.id_usuario, c.fecha, c.id_experimento, c.estrategia_chunking,
       c.id_pregunta, COALESCE(c.texto_pregunta, p.texto_pregunta) AS texto,
       p.ground_truth, c.respuesta_generada
FROM public.Consultas c
LEFT JOIN public.Preguntas p ON p.id_pregunta = c.id_pregunta;

-- RF-06: métricas RAGAS promedio por estrategia en cada experimento.
CREATE OR REPLACE VIEW public.v_metricas_por_estrategia
WITH (security_invoker = true) AS
SELECT x.id_experimento, x.nombre AS experimento, c.estrategia_chunking,
       COUNT(*)                          AS n_consultas,
       ROUND(AVG(e.faithfulness)::numeric, 3)     AS faithfulness,
       ROUND(AVG(e.answer_relevancy)::numeric, 3) AS answer_relevancy,
       ROUND(AVG(e.context_recall)::numeric, 3)   AS context_recall,
       ROUND(AVG(e.context_precision)::numeric, 3) AS context_precision
FROM public.Consultas c
JOIN public.Experimentos x ON x.id_experimento = c.id_experimento
JOIN public.Evaluaciones e ON e.id_consulta = c.id_consulta
GROUP BY x.id_experimento, x.nombre, c.estrategia_chunking;

-- Mismas métricas abiertas por tipo de documento (contrasta la hipótesis).
CREATE OR REPLACE VIEW public.v_metricas_por_estrategia_y_tipo
WITH (security_invoker = true) AS
SELECT x.id_experimento, c.estrategia_chunking, p.tipo_documento_objetivo,
       COUNT(*)                          AS n_consultas,
       ROUND(AVG(e.faithfulness)::numeric, 3)     AS faithfulness,
       ROUND(AVG(e.answer_relevancy)::numeric, 3) AS answer_relevancy,
       ROUND(AVG(e.context_recall)::numeric, 3)   AS context_recall
FROM public.Consultas c
JOIN public.Experimentos x ON x.id_experimento = c.id_experimento
JOIN public.Preguntas p    ON p.id_pregunta    = c.id_pregunta
JOIN public.Evaluaciones e ON e.id_consulta    = c.id_consulta
GROUP BY x.id_experimento, c.estrategia_chunking, p.tipo_documento_objetivo;

-- =====================================================================
-- J. ROW LEVEL SECURITY
--    Supabase expone el esquema public por su API. Con RLS activo y sin
--    políticas, la clave anónima no lee ni escribe nada; sí acceden el SQL
--    Editor, la conexión directa desde Colab y la service_role key.
-- =====================================================================
ALTER TABLE public.Usuarios               ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Clientes               ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Categorias             ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Editoriales            ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Coleccionables         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Pedidos                ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Detalle_Pedido         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Pagos                  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Movimientos_Inventario ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Documentos             ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Resenas                ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Imagenes               ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Etiquetas              ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Imagen_Etiqueta        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Estrategias_Chunking   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Experimentos           ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Preguntas              ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Consultas              ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Resultados             ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Evaluaciones           ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Embeddings_Texto       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.Embeddings_Imagen      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.QueryEmbeddings        ENABLE ROW LEVEL SECURITY;

-- =====================================================================
-- K. DATOS DE REFERENCIA (catálogos fijos)
-- =====================================================================
INSERT INTO public.Estrategias_Chunking
    (estrategia_chunking, descripcion, chunk_size_tokens, overlap_tokens,
     max_oraciones, overlap_oraciones, umbral_similitud, herramienta)
VALUES
    ('fixed-size',     'Ventana fija de tokens con solapamiento',
        256, 32, NULL, NULL, NULL,
        'Ventana propia con el tokenizador de multilingual-e5-small'),
    ('sentence-aware', 'Agrupa oraciones completas con solapamiento de una oración',
        256, NULL, 5, 1, NULL,
        'nltk sent_tokenize (spanish/english según el idioma) + agrupación propia'),
    ('semantic',       'Corta donde cae la similitud coseno entre oraciones consecutivas',
        256, NULL, NULL, NULL, 0.83,
        'Implementación propia con multilingual-e5-small')
ON CONFLICT (estrategia_chunking) DO NOTHING;

-- Ajuste de la Entrega 2: corrige las bases creadas con la versión anterior.
UPDATE public.Estrategias_Chunking
   SET herramienta = 'Ventana propia con el tokenizador de multilingual-e5-small'
 WHERE estrategia_chunking = 'fixed-size';

INSERT INTO public.Categorias (nombre)
VALUES ('carta'), ('comic'), ('manga'), ('figura'), ('otro')
ON CONFLICT (nombre) DO NOTHING;

-- ---------------------------------------------------------------------
-- Verificación rápida (ejecutar aparte)
-- ---------------------------------------------------------------------
-- SELECT version();
-- SELECT extversion FROM pg_extension WHERE extname = 'vector';
-- SELECT table_name FROM information_schema.tables
--  WHERE table_schema = 'public' AND table_type = 'BASE TABLE' ORDER BY 1;
