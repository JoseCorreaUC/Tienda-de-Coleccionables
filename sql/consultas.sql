-- =====================================================================
-- Consultas de prueba · Entrega 2 · Tienda de coleccionables
-- Se ejecutan en el SQL Editor de Supabase, una por una.
-- Las consultas vectoriales usan como "pregunta" un vector que ya está
-- guardado en la base (subconsulta), para poder correrlas sin Python.
-- Operador <=> = distancia coseno (pgvector). Más pequeña = más parecidos.
-- score = 1 - distancia = similitud coseno (1 = idénticos).
-- También se pueden ejecutar en la interfaz: localhost:8501/laboratorio → Consola SQL.
-- Resultados esperados de cada consulta: informe E2, sección 4.
-- =====================================================================


-- ---------------------------------------------------------------------
-- A. CONSULTAS SQL CLÁSICAS
-- ---------------------------------------------------------------------

-- A1. Filtrar imágenes por etiqueta (ejemplo del enunciado)
SELECT Coleccionables.sku, Imagenes.ruta_archivo, Imagenes.descripcion
FROM Imagenes
JOIN Imagen_Etiqueta ON Imagen_Etiqueta.id_img = Imagenes.id_img
JOIN Etiquetas       ON Etiquetas.id_etiqueta = Imagen_Etiqueta.id_etiqueta
JOIN Coleccionables  ON Coleccionables.id_coleccionable = Imagenes.id_coleccionable
WHERE Etiquetas.nombre = 'manga'
ORDER BY Coleccionables.sku;

-- A2. Los 5 productos más vendidos (unidades) en pedidos entregados
SELECT Coleccionables.sku, Coleccionables.nombre,
       SUM(Detalle_Pedido.cantidad) AS unidades_vendidas
FROM Detalle_Pedido
JOIN Pedidos        ON Pedidos.id_pedido = Detalle_Pedido.id_pedido
JOIN Coleccionables ON Coleccionables.id_coleccionable = Detalle_Pedido.id_coleccionable
WHERE Pedidos.estado = 'entregado'
GROUP BY Coleccionables.sku, Coleccionables.nombre
ORDER BY unidades_vendidas DESC
LIMIT 5;

-- A3. Calificación promedio de las reseñas por categoría
SELECT Categorias.nombre AS categoria,
       COUNT(*) AS resenas,
       ROUND(AVG(Resenas.calificacion), 2) AS calificacion_promedio
FROM Resenas
JOIN Detalle_Pedido ON Detalle_Pedido.id_detalle = Resenas.id_detalle
JOIN Coleccionables ON Coleccionables.id_coleccionable = Detalle_Pedido.id_coleccionable
JOIN Categorias     ON Categorias.id_categoria = Coleccionables.id_categoria
GROUP BY Categorias.nombre
ORDER BY calificacion_promedio DESC;


-- ---------------------------------------------------------------------
-- B. CONSULTAS VECTORIALES
-- ---------------------------------------------------------------------

-- B1. Texto → texto: los 5 pedazos (estrategia semantic) más parecidos
--     al pedazo de la guía de conservación que habla de la humedad.
SELECT Documentos.titulo, Embeddings_Texto.chunk_texto,
       1 - (Embeddings_Texto.vector_embedding <=> (
              SELECT Embeddings_Texto.vector_embedding
              FROM Embeddings_Texto
              WHERE Embeddings_Texto.estrategia_chunking = 'semantic'
                AND Embeddings_Texto.chunk_texto LIKE '%mayor enemigo del cartón%'
              LIMIT 1)) AS score
FROM Embeddings_Texto
JOIN Documentos ON Documentos.id_doc = Embeddings_Texto.id_doc
WHERE Embeddings_Texto.estrategia_chunking = 'semantic'
ORDER BY score DESC
LIMIT 5;

-- B2. Imagen → imagen: las 5 fotos más parecidas (por píxeles) a la foto de CAR-009
SELECT Coleccionables.sku, Imagenes.descripcion,
       1 - (Embeddings_Imagen.vector_embedding <=> (
              SELECT Embeddings_Imagen.vector_embedding
              FROM Embeddings_Imagen
              JOIN Imagenes       ON Imagenes.id_img = Embeddings_Imagen.id_img
              JOIN Coleccionables ON Coleccionables.id_coleccionable = Imagenes.id_coleccionable
              WHERE Coleccionables.sku = 'CAR-009' AND Embeddings_Imagen.tipo_vector = 'imagen')) AS score
FROM Embeddings_Imagen
JOIN Imagenes       ON Imagenes.id_img = Embeddings_Imagen.id_img
JOIN Coleccionables ON Coleccionables.id_coleccionable = Imagenes.id_coleccionable
WHERE Embeddings_Imagen.tipo_vector = 'imagen'
ORDER BY score DESC
LIMIT 5;

