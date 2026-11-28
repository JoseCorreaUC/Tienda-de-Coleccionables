-- =====================================================================
-- Pruebas de integridad del esquema (ejecutar DESPUÉS de schema.sql).
-- Todo corre dentro de una transacción que termina en ROLLBACK:
-- no deja datos en la base.
-- Cada bloque "debe fallar" verifica que la regla rechace el dato inválido;
-- si la regla no lo rechaza, el script se detiene con un error.
-- =====================================================================
BEGIN;

-- ---------- Datos válidos mínimos ----------
INSERT INTO public.Usuarios (nombre, email, rol) VALUES
    ('Ana Cliente',   'ana@test.co',   'cliente'),
    ('Luis Empleado', 'luis@test.co',  'empleado'),
    ('Sara Cliente',  'sara@test.co',  'cliente');

INSERT INTO public.Clientes (id_cliente, documento_identidad, direccion, ciudad)
SELECT id_usuario, '1001', 'Cra 23 # 45-10', 'Manizales' FROM public.Usuarios WHERE email = 'ana@test.co';
INSERT INTO public.Clientes (id_cliente, documento_identidad, direccion, ciudad)
SELECT id_usuario, '1002', 'Cl 50 # 20-30', 'Pereira' FROM public.Usuarios WHERE email = 'sara@test.co';

INSERT INTO public.Editoriales (nombre, pais) VALUES ('Editorial Prueba', 'Japón');

INSERT INTO public.Coleccionables (sku, nombre, id_categoria, id_editorial, anio, precio)
SELECT 'FIG-001', 'Figura dragón edición limitada', c.id_categoria, e.id_editorial, 2024, 350000
FROM public.Categorias c, public.Editoriales e
WHERE c.nombre = 'figura' AND e.nombre = 'Editorial Prueba';

-- Entrada de inventario: 2 unidades
INSERT INTO public.Movimientos_Inventario (id_coleccionable, tipo, cantidad, id_usuario)
SELECT c.id_coleccionable, 'entrada', 2, u.id_usuario
FROM public.Coleccionables c, public.Usuarios u
WHERE c.sku = 'FIG-001' AND u.email = 'luis@test.co';

-- Pedido de Ana con 1 unidad, pago aprobado y salida de inventario
INSERT INTO public.Pedidos (id_cliente, direccion_envio, estado)
SELECT id_usuario, 'Cra 23 # 45-10', 'pendiente' FROM public.Usuarios WHERE email = 'ana@test.co';

INSERT INTO public.Detalle_Pedido (id_pedido, id_coleccionable, cantidad, precio_unitario)
SELECT p.id_pedido, c.id_coleccionable, 1, c.precio
FROM public.Pedidos p, public.Coleccionables c WHERE c.sku = 'FIG-001';

INSERT INTO public.Pagos (id_pedido, monto, metodo, estado, referencia)
SELECT id_pedido, 350000, 'pse', 'aprobado', 'PSE-0001' FROM public.Pedidos;

INSERT INTO public.Movimientos_Inventario (id_coleccionable, tipo, cantidad, id_detalle)
SELECT d.id_coleccionable, 'salida', -1, d.id_detalle FROM public.Detalle_Pedido d;

DO $$ BEGIN
    IF (SELECT stock FROM public.v_stock_coleccionables WHERE sku = 'FIG-001') <> 1 THEN
        RAISE EXCEPTION 'FALLO: el stock calculado debería ser 1';
    END IF;
    IF (SELECT total FROM public.v_total_pedidos) <> 350000 THEN
        RAISE EXCEPTION 'FALLO: el total del pedido debería ser 350000';
    END IF;
END $$;

-- Documento de reseña del mismo producto
INSERT INTO public.Documentos (titulo, tipo_documento, idioma, fecha, contenido_texto, id_coleccionable)
SELECT 'Reseña figura dragón', 'resena', 'es', DATE '2024-06-01',
       'Llegó en caja original y sin daños. La pintura es muy detallada.', id_coleccionable
FROM public.Coleccionables WHERE sku = 'FIG-001';

-- ---------- Reglas que DEBEN rechazar datos ----------

-- 1. Un empleado no puede registrarse como cliente
DO $$ BEGIN
    INSERT INTO public.Clientes (id_cliente, documento_identidad, direccion, ciudad)
    SELECT id_usuario, '2001', 'x', 'x' FROM public.Usuarios WHERE email = 'luis@test.co';
    RAISE EXCEPTION 'FALLO 1: se aceptó un empleado como cliente';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK 1: empleado rechazado como cliente';
END $$;

-- 2. Reseñar antes de recibir el pedido
DO $$ BEGIN
    INSERT INTO public.Resenas (id_detalle, id_doc, calificacion)
    SELECT d.id_detalle, doc.id_doc, 5 FROM public.Detalle_Pedido d, public.Documentos doc;
    RAISE EXCEPTION 'FALLO 2: se aceptó una reseña de un pedido no entregado';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK 2: reseña sin entrega rechazada';
