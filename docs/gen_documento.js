// Genera E1_Relacionales_Correa_Gutierrez_Restrepo.docx (versión corregida).
// Uso: node gen_documento.js   (requiere el paquete npm "docx")
const fs = require("fs");
const path = require("path");
const {
  Document, Packer, Paragraph, TextRun, Table, TableRow, TableCell, WidthType, ShadingType,
  BorderStyle, HeadingLevel, AlignmentType, LevelFormat, ImageRun, PageOrientation,
  PageNumber, Footer,
} = require("docx");

const RAIZ = path.join(__dirname, "..");
const SALIDA = path.join(__dirname, "E1_Relacionales_Correa_Gutierrez_Restrepo.docx");

// ---------- Medidas (A4, márgenes de la plantilla) ----------
const MARGEN = { top: 567, bottom: 567, left: 1134, right: 567 };
const ANCHO = 11906 - MARGEN.left - MARGEN.right;          // 10205 dxa
const ANCHO_H = 16838 - MARGEN.left - MARGEN.right;        // 15137 dxa (horizontal)
const FUENTE = "Calibri";
const FUENTE_TIT = "Times New Roman";
const GRIS = "D9D9D9";
const BORDE = { style: BorderStyle.SINGLE, size: 4, color: "A6A6A6" };
const BORDES = { top: BORDE, bottom: BORDE, left: BORDE, right: BORDE };

// ---------- Texto con marcas: **negrita** y `código` ----------
function runs(texto, base = {}) {
  const out = [];
  const partes = texto.split(/(\*\*[^*]+\*\*|`[^`]+`)/g).filter(Boolean);
  for (const p of partes) {
    if (p.startsWith("**")) out.push(new TextRun({ ...base, text: p.slice(2, -2), bold: true }));
    else if (p.startsWith("`")) out.push(new TextRun({ ...base, text: p.slice(1, -1), font: "Consolas", size: (base.size || 21) - 2 }));
    else out.push(new TextRun({ ...base, text: p }));
  }
  return out;
}
const P = (t, o = {}) => new Paragraph({ children: runs(t, o.run || {}), spacing: { after: 120, line: 264 }, alignment: o.align, ...o.par });
const H1 = (t) => new Paragraph({ heading: HeadingLevel.HEADING_1, children: [new TextRun(t)] });
const H2 = (t) => new Paragraph({ heading: HeadingLevel.HEADING_2, children: [new TextRun(t)] });
const H3 = (t) => new Paragraph({ heading: HeadingLevel.HEADING_3, children: [new TextRun(t)] });
const B = (t) => new Paragraph({ numbering: { reference: "vinetas", level: 0 }, children: runs(t), spacing: { after: 60, line: 264 } });
const PIE = (t) => new Paragraph({ children: runs(t, { italics: true, size: 18, color: "404040" }), alignment: AlignmentType.CENTER, spacing: { after: 200 } });

function tabla(encabezados, filas, anchosRel, ancho = ANCHO, tam = 18) {
  const total = anchosRel.reduce((a, b) => a + b, 0);
  const anchos = anchosRel.map((w) => Math.floor((w / total) * ancho));
  anchos[anchos.length - 1] += ancho - anchos.reduce((a, b) => a + b, 0);
  const celda = (texto, i, enc) => new TableCell({
    width: { size: anchos[i], type: WidthType.DXA },
    borders: BORDES,
    shading: enc ? { type: ShadingType.CLEAR, fill: GRIS, color: "auto" } : undefined,
    margins: { top: 50, bottom: 50, left: 90, right: 90 },
    children: String(texto).split("\n").map((linea) => new Paragraph({
      children: runs(linea, { size: tam, bold: enc || undefined }), spacing: { after: 0, line: 240 },
    })),
  });
  return new Table({
    width: { size: ancho, type: WidthType.DXA },
    columnWidths: anchos,
    rows: [
      new TableRow({ tableHeader: true, children: encabezados.map((e, i) => celda(e, i, true)) }),
      ...filas.map((f) => new TableRow({ cantSplit: true, children: f.map((c, i) => celda(c, i, false)) })),
    ],
  });
}
const ESP = () => new Paragraph({ children: [], spacing: { after: 60 } });

function codigo(texto) {
  return texto.replace(/\s+$/, "").split("\n").map((l, i, arr) => new Paragraph({
    children: [new TextRun({ text: l.length ? l : " ", font: "Consolas", size: 15 })],
    shading: { type: ShadingType.CLEAR, fill: "F2F2F2", color: "auto" },
    spacing: { after: i === arr.length - 1 ? 160 : 0, line: 220 },
  }));
}

function imagen(ruta, anchoCm) {
  const buf = fs.readFileSync(ruta);
  const w = buf.readUInt32BE(16), h = buf.readUInt32BE(20);
  const anchoPx = Math.round(anchoCm * 37.795);
  return new Paragraph({
    alignment: AlignmentType.CENTER, spacing: { after: 60 },
    children: [new ImageRun({ type: "png", data: buf, transformation: { width: anchoPx, height: Math.round(anchoPx * h / w) } })],
  });
}

// =====================================================================
// CONTENIDO
// =====================================================================
const REPO = "https://github.com/ValeR000/Tienda-de-Coleccionables";
const schema = fs.readFileSync(path.join(RAIZ, "sql", "schema.sql"), "utf8");
const ini = schema.indexOf("-- Un chunk por fila");
const fin = schema.lastIndexOf("\n-- ====", schema.indexOf("-- G. REGLAS"));
if (ini < 0 || fin <= ini) throw new Error("No se encontró el fragmento vectorial en schema.sql");
const fragmentoVectorial = schema.slice(ini, fin).trim();
const iniIdx = schema.indexOf("CREATE INDEX IF NOT EXISTS idx_emb_texto_hnsw_fixed");
const finIdx = schema.indexOf("-- Índices relacionales");
const fragmentoIndices = schema.slice(iniIdx, finIdx).trim();

const portada = [
  P("**Universidad de Caldas**", { par: { spacing: { after: 0 } } }),
  P("**Bases de datos relacionales**", { par: { spacing: { after: 0 } } }),
  P("**Plantilla Entrega 1. Proyecto Final**"),
  P("Esta plantilla corresponde a la Entrega 1: Diseño y Configuración del Sistema Híbrido Relacional-Vectorial para RAG. Reemplacen todo texto entre corchetes [ ], conserven los títulos y la numeración, y no eliminen la sección final de evaluación (la diligencia el docente)."),
  B("Entreguen en PDF con el nombre E1_Relacionales_[Apellido1]_[Apellido2]_[Apellido3].pdf."),
  B("El diagrama ERD debe ser legible al 100 % de zoom; si es grande, adjunten además la imagen en alta resolución o el archivo fuente."),
  B("Todo script SQL debe estar también en el repositorio del grupo."),
  B("Mínimo de entidades en el ERD: 12 en pareja, 15 en terna."),
  ESP(),
  tabla(["Campo", "Información del grupo"], [
    ["Nombre del proyecto", "Tienda de coleccionables: sistema híbrido relacional-vectorial para RAG"],
    ["Dominio de datos", "Tienda de coleccionables (cartas, cómics, manga y figuras): ventas, inventario y base de conocimiento"],
    ["Modalidad", "Pareja"],
    ["Entidades mínimas exigidas", "12"],
    ["Entidades en el ERD entregado", "23 (todas dibujadas en el ERD, incluidas la zona transaccional y la vectorial)"],
    ["Integrante 1 (nombre · código · correo)", "José Miguel Correa Gutiérrez · 59750 · jose.correa59750@ucaldas.edu.co"],
    ["Integrante 2 (nombre · código · correo)", "Valery Restrepo · 66395 · valery.restrepo66395@ucaldas.edu.co"],
    ["Integrante 3 (nombre · código · correo)", "No aplica (pareja)"],
    ["Repositorio Git", REPO],
    ["Entorno elegido", "Supabase + Colab (verificado también en Docker con pgvector/pgvector:pg17)"],
    ["Fecha de entrega", "28 de noviembre de 2026 (versión corregida según la revisión del 24 y 26 de noviembre)"],
  ], [35, 65], ANCHO, 19),
];