-- B3. Texto → imagen: las 5 fotos cuyos píxeles más se parecen a la
--     DESCRIPCIÓN (vector de texto CLIP) de la foto de MAN-001.
--     Funciona porque CLIP pone texto e imagen en el mismo espacio de 512.
SELECT Coleccionables.sku, Imagenes.descripcion,
       1 - (Embeddings_Imagen.vector_embedding <=> (
              SELECT Embeddings_Imagen.vector_embedding
              FROM Embeddings_Imagen
              JOIN Imagenes       ON Imagenes.id_img = Embeddings_Imagen.id_img
              JOIN Coleccionables ON Coleccionables.id_coleccionable = Imagenes.id_coleccionable
              WHERE Coleccionables.sku = 'MAN-001' AND Embeddings_Imagen.tipo_vector = 'metadatos')) AS score
FROM Embeddings_Imagen
JOIN Imagenes       ON Imagenes.id_img = Embeddings_Imagen.id_img
JOIN Coleccionables ON Coleccionables.id_coleccionable = Imagenes.id_coleccionable
WHERE Embeddings_Imagen.tipo_vector = 'imagen'
ORDER BY score DESC
LIMIT 5;


-- ---------------------------------------------------------------------
-- C. CONSULTAS HÍBRIDAS (filtros SQL + orden por similitud)
-- ---------------------------------------------------------------------

-- C1. Reseñas en español de 2024, con 4 estrellas o más, sobre figuras,
--     ordenadas por parecido al pedazo de la guía de figuras sobre luz y calor.
SELECT Documentos.titulo, Resenas.calificacion, Documentos.fecha, Embeddings_Texto.chunk_texto,
       1 - (Embeddings_Texto.vector_embedding <=> (
              SELECT Embeddings_Texto.vector_embedding
              FROM Embeddings_Texto
              WHERE Embeddings_Texto.estrategia_chunking = 'sentence-aware'
                AND Embeddings_Texto.chunk_texto LIKE '%luz solar directa decolora%'
              LIMIT 1)) AS score
FROM Embeddings_Texto
JOIN Documentos     ON Documentos.id_doc = Embeddings_Texto.id_doc
JOIN Resenas        ON Resenas.id_doc = Documentos.id_doc
JOIN Coleccionables ON Coleccionables.id_coleccionable = Documentos.id_coleccionable
JOIN Categorias     ON Categorias.id_categoria = Coleccionables.id_categoria
WHERE Documentos.idioma = 'es'
  AND Documentos.fecha BETWEEN '2024-01-01' AND '2024-12-31'
  AND Resenas.calificacion >= 4
  AND Categorias.nombre = 'figura'
  AND Embeddings_Texto.estrategia_chunking = 'sentence-aware'
ORDER BY score DESC
LIMIT 5;

-- C2. Fotos de la categoría figura, ordenadas por parecido (vector combinado)
--     a la foto de la estatua de Batman (FIG-008).
SELECT Coleccionables.sku, Coleccionables.nombre, Imagenes.descripcion,
       1 - (Embeddings_Imagen.vector_embedding <=> (
              SELECT Embeddings_Imagen.vector_embedding
              FROM Embeddings_Imagen
              JOIN Imagenes       ON Imagenes.id_img = Embeddings_Imagen.id_img
              JOIN Coleccionables ON Coleccionables.id_coleccionable = Imagenes.id_coleccionable
              WHERE Coleccionables.sku = 'FIG-008' AND Embeddings_Imagen.tipo_vector = 'combinado')) AS score
FROM Embeddings_Imagen
JOIN Imagenes       ON Imagenes.id_img = Embeddings_Imagen.id_img
JOIN Coleccionables ON Coleccionables.id_coleccionable = Imagenes.id_coleccionable
JOIN Categorias     ON Categorias.id_categoria = Coleccionables.id_categoria
WHERE Categorias.nombre = 'figura'
  AND Embeddings_Imagen.tipo_vector = 'combinado'
  AND Coleccionables.sku <> 'FIG-008'
ORDER BY score DESC
LIMIT 5;

-- C3. Documentos en inglés publicados en 2024 (fichas y guías), ordenados
--     por parecido al pedazo sobre fundas de la guía de conservación.
--     (Variante del ejemplo del enunciado: "documentos en inglés publicados en 2024")
SELECT Documentos.tipo_documento, Documentos.titulo, Embeddings_Texto.chunk_texto,
       1 - (Embeddings_Texto.vector_embedding <=> (
              SELECT Embeddings_Texto.vector_embedding
              FROM Embeddings_Texto
              WHERE Embeddings_Texto.estrategia_chunking = 'fixed-size'
                AND Embeddings_Texto.chunk_texto LIKE '%libres de PVC%'
              LIMIT 1)) AS score
FROM Embeddings_Texto
JOIN Documentos ON Documentos.id_doc = Embeddings_Texto.id_doc
WHERE Documentos.idioma = 'en'
  AND Documentos.fecha BETWEEN '2024-01-01' AND '2024-12-31'
  AND Documentos.tipo_documento IN ('ficha', 'guia')
  AND Embeddings_Texto.estrategia_chunking = 'fixed-size'
ORDER BY score DESC
LIMIT 5;