END $$;

-- Ahora el pedido se entrega y la reseña sí es válida
UPDATE public.Pedidos SET estado = 'entregado';
INSERT INTO public.Resenas (id_detalle, id_doc, calificacion)
SELECT d.id_detalle, doc.id_doc, 5 FROM public.Detalle_Pedido d, public.Documentos doc;

-- 3. Una segunda reseña sobre la misma compra
DO $$ BEGIN
    INSERT INTO public.Documentos (titulo, tipo_documento, idioma, fecha, contenido_texto, id_coleccionable)
    SELECT 'Otra reseña', 'resena', 'es', DATE '2024-06-02', 'Texto', id_coleccionable
    FROM public.Coleccionables WHERE sku = 'FIG-001';
    INSERT INTO public.Resenas (id_detalle, id_doc, calificacion)
    SELECT d.id_detalle, (SELECT max(id_doc) FROM public.Documentos), 4 FROM public.Detalle_Pedido d;
    RAISE EXCEPTION 'FALLO 3: se aceptaron dos reseñas para la misma compra';
EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'OK 3: una sola reseña por compra';
END $$;

-- 4. Vender más de lo que hay en inventario (queda 1, se intenta sacar 5)
DO $$ BEGIN
    INSERT INTO public.Movimientos_Inventario (id_coleccionable, tipo, cantidad)
    SELECT id_coleccionable, 'ajuste', -5 FROM public.Coleccionables WHERE sku = 'FIG-001';
    RAISE EXCEPTION 'FALLO 4: el inventario quedó negativo';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK 4: stock insuficiente rechazado';
END $$;

-- 5. Salida de inventario sin línea de pedido
DO $$ BEGIN
    INSERT INTO public.Movimientos_Inventario (id_coleccionable, tipo, cantidad)
    SELECT id_coleccionable, 'salida', -1 FROM public.Coleccionables WHERE sku = 'FIG-001';
    RAISE EXCEPTION 'FALLO 5: se aceptó una salida sin pedido';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK 5: salida sin pedido rechazada';
END $$;

-- ---------- Experimento ----------
INSERT INTO public.Experimentos (nombre, top_k_texto, top_k_imagen, modelo_embedding,
                                 modelo_llm, temperatura, max_tokens, prompt_plantilla)
VALUES ('piloto', 5, 3, 'intfloat/multilingual-e5-small', 'llama-3.1-8b-instant', 0, 512,
        'Responde solo con el contexto: {contexto}. Pregunta: {pregunta}');

INSERT INTO public.Preguntas (texto_pregunta, ground_truth, idioma, tipo_documento_objetivo)
VALUES ('¿Cómo guardo mis cartas?', 'En fundas y carpetas sin PVC, lejos del sol.', 'es', 'guia');

INSERT INTO public.Consultas (id_usuario, id_pregunta, id_experimento, estrategia_chunking)
SELECT u.id_usuario, p.id_pregunta, x.id_experimento, 'semantic'
FROM public.Usuarios u, public.Preguntas p, public.Experimentos x WHERE u.email = 'ana@test.co';

-- 6. Misma pregunta y estrategia dos veces en el mismo experimento
DO $$ BEGIN
    INSERT INTO public.Consultas (id_usuario, id_pregunta, id_experimento, estrategia_chunking)
    SELECT u.id_usuario, p.id_pregunta, x.id_experimento, 'semantic'
    FROM public.Usuarios u, public.Preguntas p, public.Experimentos x WHERE u.email = 'ana@test.co';
    RAISE EXCEPTION 'FALLO 6: pregunta repetida para la misma estrategia';
EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'OK 6: UNIQUE (experimento, pregunta, estrategia)';
END $$;

-- 7. Consulta experimental sin estrategia
DO $$ BEGIN
    INSERT INTO public.Consultas (id_usuario, id_pregunta, id_experimento)
    SELECT u.id_usuario, p.id_pregunta, x.id_experimento
    FROM public.Usuarios u, public.Preguntas p, public.Experimentos x WHERE u.email = 'ana@test.co';
    RAISE EXCEPTION 'FALLO 7: consulta experimental sin estrategia';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK 7: consulta experimental exige estrategia';
END $$;

-- 8. Consulta libre con texto y además pregunta del dataset (texto duplicado)
DO $$ BEGIN
    INSERT INTO public.Consultas (id_usuario, texto_pregunta, id_pregunta, id_experimento, estrategia_chunking)
    SELECT u.id_usuario, 'texto', p.id_pregunta, x.id_experimento, 'fixed-size'
    FROM public.Usuarios u, public.Preguntas p, public.Experimentos x WHERE u.email = 'ana@test.co';
    RAISE EXCEPTION 'FALLO 8: se aceptó texto duplicado';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK 8: texto de la consulta en un solo lugar';