// ---------- 1. Universo del discurso ----------
const sec1 = [
  H1("1. Universo del discurso y análisis de requerimientos"),
  H2("1.1 Descripción del dominio"),
  P("La tienda vende coleccionables físicos en cuatro categorías: cartas (juegos de cartas coleccionables), cómics, manga y figuras. Cada producto tiene un código SKU, pertenece a una categoría y, cuando se conoce, a una editorial o fabricante, y tiene precio y año de lanzamiento."),
  P("**Parte transaccional.** Los clientes se registran y hacen pedidos. Cada pedido tiene una o varias líneas (producto, cantidad y precio pactado), una dirección de envío y un estado que avanza de pendiente a pagado, enviado y entregado, o termina en cancelado. Un pedido se paga con uno o varios pagos (PSE, tarjeta, transferencia o efectivo), porque un intento puede ser rechazado. El inventario se lleva como un libro de movimientos: entradas de mercancía, salidas por venta (cada una ligada a la línea del pedido que la origina), devoluciones y ajustes. El stock no es un número que se edita a mano, sino la suma de esos movimientos, y la base de datos impide vender unidades que no hay."),
  P("**Reseñas de compradores.** Cuando un pedido se entrega, el cliente puede reseñar cada producto que compró: una reseña por línea de pedido, con calificación de 1 a 5 y un texto. Así toda reseña tiene autor y proviene de un comprador real, y el asistente puede responder con opiniones verificadas."),
  P("**Base de conocimiento.** Además del catálogo y las ventas, la tienda maneja información no estructurada que los clientes consultan con frecuencia: reglas de juego, guías de conservación, reseñas, fichas detalladas de producto, políticas de envío y devolución, y fotografías de los productos. Hoy esa información está dispersa y el personal responde las mismas preguntas una y otra vez."),
  P("El sistema RAG permite que un cliente pregunte en lenguaje natural, por ejemplo \"¿cómo guardo mis cartas para que no pierdan estado?\", y reciba una respuesta fundamentada en los documentos de la tienda, acompañada de fotos de productos relacionados. También admite consultas que combinan datos transaccionales, metadatos y similitud, como \"reseñas en español de 2024, con calificación de 4 o más, de figuras que hablen del estado de la caja\"."),
  H2("1.2 Actores y fuentes de datos"),
  tabla(["Actor / fuente", "Descripción", "Volumen estimado"], [
    ["Cliente", "Se registra, compra, paga, reseña lo que recibió y hace preguntas al asistente. Rol cliente.", "50 clientes"],
    ["Empleado / administrador", "Registra productos, entradas de inventario, documentos e imágenes; despacha pedidos y revisa las métricas de calidad.", "3 a 5 usuarios"],
    ["Transacciones", "Pedidos con sus líneas, pagos y movimientos de inventario.", "150 pedidos, ~400 líneas, ~170 pagos, ~550 movimientos"],
    ["Documentos", "Fichas, reseñas, guías y políticas en español e inglés, en texto plano (columna contenido_texto).", "178 documentos: 40 fichas (80–200 palabras), 120 reseñas (150–400), 12 guías (600–1500) y 6 políticas (300–800)"],
    ["Imágenes", "Fotografías propias de los productos, sin material con derechos de autor sin licencia. Archivos en Supabase Storage con su ruta en ruta_archivo.", "100 imágenes (2 o 3 por producto)"],
    ["Conjunto de evaluación", "Preguntas redactadas por el grupo, cada una con su respuesta esperada (ground truth) tomada de los documentos.", "24 preguntas"],
  ], [22, 50, 28]),
  P("Los datos de prueba (clientes, pedidos y textos) los produce el grupo en la Entrega 2; los volúmenes anteriores son el objetivo de esa carga.", { run: { italics: true, size: 19 } }),
  H2("1.3 Requerimientos funcionales"),
  tabla(["ID", "Requerimiento", "Tipo de consulta que lo satisface"], [
    ["RF-01", "Buscar coleccionables y documentos por categoría, tipo de documento, idioma y rango de fechas.", "SQL clásica"],
    ["RF-02", "Encontrar los fragmentos (chunks) de documentos más similares a una pregunta.", "Vectorial texto-texto"],
    ["RF-03", "Encontrar fotos de productos a partir de una descripción en texto, en español o inglés.", "Vectorial texto→imagen"],
    ["RF-04", "Combinar filtros de metadatos (idioma, fecha, categoría, etiquetas, calificación) con similitud semántica.", "Híbrida"],
    ["RF-05", "Generar una respuesta en lenguaje natural con el contexto recuperado.", "RAG"],
    ["RF-06", "Consultar las métricas RAGAS por consulta, por estrategia de chunking y por tipo de documento.", "SQL analítica (vistas v_metricas_*)"],
    ["RF-07", "Encontrar fotos visualmente similares a una imagen de referencia.", "Vectorial imagen→imagen"],
    ["RF-08", "Registrar cada consulta con su usuario, fecha, respuesta y los chunks e imágenes recuperados en orden.", "SQL transaccional"],
    ["RF-09", "Registrar una venta completa (pedido, líneas, salida de inventario y pago) como una sola transacción.", "SQL transaccional (BEGIN … COMMIT)"],
    ["RF-10", "Controlar el inventario por movimientos e impedir vender sin existencias.", "SQL transaccional + trigger"],
    ["RF-11", "Registrar reseñas solo de clientes que compraron y recibieron el producto.", "SQL transaccional + trigger"],
    ["RF-12", "Consultar el historial de compras de un cliente y las ventas por producto y período.", "SQL analítica"],
    ["RF-13", "Registrar el protocolo de cada experimento y el conjunto de preguntas con ground truth.", "SQL transaccional"],
  ], [9, 63, 28]),
  H2("1.4 Requerimientos no funcionales"),
  B("**Rendimiento:** la búsqueda vectorial debe responder en menos de 1 s sobre el dataset de prueba, con índices HNSW (uno parcial por estrategia de chunking). Se mide en la Entrega 2."),
  B("**Integridad:** PK y FK en todas las relaciones; CHECK de dominios (rol, estados, métodos de pago, estrategia, idioma, métricas entre 0 y 1); UNIQUE en claves candidatas; NOT NULL en atributos obligatorios; y cinco triggers para las reglas que cruzan tablas (sección 3.3)."),
  B("**Concurrencia:** al registrar una salida de inventario se bloquea la fila del producto (SELECT … FOR UPDATE), de modo que dos ventas simultáneas no venden la misma unidad."),
  B("**Reproducibilidad:** el esquema se crea con un solo script re-ejecutable (schema.sql) desde el notebook de Colab o el SQL Editor de Supabase; pruebas_integridad.sql verifica las reglas y deja la base intacta."),
  B("**Seguridad:** Row Level Security activo en las 23 tablas del esquema public, vistas con security_invoker (respetan el RLS) y funciones con search_path vacío, como recomienda Supabase."),
  B("**Idioma:** el corpus y las preguntas son bilingües (español e inglés), así que los modelos de embeddings son multilingües."),
  B("**Costo:** todos los modelos y servicios son gratuitos o de nivel gratuito."),
  H2("1.5 Supuestos y restricciones del dominio"),
  B("Todo cliente es un usuario con rol cliente (especialización 1:1). Empleados y administradores no compran desde su cuenta de trabajo."),
  B("Un pedido pertenece a exactamente un cliente y tiene al menos una línea. Un producto aparece una sola vez por pedido; la cantidad va en la línea."),
  B("El precio de la línea es el pactado en la venta y no cambia si luego cambia el precio del catálogo."),
  B("Un pedido puede tener varios pagos. Se considera pagado cuando la suma de los pagos aprobados cubre el total (vista v_total_pedidos)."),
  B("El stock de un producto es la suma de sus movimientos y nunca es negativo. Toda salida por venta está ligada a la línea de pedido que la origina."),
  B("Una reseña la escribe el cliente que compró el producto: una por línea de pedido, y solo si el pedido está entregado. Su texto es un documento de tipo reseña sobre el mismo producto."),
  B("Cada imagen es una fotografía de exactamente un coleccionable; un coleccionable puede tener varias. Una imagen puede tener varias etiquetas y una etiqueta aplicarse a varias imágenes."),
  B("Un documento describe como máximo un coleccionable; las fichas y las reseñas siempre describen uno, y las guías y políticas pueden ser generales."),
  B("Cada consulta pertenece a un usuario. Es libre (el usuario escribe el texto) o experimental (ejecuta una pregunta del conjunto de evaluación con una estrategia, dentro de un experimento)."),
  B("Cada consulta tiene como máximo una evaluación (UNIQUE). En un experimento todas las consultas tienen exactamente una; se verifica con una consulta de control antes de comparar estrategias."),
  B("Cada resultado apunta a exactamente un chunk o a exactamente una imagen. La posición es el puesto en el ranking de su modalidad, porque los puntajes de texto y de imagen están en espacios distintos."),
];

