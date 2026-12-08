# Interfaz (Streamlit)

Tres pantallas: catálogo, asistente (RAG) y comparación de estrategias.

## Ejecutar en Windows (PowerShell, desde la raíz del repositorio)

```powershell
python -m venv $HOME\venv-tienda
& "$HOME\venv-tienda\Scripts\python.exe" -m pip install -r app\requirements.txt
Copy-Item .streamlit\secrets.toml.example .streamlit\secrets.toml
notepad .streamlit\secrets.toml
& "$HOME\venv-tienda\Scripts\streamlit.exe" run app\app.py
```

El entorno se crea en la carpeta del usuario porque una ruta de proyecto muy larga impide instalar PyTorch en Windows.

En `secrets.toml` van la cadena *Session pooler* de Supabase y la clave de Groq.
El archivo está en `.gitignore`: no se sube al repositorio.

La primera pregunta al asistente descarga los modelos de embeddings.
Cada pregunta queda guardada en las tablas Consultas, QueryEmbeddings y Resultados.