END $$;

-- Chunks de dos estrategias para el mismo documento
INSERT INTO public.Embeddings_Texto (id_doc, estrategia_chunking, chunk_id, chunk_texto, vector_embedding, modelo)
SELECT id_doc, 'semantic', 0, contenido_texto,
       ('[' || array_to_string(array_fill(0.01::float4, ARRAY[384]), ',') || ']')::extensions.vector,
       'intfloat/multilingual-e5-small'
FROM public.Documentos WHERE titulo = 'Reseña figura dragón';
INSERT INTO public.Embeddings_Texto (id_doc, estrategia_chunking, chunk_id, chunk_texto, vector_embedding, modelo)
SELECT id_doc, 'fixed-size', 0, contenido_texto,
       ('[' || array_to_string(array_fill(0.02::float4, ARRAY[384]), ',') || ']')::extensions.vector,
       'intfloat/multilingual-e5-small'
FROM public.Documentos WHERE titulo = 'Reseña figura dragón';

INSERT INTO public.Resultados (id_consulta, id_embedding_texto, posicion, score_similitud)
SELECT c.id_consulta, e.id_embedding, 1, 0.91
FROM public.Consultas c, public.Embeddings_Texto e WHERE e.estrategia_chunking = 'semantic';

-- 9. Chunk de otra estrategia en el ranking de una consulta 'semantic'
DO $$ BEGIN
    INSERT INTO public.Resultados (id_consulta, id_embedding_texto, posicion, score_similitud)
    SELECT c.id_consulta, e.id_embedding, 2, 0.80
    FROM public.Consultas c, public.Embeddings_Texto e WHERE e.estrategia_chunking = 'fixed-size';
    RAISE EXCEPTION 'FALLO 9: se mezclaron estrategias en un ranking';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK 9: estrategias no se mezclan';
END $$;

-- 10. Resultado que apunta a chunk e imagen a la vez (y a ninguno)
DO $$ BEGIN
    INSERT INTO public.Resultados (id_consulta, posicion, score_similitud)
    SELECT id_consulta, 3, 0.5 FROM public.Consultas;
    RAISE EXCEPTION 'FALLO 10: resultado sin destino';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK 10: resultado apunta a exactamente un chunk o una imagen';
END $$;

INSERT INTO public.Evaluaciones (id_consulta, faithfulness, answer_relevancy, context_recall, modelo_eval)
SELECT id_consulta, 0.9, 0.85, 0.75, 'llama-3.3-70b-versatile' FROM public.Consultas;

-- 11. context_recall en una consulta libre (sin ground truth)
INSERT INTO public.Consultas (id_usuario, texto_pregunta, estrategia_chunking)
SELECT id_usuario, '¿Tienen figuras en caja original?', 'semantic' FROM public.Usuarios WHERE email = 'sara@test.co';
DO $$ BEGIN
    INSERT INTO public.Evaluaciones (id_consulta, faithfulness, context_recall, modelo_eval)
    SELECT max(id_consulta), 0.8, 0.7, 'x' FROM public.Consultas;
    RAISE EXCEPTION 'FALLO 11: context_recall sin ground truth';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK 11: context_recall exige ground truth';
END $$;

-- 12. Vector combinado sin peso
DO $$ BEGIN
    INSERT INTO public.Imagenes (id_coleccionable, ruta_archivo)
    SELECT id_coleccionable, 'img/fig-001-a.jpg' FROM public.Coleccionables;
    INSERT INTO public.Embeddings_Imagen (id_img, tipo_vector, vector_embedding, modelo)
    SELECT id_img, 'combinado',
           ('[' || array_to_string(array_fill(0.01::float4, ARRAY[512]), ',') || ']')::extensions.vector, 'clip'
    FROM public.Imagenes;
    RAISE EXCEPTION 'FALLO 12: vector combinado sin peso';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'OK 12: el vector combinado exige peso_imagen';
END $$;

-- ---------- Vista de métricas (RF-06) ----------
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.v_metricas_por_estrategia
                   WHERE estrategia_chunking = 'semantic' AND context_recall = 0.75) THEN
        RAISE EXCEPTION 'FALLO: la vista de métricas por estrategia no devuelve el dato';
    END IF;
    RAISE NOTICE 'OK 13: v_metricas_por_estrategia responde RF-06';
END $$;

-- ---------- Búsqueda vectorial de prueba ----------
SELECT e.estrategia_chunking, e.chunk_id,
       e.vector_embedding OPERATOR(extensions.<=>)
       ('[' || array_to_string(array_fill(0.01::float4, ARRAY[384]), ',') || ']')::extensions.vector AS distancia
FROM public.Embeddings_Texto e
WHERE e.estrategia_chunking = 'semantic'
ORDER BY distancia LIMIT 3;

ROLLBACK;