// ---------- 2. ERD ----------
const ENTIDADES = [
  ["1", "Usuario", "Núcleo", "Persona que usa el sistema: cliente, empleado o administrador.", "id_usuario"],
  ["2", "Cliente", "Dominio (transaccional)", "Subtipo de Usuario con los datos de compra: documento, teléfono y dirección.", "id_cliente"],
  ["3", "Categoría", "Dominio", "Tipo de coleccionable: carta, cómic, manga, figura u otro.", "id_categoria"],
  ["4", "Editorial", "Dominio", "Editorial o fabricante del producto.", "id_editorial"],
  ["5", "Coleccionable", "Dominio", "Producto del catálogo.", "id_coleccionable"],
  ["6", "Pedido", "Dominio (transaccional)", "Compra de un cliente, con estado y dirección de envío.", "id_pedido"],
  ["7", "Detalle_Pedido", "Intermedia (transaccional)", "Línea del pedido: producto, cantidad y precio pactado. Resuelve la N:M Pedido–Coleccionable.", "id_detalle"],
  ["8", "Pago", "Dominio (transaccional)", "Pago o intento de pago de un pedido.", "id_pago"],
  ["9", "Movimiento_Inventario", "Dominio (transaccional)", "Entrada, salida, devolución o ajuste de unidades de un producto.", "id_movimiento"],
  ["10", "Reseña", "Dominio (transaccional)", "Calificación de un comprador sobre una línea de pedido entregada; el texto está en Documento.", "id_resena"],
  ["11", "Documento", "Núcleo", "Texto de la tienda: ficha, reseña, guía o política.", "id_doc"],
  ["12", "Imagen", "Núcleo", "Fotografía de un coleccionable.", "id_img"],
  ["13", "Etiqueta", "Dominio", "Palabra clave aplicable a imágenes (por ejemplo, \"caja original\").", "id_etiqueta"],
  ["14", "Imagen_Etiqueta", "Intermedia", "Relación N:M entre Imagen y Etiqueta.", "(id_img, id_etiqueta)"],
  ["15", "Estrategia_Chunking", "Núcleo (experimento)", "Estrategia de división y sus parámetros.", "estrategia_chunking"],
  ["16", "Experimento", "Núcleo (experimento)", "Protocolo constante de una corrida: k, LLM, temperatura, prompt.", "id_experimento"],
  ["17", "Pregunta", "Núcleo (experimento)", "Pregunta del conjunto de evaluación con su ground truth.", "id_pregunta"],
  ["18", "Consulta", "Núcleo", "Pregunta formulada al asistente (libre o experimental) y su respuesta.", "id_consulta"],
  ["19", "Resultado", "Núcleo (intermedia)", "Chunk o imagen recuperado para una consulta, con posición y puntaje.", "id_resultado"],
  ["20", "Evaluación", "Núcleo", "Métricas RAGAS de una consulta.", "id_eval"],
  ["21", "Embeddings_Texto", "Vectorial", "Chunk de un documento según una estrategia, con su vector de 384 dimensiones.", "id_embedding"],
  ["22", "Embeddings_Imagen", "Vectorial", "Vector CLIP de 512 dimensiones de una imagen (de píxeles, de metadatos o combinado).", "id_embedding"],
  ["23", "QueryEmbeddings", "Vectorial", "Vectores de la pregunta: 384 (texto-texto) y 512 (texto→imagen).", "id_qemb"],
];

const RELACIONES = [
  ["se especializa en", "Usuario", "Cliente", "1:1", "Cliente: total · Usuario: parcial", "Solo los usuarios con rol cliente tienen datos de compra."],
  ["realiza", "Cliente", "Pedido", "1:N", "Pedido: total · Cliente: parcial", "Todo pedido es de un cliente; un cliente puede no haber comprado aún."],
  ["incluye", "Pedido", "Detalle_Pedido", "1:N", "Ambas: total", "Un pedido tiene al menos una línea y cada línea es de un pedido."],
  ["se vende en", "Coleccionable", "Detalle_Pedido", "1:N", "Detalle: total · Coleccionable: parcial", "Cada línea vende un producto; un producto puede no haberse vendido."],
  ["se paga con", "Pedido", "Pago", "1:N", "Pago: total · Pedido: parcial", "Un pedido pendiente no tiene pagos; puede tener varios intentos."],
  ["modifica el stock en", "Coleccionable", "Movimiento_Inventario", "1:N", "Movimiento: total · Coleccionable: parcial", "Todo movimiento afecta a un producto."],
  ["origina salida", "Detalle_Pedido", "Movimiento_Inventario", "1:N", "Ambas: parcial", "Las salidas (y devoluciones) se ligan a la línea vendida; entradas y ajustes no."],
  ["registra", "Usuario", "Movimiento_Inventario", "1:N", "Ambas: parcial", "El empleado que registra entradas y ajustes."],
  ["es reseñado en", "Detalle_Pedido", "Reseña", "1:1", "Reseña: total · Detalle: parcial", "Una reseña por producto comprado; no toda compra se reseña."],
  ["guarda el texto de", "Documento", "Reseña", "1:1", "Reseña: total · Documento: parcial", "El texto de la reseña es un documento (para vectorizarlo); solo los de tipo reseña."],
  ["clasifica", "Categoría", "Coleccionable", "1:N", "Coleccionable: total · Categoría: parcial", "Cada producto pertenece a una categoría."],
  ["publica", "Editorial", "Coleccionable", "1:N", "Ambas: parcial", "Algunos productos no tienen editorial identificada."],
  ["es descrito en", "Coleccionable", "Documento", "1:N", "Ambas: parcial", "Fichas y reseñas describen un producto; guías y políticas pueden ser generales."],
  ["aparece en", "Coleccionable", "Imagen", "1:N", "Imagen: total · Coleccionable: parcial", "Cada foto es de un producto; un producto puede no tener fotos."],
  ["lleva", "Imagen", "Imagen_Etiqueta", "1:N", "Imagen_Etiqueta: total · Imagen: parcial", "Una imagen puede tener varias etiquetas o ninguna. Con \"se asigna en\" resuelve la N:M Imagen–Etiqueta."],
  ["se asigna en", "Etiqueta", "Imagen_Etiqueta", "1:N", "Imagen_Etiqueta: total · Etiqueta: parcial", "Una etiqueta puede aplicarse a varias imágenes o a ninguna."],
  ["formula", "Usuario", "Consulta", "1:N", "Consulta: total · Usuario: parcial", "Toda consulta tiene un usuario; un usuario puede no haber consultado."],
  ["se ejecuta como", "Pregunta", "Consulta", "1:N", "Ambas: parcial", "Una pregunta se ejecuta una vez por estrategia y experimento; las consultas libres no tienen pregunta."],
  ["agrupa", "Experimento", "Consulta", "1:N", "Ambas: parcial", "Las consultas experimentales comparten el protocolo de su experimento."],
  ["se aplica en", "Estrategia_Chunking", "Consulta", "1:N", "Ambas: parcial", "Cada consulta experimental recupera chunks de una sola estrategia."],
  ["se evalúa en", "Consulta", "Evaluación", "1:1", "Evaluación: total · Consulta: parcial", "Una evaluación por consulta; en el experimento, todas se evalúan."],
  ["obtiene", "Consulta", "Resultado", "1:N", "Resultado: total · Consulta: parcial", "Cada consulta recupera varios chunks e imágenes."],
  ["se recupera como chunk en", "Embeddings_Texto", "Resultado", "1:N", "Ambas: parcial", "Un resultado de texto apunta al chunk exacto (y así a su documento y estrategia)."],
  ["se recupera como imagen en", "Imagen", "Resultado", "1:N", "Ambas: parcial", "Un resultado de imagen apunta a la foto."],
  ["se fragmenta en", "Documento", "Embeddings_Texto", "1:N", "Embedding: total · Documento: parcial", "Cada documento produce chunks con cada estrategia."],
  ["produce", "Estrategia_Chunking", "Embeddings_Texto", "1:N", "Embedding: total · Estrategia: parcial", "Cada chunk proviene de una estrategia."],
  ["se vectoriza en", "Imagen", "Embeddings_Imagen", "1:N", "Embedding: total · Imagen: parcial", "Hasta tres vectores por imagen y modelo: imagen, metadatos y combinado."],
  ["se codifica en", "Consulta", "QueryEmbeddings", "1:1", "QueryEmbeddings: total · Consulta: parcial", "Los vectores de la pregunta en los dos espacios."],
];

const sec2 = [
  H1("2. Diseño conceptual (ERD)"),
  H2("2.1 Diagrama entidad-relación"),
  P("Notación usada: Crow's Foot (pata de gallo) · Herramienta: Mermaid. El código fuente está en la carpeta erd/ del repositorio, junto con las imágenes en alta resolución (PNG y SVG)."),
  P("El ERD tiene 23 entidades y 28 relaciones. Para que sea legible al 100 %, se presenta en tres figuras: la vista general con todas las entidades y relaciones (figura 1) y dos vistas con todos los atributos y llaves, una por zona (figuras 2 y 3). Los colores indican la zona: azul, usuarios; verde, catálogo; naranja, transacciones; morado, contenido; verde azulado, experimento y consultas; rojo, zona vectorial."),
  P("Cada etiqueta está escrita sobre su propia línea y se lee en el sentido \"entidad de origen – verbo – entidad de destino\", como en la tabla 2.3 (por ejemplo, \"Consulta se evalúa en Evaluación\"). La participación se marca con círculo (parcial, mínimo 0) o barra (total, mínimo 1)."),
];
const fig1 = [
  imagen(path.join(RAIZ, "erd", "erd_general.png"), 26.2),
  PIE("Figura 1. ERD general: 23 entidades y 28 relaciones (se muestra la llave primaria de cada entidad)."),
];
const fig3 = [
  imagen(path.join(RAIZ, "erd", "erd_rag_vectorial.png"), 24.0),
  PIE("Figura 3. Zona de contenido, experimento y vectorial, con atributos y llaves. Usuario aparece solo como referencia."),
];
const fig2 = [
  imagen(path.join(RAIZ, "erd", "erd_transaccional.png"), 15.3),
  PIE("Figura 2. Zona de usuarios, catálogo y transacciones, con atributos y llaves. Documento e Imagen aparecen solo como referencia."),
];
const sec2b = [
  H2("2.2 Catálogo de entidades"),
  P("El ERD incluye las entidades del núcleo RAG (Usuario, Documento, Imagen, Consulta, Resultado, Evaluación), las del dominio transaccional y las de la zona vectorial."),
  tabla(["#", "Entidad", "Tipo", "Descripción breve", "Atributo identificador"], ENTIDADES, [4, 19, 17, 42, 18]),
  ESP(),
  H2("2.3 Relaciones y cardinalidades"),
  tabla(["Relación", "Entidad A", "Entidad B", "Card.", "Participación", "Regla de negocio que la justifica"],
    RELACIONES, [15, 14, 16, 6, 19, 30], ANCHO, 17),
];

// ---------- 3. Diseño lógico ----------
const ESQUEMA = [
  ["Usuarios", "id_usuario", "—", "nombre, email, rol, fecha_registro", "email UNIQUE; rol CHECK (cliente, empleado, administrador)"],
  ["Clientes", "id_cliente", "id_cliente → Usuarios", "documento_identidad, telefono, direccion, ciudad", "documento_identidad UNIQUE; trigger: el usuario debe tener rol cliente"],
  ["Categorias", "id_categoria", "—", "nombre", "nombre UNIQUE"],
  ["Editoriales", "id_editorial", "—", "nombre, pais", "nombre UNIQUE"],
  ["Coleccionables", "id_coleccionable", "id_categoria → Categorias; id_editorial → Editoriales (NULL)", "sku, nombre, anio, precio, activo", "sku UNIQUE; precio ≥ 0; anio entre 1900 y 2100"],
  ["Pedidos", "id_pedido", "id_cliente → Clientes", "fecha, estado, direccion_envio", "estado CHECK (pendiente, pagado, enviado, entregado, cancelado)"],
  ["Detalle_Pedido", "id_detalle", "id_pedido → Pedidos; id_coleccionable → Coleccionables", "cantidad, precio_unitario", "UNIQUE (id_pedido, id_coleccionable); cantidad > 0; precio ≥ 0"],
  ["Pagos", "id_pago", "id_pedido → Pedidos", "fecha, monto, metodo, estado, referencia", "monto > 0; metodo y estado CHECK; referencia UNIQUE"],
  ["Movimientos_Inventario", "id_movimiento", "id_coleccionable → Coleccionables; id_detalle → Detalle_Pedido (NULL); id_usuario → Usuarios (NULL)", "tipo, cantidad, fecha, observacion", "signo de cantidad según tipo; salida exige id_detalle; trigger: stock ≥ 0"],
  ["Documentos", "id_doc", "id_coleccionable → Coleccionables (NULL)", "titulo, tipo_documento, idioma, fecha, fuente, contenido_texto", "tipo CHECK; idioma CHECK (es, en); ficha y reseña exigen coleccionable"],
  ["Resenas", "id_resena", "id_detalle → Detalle_Pedido; id_doc → Documentos", "calificacion", "id_detalle UNIQUE; id_doc UNIQUE; calificación 1–5; trigger: pedido entregado y mismo producto"],
  ["Imagenes", "id_img", "id_coleccionable → Coleccionables", "ruta_archivo, descripcion, fecha_carga", "ruta_archivo UNIQUE NOT NULL"],
  ["Etiquetas", "id_etiqueta", "—", "nombre", "nombre UNIQUE"],
  ["Imagen_Etiqueta", "(id_img, id_etiqueta)", "id_img → Imagenes; id_etiqueta → Etiquetas", "—", "PK compuesta; borrado en cascada"],
  ["Estrategias_Chunking", "estrategia_chunking", "—", "descripcion, chunk_size_tokens, overlap_tokens, max_oraciones, overlap_oraciones, umbral_similitud, herramienta", "PK CHECK (fixed-size, sentence-aware, semantic); umbral entre 0.75 y 0.85"],
  ["Experimentos", "id_experimento", "—", "nombre, descripcion, top_k_texto, top_k_imagen, modelo_embedding, modelo_llm, temperatura, max_tokens, prompt_plantilla, fecha", "nombre UNIQUE; rangos CHECK de k y temperatura"],
  ["Preguntas", "id_pregunta", "—", "texto_pregunta, ground_truth, idioma, tipo_documento_objetivo", "texto_pregunta UNIQUE; ground_truth NOT NULL"],
  ["Consultas", "id_consulta", "id_usuario → Usuarios; id_pregunta → Preguntas (NULL); id_experimento → Experimentos (NULL); estrategia_chunking → Estrategias_Chunking (NULL)", "fecha, texto_pregunta, respuesta_generada, tiempo_respuesta_ms", "texto XOR id_pregunta; pregunta ⇔ experimento; experimental exige estrategia; UNIQUE (id_experimento, id_pregunta, estrategia_chunking)"],
  ["Resultados", "id_resultado", "id_consulta → Consultas; id_embedding_texto → Embeddings_Texto (NULL); id_img → Imagenes (NULL)", "posicion, score_similitud", "CHECK: exactamente un chunk o una imagen; UNIQUE por consulta; trigger: misma estrategia"],
  ["Evaluaciones", "id_eval", "id_consulta → Consultas", "faithfulness, answer_relevancy, context_recall, context_precision, answer_correctness, modelo_eval, fecha", "id_consulta UNIQUE; métricas entre 0 y 1; trigger: recall exige ground truth"],
  ["Embeddings_Texto", "id_embedding", "id_doc → Documentos; estrategia_chunking → Estrategias_Chunking", "chunk_id, chunk_texto, vector_embedding VECTOR(384), modelo", "UNIQUE (id_doc, estrategia_chunking, modelo, chunk_id)"],
  ["Embeddings_Imagen", "id_embedding", "id_img → Imagenes", "tipo_vector, vector_embedding VECTOR(512), modelo, peso_imagen", "tipo CHECK (imagen, metadatos, combinado); peso solo en combinado; UNIQUE (id_img, tipo_vector, modelo)"],
  ["QueryEmbeddings", "id_qemb", "id_consulta → Consultas", "vector_embedding VECTOR(384), modelo_texto, vector_clip VECTOR(512), modelo_clip", "id_consulta UNIQUE; al menos un vector; cada vector con su modelo"],
];

const DEPENDENCIAS = [
  ["Usuarios", "id_usuario → nombre, email, rol, fecha_registro · email → id_usuario"],
  ["Clientes", "id_cliente → documento_identidad, telefono, direccion, ciudad · documento_identidad → id_cliente"],
  ["Categorias / Etiquetas", "id → nombre · nombre → id"],
  ["Editoriales", "id_editorial → nombre, pais · nombre → id_editorial"],
  ["Coleccionables", "id_coleccionable → sku, nombre, id_categoria, id_editorial, anio, precio, activo · sku → id_coleccionable"],
  ["Pedidos", "id_pedido → id_cliente, fecha, estado, direccion_envio"],
  ["Detalle_Pedido", "id_detalle → id_pedido, id_coleccionable, cantidad, precio_unitario · (id_pedido, id_coleccionable) → id_detalle"],
  ["Pagos", "id_pago → id_pedido, fecha, monto, metodo, estado, referencia · referencia → id_pago"],
  ["Movimientos_Inventario", "id_movimiento → id_coleccionable, tipo, cantidad, fecha, id_detalle, id_usuario, observacion"],
  ["Documentos", "id_doc → titulo, tipo_documento, idioma, fecha, fuente, contenido_texto, id_coleccionable"],
  ["Resenas", "id_resena → id_detalle, id_doc, calificacion · id_detalle → id_resena · id_doc → id_resena"],
  ["Imagenes", "id_img → id_coleccionable, ruta_archivo, descripcion, fecha_carga · ruta_archivo → id_img"],
  ["Imagen_Etiqueta", "Solo dependencias triviales: todos sus atributos forman la clave."],
  ["Estrategias_Chunking", "estrategia_chunking → descripcion, chunk_size_tokens, overlap_tokens, max_oraciones, overlap_oraciones, umbral_similitud, herramienta"],
  ["Experimentos", "id_experimento → nombre, descripcion, top_k_texto, top_k_imagen, modelo_embedding, modelo_llm, temperatura, max_tokens, prompt_plantilla, fecha · nombre → id_experimento"],
  ["Preguntas", "id_pregunta → texto_pregunta, ground_truth, idioma, tipo_documento_objetivo · texto_pregunta → id_pregunta"],
  ["Consultas", "id_consulta → id_usuario, fecha, texto_pregunta, id_pregunta, id_experimento, estrategia_chunking, respuesta_generada, tiempo_respuesta_ms · (id_experimento, id_pregunta, estrategia_chunking) → id_consulta"],
  ["Resultados", "id_resultado → id_consulta, id_embedding_texto, id_img, posicion, score_similitud · (id_consulta, id_embedding_texto) → id_resultado · (id_consulta, id_img) → id_resultado"],
  ["Evaluaciones", "id_eval → id_consulta, faithfulness, answer_relevancy, context_recall, context_precision, answer_correctness, modelo_eval, fecha · id_consulta → id_eval"],
  ["Embeddings_Texto", "id_embedding → id_doc, estrategia_chunking, chunk_id, chunk_texto, vector_embedding, modelo · (id_doc, estrategia_chunking, modelo, chunk_id) → id_embedding"],
  ["Embeddings_Imagen", "id_embedding → id_img, tipo_vector, vector_embedding, modelo, peso_imagen · (id_img, tipo_vector, modelo) → id_embedding"],
  ["QueryEmbeddings", "id_qemb → id_consulta, vector_embedding, modelo_texto, vector_clip, modelo_clip · id_consulta → id_qemb"],
];

const VENTA = `BEGIN;
  INSERT INTO Pedidos (id_cliente, direccion_envio) VALUES (7, 'Cra 23 # 45-10')
    RETURNING id_pedido;                                        -- supongamos 151
  INSERT INTO Detalle_Pedido (id_pedido, id_coleccionable, cantidad, precio_unitario)
    VALUES (151, 12, 1, 350000) RETURNING id_detalle;           -- supongamos 402
  INSERT INTO Movimientos_Inventario (id_coleccionable, tipo, cantidad, id_detalle)
    VALUES (12, 'salida', -1, 402);         -- el trigger rechaza si no hay stock
  INSERT INTO Pagos (id_pedido, monto, metodo, estado) VALUES (151, 350000, 'pse', 'aprobado');
  UPDATE Pedidos SET estado = 'pagado' WHERE id_pedido = 151;
COMMIT;                                     -- si algo falla, no queda nada a medias`;

const sec3 = [
  H1("3. Diseño lógico en 3FN"),
  H2("3.1 Esquema relacional"),
  P("Una fila por tabla. La PK va en su columna; cada FK indica la tabla que referencia y (NULL) cuando es opcional. Los nombres coinciden con schema.sql."),
  tabla(["Tabla", "PK", "FK (→ tabla referenciada)", "Atributos", "Restricciones relevantes"], ESQUEMA, [14, 12, 24, 25, 25], ANCHO, 16),
  ESP(),
  H2("3.2 Justificación de la normalización"),
  P("**1FN.** Todos los atributos son atómicos. El campo etiquetas de la plantilla de partida era multivaluado; se resolvió con Etiquetas e Imagen_Etiqueta. Las líneas de un pedido no se guardan como lista dentro de Pedidos, sino en Detalle_Pedido."),
  P("**2FN.** Las tablas con clave compuesta son Imagen_Etiqueta (sin atributos no clave) y las claves candidatas compuestas de Detalle_Pedido, Consultas, Resultados y Embeddings_Texto. En todas, los atributos no clave dependen de la clave completa: por ejemplo, la cantidad depende de la línea y no solo del pedido o solo del producto."),
  P("**3FN.** No hay dependencias transitivas. La tabla siguiente lista las dependencias funcionales no triviales de cada tabla: en todas, cada determinante es una clave candidata, de modo que el esquema cumple 3FN y también FNBC."),
  tabla(["Tabla", "Dependencias funcionales (determinante → atributos)"], DEPENDENCIAS, [22, 78], ANCHO, 16),
  ESP(),
  P("Decisiones que evitan dependencias transitivas o datos derivados:"),
  B("**Stock:** no se guarda en Coleccionables; se calcula como la suma de movimientos (vista v_stock_coleccionables). El total del pedido tampoco se guarda: se calcula de sus líneas (v_total_pedidos)."),
  B("**Texto de la consulta:** en una consulta experimental, id_consulta → id_pregunta → texto sería transitiva si el texto se repitiera en Consultas. Por eso texto_pregunta y id_pregunta son excluyentes (CHECK) y la vista v_consultas entrega el texto efectivo."),
  B("**Reseñas:** el cliente y el producto no se repiten en Resenas: salen de Detalle_Pedido → Pedidos. La fecha de la reseña es la del documento."),
  B("**Precio de la línea y dirección del envío:** no son redundantes. precio_unitario es el precio de esa venta (el del catálogo cambia) y direccion_envio es la de ese pedido (el cliente puede enviar a otra dirección)."),
  B("**Nombre de categoría y país de editorial:** dependen de su propia clave, por eso están en Categorias y Editoriales y no en Coleccionables."),
  H2("3.3 Decisiones de diseño"),
  B("**Resultados apunta al chunk, no al documento.** id_embedding_texto identifica el fragmento exacto, y por él se llega al documento y a la estrategia. La posición guarda el puesto en el ranking, lo que permite calcular context precision y comparar estrategias."),
  B("**Estrategia, pregunta y experimento en Consultas.** Cada consulta experimental tiene su estrategia y su pregunta, y UNIQUE (id_experimento, id_pregunta, estrategia_chunking) garantiza que cada pregunta se ejecute una vez por estrategia. Se agrega id_experimento a la unicidad para poder repetir el experimento (por ejemplo, con otro LLM) sin borrar la corrida anterior."),
  B("**Preguntas con ground truth en la base.** El conjunto de evaluación vive en la tabla Preguntas; así context_recall y answer_correctness se calculan contra datos de la propia base, y la vista v_metricas_por_estrategia responde RF-06 con una sola consulta."),
  B("**Evaluación: cero o una por consulta.** El enunciado asocia exactamente una evaluación de calidad a cada consulta. En el modelo, la participación de Consulta es parcial porque la consulta se registra primero y RAGAS la evalúa después de generar la respuesta; entre ambos momentos todavía no tiene evaluación. UNIQUE y NOT NULL sobre id_consulta garantizan que no haya más de una ni evaluaciones sueltas, y en el experimento se verifica con una consulta de control que las 72 tengan la suya antes de comparar estrategias."),
  B("**Estrategias_Chunking como catálogo.** La PK es el nombre de la estrategia, con los mismos valores de la plantilla (fixed-size, sentence-aware, semantic), y guarda los parámetros usados. Embeddings_Texto y Consultas la referencian con una FK."),
  B("**Experimentos guarda el protocolo constante:** k, modelo de embeddings, LLM, temperatura, máximo de tokens y plantilla del prompt."),
  B("**Imagen depende de Coleccionable, no de Documento.** La foto es del producto: borrar una reseña o una ficha ya no borra la foto ni su embedding."),
  B("**Cliente como subtipo de Usuario** (PK compartida). Las consultas y los movimientos los hace cualquier usuario; los pedidos, solo los clientes."),
  B("**Reglas que cruzan tablas con triggers:** (1) un cliente tiene rol cliente; (2) el stock nunca queda negativo y la salida corresponde al producto de la línea, con bloqueo de fila; (3) solo reseña quien recibió el producto y el documento es del mismo producto; (4) los chunks de una consulta son de su estrategia; (5) context_recall y answer_correctness solo en consultas con ground truth."),
  B("**Índices HNSW parciales por estrategia** en Embeddings_Texto: cada consulta experimental busca en una sola estrategia, y el índice parcial evita que el filtro reduzca los resultados del HNSW."),
  B("**Claves con GENERATED ALWAYS AS IDENTITY,** el estilo recomendado por PostgreSQL y documentado por Supabase."),
  P("Ejemplo de RF-09, una venta registrada como transacción atómica:"),
  ...codigo(VENTA),
];

// ---------- 4. Campos vectorizables ----------
const sec4 = [
  H1("4. Identificación de campos vectorizables"),
  tabla(["Campo origen", "Tabla origen", "Modalidad", "Modelo de embedding", "Dim.", "Tabla destino", "Justificación"], [
    ["contenido_texto (por chunk)", "Documentos", "Texto", "intfloat/multilingual-e5-small (prefijo \"passage: \")", "384", "Embeddings_Texto (vector_embedding)", "Contenido principal del RAG. Se vectoriza por chunk para recuperar fragmentos específicos. Modelo multilingüe porque el corpus es bilingüe."],
    ["titulo", "Documentos", "Texto", "multilingual-e5-small", "384", "Embeddings_Texto (dentro del primer chunk)", "No se vectoriza aparte: se antepone al texto antes de dividirlo, así queda en el primer chunk de cada estrategia."],
    ["texto_pregunta", "Consultas / Preguntas", "Texto", "multilingual-e5-small (prefijo \"query: \")", "384", "QueryEmbeddings (vector_embedding)", "Se compara con los chunks en la búsqueda texto-texto (RF-02)."],
    ["Archivo de imagen (píxeles)", "Imagenes", "Imagen", "clip-ViT-B-32, codificador de imagen", "512", "Embeddings_Imagen (tipo_vector = imagen)", "Captura el contenido visual. Se carga el archivo con PIL; no se vectoriza la ruta."],
    ["descripcion + etiquetas", "Imagenes, Etiquetas", "Texto", "clip-ViT-B-32-multilingual-v1, codificador de texto", "512", "Embeddings_Imagen (tipo_vector = metadatos)", "Enriquece la imagen con sus metadatos en el mismo espacio de CLIP."],
    ["Vector combinado", "Embeddings_Imagen", "Imagen + texto", "Combinación de los dos anteriores", "512", "Embeddings_Imagen (tipo_vector = combinado, peso_imagen = 0.7)", "normalizar(0.7 · v_imagen + 0.3 · v_metadatos). En la Entrega 2 se compara la recuperación con imagen sola y con el vector combinado."],
    ["texto_pregunta (texto→imagen)", "Consultas / Preguntas", "Texto", "clip-ViT-B-32-multilingual-v1, codificador de texto", "512", "QueryEmbeddings (vector_clip)", "Compara la pregunta, en español o inglés, con los vectores de imagen (RF-03)."],
  ], [14, 11, 8, 18, 5, 17, 27], ANCHO, 16),
  ESP(),
  P("**Embedding de imagen:** se calcula sobre el contenido visual del archivo, cargado con PIL y procesado por CLIP. Vectorizar la cadena ruta_archivo no es un embedding de imagen."),
  P("**Búsqueda texto→imagen:** la consulta se codifica con el codificador de texto de CLIP (512 dimensiones) y no con el modelo de texto (384). Los codificadores de texto e imagen de CLIP producen vectores en el mismo espacio, así que la comparación tiene sentido. clip-ViT-B-32-multilingual-v1 es un codificador de texto entrenado para quedar alineado con clip-ViT-B-32 en más de 50 idiomas; por eso una pregunta en español se compara bien con las imágenes."),
  P("**Corpus bilingüe:** all-MiniLM-L6-v2 se entrenó solo en inglés. Se reemplaza por multilingual-e5-small, que también produce 384 dimensiones (el esquema no cambia), admite hasta 512 tokens (los chunks de 256 caben sin truncarse) y requiere los prefijos \"query: \" para la pregunta y \"passage: \" para los chunks."),
  P("**Vector combinado:** el UNIQUE (id_img, tipo_vector, modelo) permite guardar, para cada imagen y modelo, el vector de píxeles, el de metadatos y el combinado como filas distintas. El peso usado se guarda en peso_imagen, y un CHECK exige el peso solo en el combinado."),
  P("**Métrica de distancia:** coseno, porque CLIP y e5 se comparan por dirección y no por magnitud. En pgvector corresponde al operador <=> y a la clase vector_cosine_ops de los índices HNSW."),
];

// ---------- 5. Esquema SQL ----------
const sec5 = [
  H1("5. Esquema SQL (tablas relacionales y vectoriales)"),
  P(`Archivo en el repositorio: **sql/schema.sql** (${REPO}/blob/main/sql/schema.sql). Crea la extensión, las 23 tablas, los 5 triggers, los índices, las 5 vistas, activa RLS y carga los catálogos fijos (estrategias y categorías).`),
  P("**Re-ejecutable:** usa CREATE TABLE/INDEX IF NOT EXISTS, CREATE OR REPLACE para funciones, triggers y vistas, y ON CONFLICT DO NOTHING para los catálogos. Se ejecutó dos veces seguidas sobre una base vacía sin errores. La sección 0 del script, comentada, borra todo cuando se necesita recrear las tablas."),
  P("**Verificado:** sql/pruebas_integridad.sql ejecuta 13 pruebas que intentan violar cada regla (empleado como cliente, reseña sin entrega, venta sin stock, estrategias mezcladas en un ranking, recall sin ground truth, entre otras). Las 13 fueron rechazadas como se esperaba. El script corre dentro de una transacción y termina en ROLLBACK."),
  P("Tablas con soporte vectorial (fragmento de schema.sql, copiado del archivo):"),
  ...codigo(fragmentoVectorial),
  ...codigo(fragmentoIndices),
  P("Supabase instala pgvector en el esquema extensions; por eso el tipo se escribe extensions.vector(n) en lugar de VECTOR(n) como en la plantilla. El tipo y el comportamiento son los mismos."),
];

// ---------- 6. Entorno ----------
const sec6 = [
  H1("6. Entorno ejecutable"),
  tabla(["Elemento", "Valor"], [
    ["Opción", "Supabase + Colab"],
    ["Versión de PostgreSQL", "PostgreSQL 17.12 (Supabase)"],
    ["Versión de pgvector", "pgvector 0.8.2 (Supabase)"],
    ["Lenguaje y librerías de conexión", "Python 3 · psycopg 3 (conexión) · sentence-transformers (embeddings) · langchain-text-splitters y nltk (chunking) · ragas (evaluación)"],
    ["Archivo de arranque", "sql/schema.sql (creación del esquema) · sql/pruebas_integridad.sql (verificación)"],
    ["Notebook de Colab", "notebooks/E1_entorno_supabase.ipynb: se conecta con la cadena guardada en Secretos de Colab, ejecuta schema.sql, imprime las versiones y la lista de tablas, corre las pruebas y verifica las dimensiones de los modelos (384 y 512)"],
    ["Verificación local", "Docker con pgvector/pgvector:pg17 (PostgreSQL 17.11, pgvector 0.8.7): esquema creado dos veces y 13 de 13 pruebas superadas"],
    ["Requisito", "PostgreSQL 15 o superior (las vistas usan security_invoker)"],
  ], [30, 70], ANCHO, 19),
];

// ---------- 7. Plan de experimento ----------
const PROMPT = `Eres el asistente de una tienda de coleccionables. Responde la pregunta usando
únicamente el contexto. Si el contexto no contiene la respuesta, di que no tienes esa
información. Responde en el idioma de la pregunta.

Contexto:
{contexto}

Pregunta: {pregunta}`;

const sec7 = [
  H1("7. Plan de experimento de chunking"),
  P("En este curso se implementan y comparan las tres estrategias. Si modifican los parámetros sugeridos, justifiquen el cambio según su dominio."),
  H2("7.1 Estrategias y parámetros"),
  tabla(["Estrategia", "Parámetros sugeridos", "Parámetros del grupo", "Herramienta / librería", "Por qué podría funcionar en su dominio"], [
    ["Fixed-size", "chunk_size = 256 tokens, overlap = 32", "Sin cambios: 256 tokens, overlap = 32", "langchain TokenTextSplitter.from_huggingface_tokenizer con el tokenizador de multilingual-e5-small", "Corte uniforme y predecible; es la línea base. Medir en tokens del propio modelo garantiza que 256 tokens sean exactamente lo que el modelo ve."],
    ["Sentence-aware", "máx. 5 oraciones, overlap = 1 oración", "Máx. 5 oraciones, overlap = 1 oración; tope de 256 tokens por chunk", "nltk sent_tokenize con el idioma del documento (spanish / english) + agrupación propia", "Las reseñas son narrativas: respetar las oraciones evita cortar una opinión a la mitad. El tope de 256 tokens iguala el tamaño máximo con fixed-size."],
    ["Semantic", "umbral coseno entre 0.75 y 0.85", "0.80, con tope de 256 tokens por chunk", "Implementación propia: similitud coseno entre oraciones consecutivas con multilingual-e5-small", "Las guías largas (reglas, conservación) cambian de tema dentro del documento; cortar donde cae la similitud separa los temas en chunks coherentes."],
  ], [12, 15, 19, 24, 30], ANCHO, 17),
  P("Los parámetros quedan registrados en la tabla Estrategias_Chunking."),
  H2("7.2 Protocolo del experimento"),
  P("El protocolo se fija antes de ejecutar y se guarda como una fila de Experimentos, de modo que la estrategia de chunking sea lo único que cambia entre corridas:"),
  tabla(["Elemento", "Valor fijo"], [
    ["Preguntas", "24 preguntas con ground truth (el enunciado pide mínimo 10 consultas para el experimento y 20 pares para RAGAS): 8 sobre guías, 8 sobre reseñas, 4 sobre políticas y 4 sobre fichas; 14 en español y 10 en inglés."],
    ["Ejecuciones", "24 preguntas × 3 estrategias = 72 consultas experimentales, cada una con su evaluación."],
    ["Recuperación", "k = 5 chunks de texto de la estrategia en prueba (índice HNSW, distancia coseno) y 3 imágenes."],
    ["Modelo de embeddings", "intfloat/multilingual-e5-small, el mismo para chunks y preguntas."],
    ["LLM generador", "llama-3.1-8b-instant vía Groq API (nivel gratuito), temperatura 0, máximo 512 tokens de salida."],
    ["Prompt", "Plantilla única (abajo); el contexto son los 5 chunks en el orden del ranking."],
    ["Evaluación", "RAGAS: faithfulness, answer_relevancy y context_recall (más context_precision como métrica extra), con llama-3.3-70b-versatile vía Groq como evaluador. Las imágenes se muestran al usuario, pero no entran al contexto evaluado, para aislar el efecto del chunking."],
    ["Registro y análisis", "Consultas, Resultados (con posición), Evaluaciones y QueryEmbeddings; comparación con las vistas v_metricas_por_estrategia y v_metricas_por_estrategia_y_tipo."],
  ], [22, 78], ANCHO, 18),
  ESP(),
  P("Plantilla del prompt:"),
  ...codigo(PROMPT),
  H2("7.3 Corpus y diferencias esperables entre estrategias"),
  B("**Fichas (40, de 80 a 200 palabras):** la mayoría cabe en un solo chunk de 256 tokens, así que fixed-size y sentence-aware producirán casi el mismo resultado. Se usan como grupo de control, y por eso solo 4 de las 24 preguntas apuntan a fichas."),
  B("**Reseñas (120, de 150 a 400 palabras):** se pasó de 15 a 120 reseñas y se alargaron para que la mayoría supere 5 oraciones y 256 tokens. Así las tres estrategias cortan en lugares distintos y sentence-aware puede mostrar diferencias medibles."),
  B("**Guías (12, de 600 a 1500 palabras):** varios temas por documento; aquí se espera la mayor diferencia a favor de semantic."),
  B("Los resultados se reportan en total y por tipo de documento, para no ocultar las diferencias de reseñas y guías con el empate esperado en fichas."),
  H2("7.4 Hipótesis"),
  P("Esperamos que semantic obtenga el mejor context recall en las guías, porque sus temas están bien separados, y que sentence-aware funcione mejor en las reseñas, porque sus textos son narrativos. Fixed-size queda como línea base. En las fichas no esperamos diferencias."),
  H2("7.5 Calibración del umbral semántico"),
  P("Los modelos e5 tienden a dar similitudes altas entre oraciones del mismo idioma. Antes del experimento se hace una prueba piloto con 3 guías: si con 0.80 no se producen cortes en los cambios de tema, el umbral se ajusta dentro del rango 0.75–0.85, se actualiza en Estrategias_Chunking y se reporta. Una vez iniciado el experimento, el umbral no cambia."),
];

// ---------- Anexo: correcciones ----------
const anexo = [
  H1("Anexo A. Ajustes realizados según la revisión de la Entrega 1"),
  tabla(["Observación de la revisión", "Ajuste realizado", "Dónde"], [
    ["No hay componente transaccional; el stock es un número suelto.", "Se agregan Cliente, Pedido, Detalle_Pedido, Pago y Movimiento_Inventario. El stock se calcula a partir de los movimientos y un trigger impide vender sin existencias.", "1.1, 1.3 (RF-09 a RF-12), 2, 3, schema.sql"],
    ["Las reseñas no tienen autor (correo del 26 de noviembre).", "Nueva entidad Reseña ligada a la línea de pedido: de ahí salen el cliente y el producto. Un trigger exige pedido entregado y mismo producto; una reseña por compra.", "1.5, 2.3, 3.3"],
    ["El ERD tiene 10 entidades (mínimo 12) y no muestra la zona vectorial.", "23 entidades y 28 relaciones dibujadas, incluida la zona vectorial, con atributos y llaves.", "2.1, figuras 1 a 3"],
    ["Etiquetas ambiguas en el ERD (\"tiene exactamente una\", \"recupera\").", "Cada relación tiene una etiqueta única sobre su propia línea, con lectura definida en 2.3.", "2.1, 2.3"],
    ["Imagen depende de Documento (error semántico).", "Imagen depende de Coleccionable (1:N); borrar un documento ya no borra fotos.", "2.3, 3.1"],
    ["Faltan las dependencias funcionales por tabla.", "Tabla de dependencias funcionales de las 23 tablas; el esquema cumple 3FN y FNBC.", "3.2"],
    ["Consultas sin estrategia y sin ground truth: no se puede responder RF-06 ni calcular context recall.", "Tabla Preguntas (texto, ground_truth); Consultas con estrategia_chunking, id_pregunta e id_experimento; UNIQUE (id_experimento, id_pregunta, estrategia_chunking); vistas de métricas por estrategia.", "3.1, 3.3, schema.sql"],
    ["Resultados apunta a Documentos y no al chunk.", "Resultados referencia Embeddings_Texto (id_embedding_texto) con posición; un trigger impide mezclar estrategias.", "3.1, 3.3"],
    ["No se define dónde va el vector combinado de imagen.", "Embeddings_Imagen con tipo_vector (imagen, metadatos, combinado) y peso_imagen; fórmula explícita.", "4"],
    ["all-MiniLM-L6-v2 es monolingüe y el corpus es bilingüe.", "multilingual-e5-small (384) para texto y CLIP multilingüe para texto→imagen.", "4, 7.1"],
    ["El script no coincide con el documento (nombres de estrategia, chunk_texto) y no es re-ejecutable.", "Valores de la plantilla (fixed-size, sentence-aware, semantic), columna chunk_texto, script re-ejecutable; el fragmento de la sección 5 se copia del archivo.", "5, schema.sql"],
    ["Versiones de PostgreSQL y pgvector y notebook pendientes.", "Notebook de Colab en el repositorio y versiones reportadas.", "6"],
    ["Falta el protocolo del experimento.", "Número de preguntas, k, LLM, prompt, temperatura y evaluador fijos, guardados en Experimentos.", "7.2"],
    ["Fichas en un solo chunk; 15 reseñas son pocas.", "Fichas como grupo de control; 120 reseñas más largas; resultados por tipo de documento.", "7.3"],
  ], [32, 50, 18], ANCHO, 17),
];

// =====================================================================
const estilos = {
  default: { document: { run: { font: FUENTE, size: 21 } } },
  paragraphStyles: [
    { id: "Heading1", name: "Heading 1", basedOn: "Normal", next: "Normal", quickFormat: true,
      run: { font: FUENTE_TIT, size: 26, bold: true }, paragraph: { spacing: { before: 320, after: 140 }, keepNext: true, outlineLevel: 0 } },
    { id: "Heading2", name: "Heading 2", basedOn: "Normal", next: "Normal", quickFormat: true,
      run: { font: FUENTE_TIT, size: 23, bold: true }, paragraph: { spacing: { before: 220, after: 100 }, keepNext: true, indent: { left: 284 }, outlineLevel: 1 } },
    { id: "Heading3", name: "Heading 3", basedOn: "Normal", next: "Normal", quickFormat: true,
      run: { font: FUENTE_TIT, size: 21, bold: true }, paragraph: { spacing: { before: 160, after: 80 }, keepNext: true, outlineLevel: 2 } },
  ],
};
const numeracion = { config: [{ reference: "vinetas", levels: [{ level: 0, format: LevelFormat.BULLET, text: "•", alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 567, hanging: 284 } } } }] }] };
const pie = new Footer({ children: [new Paragraph({ alignment: AlignmentType.RIGHT, children: [new TextRun({ children: [PageNumber.CURRENT], size: 16, color: "808080" })] })] });

const vertical = { page: { size: { width: 11906, height: 16838 }, margin: MARGEN } };
const horizontal = { page: { size: { width: 11906, height: 16838, orientation: PageOrientation.LANDSCAPE }, margin: MARGEN } };

const doc = new Document({
  creator: "José Miguel Correa Gutiérrez y Valery Restrepo",
  title: "E1 Tienda de coleccionables: sistema híbrido relacional-vectorial para RAG",
  styles: estilos, numbering: numeracion,
  sections: [
    { properties: vertical, footers: { default: pie }, children: [...portada, ...sec1, ...sec2] },
    { properties: horizontal, footers: { default: pie }, children: [...fig1] },
    { properties: vertical, footers: { default: pie }, children: [...fig2] },
    { properties: horizontal, footers: { default: pie }, children: [...fig3] },
    { properties: vertical, footers: { default: pie }, children: [...sec2b, ...sec3, ...sec4, ...sec5, ...sec6, ...sec7, ...anexo] },
  ],
});

Packer.toBuffer(doc).then((buf) => { fs.writeFileSync(SALIDA, buf); console.log("Escrito", SALIDA); });
