# Guía para agentes — Karaoke LAN

## Qué es este proyecto

Cliente Linux de streaming de audio en LAN: `server.py` sirve el catálogo y los archivos de `media/` por HTTP con rangos; `client/shell.qml` es la ventana de Quickshell; `client/engine.py` arranca mpv, recibe órdenes JSON por stdin y envía eventos JSON por stdout. `client/track_info.py` extrae carátulas, metadatos y análisis estático con FFmpeg; `client/audio_analysis.py` captura el audio del reproductor para el espectro y aplica el ecualizador. Consulta `README.md` para requisitos y funcionamiento.

## Invariantes

- Conserva la separación entre interfaz QML y motor Python. No envíes diagnósticos por stdout del motor: está reservado para eventos JSON, una línea por mensaje.
- Mantén disponibles conexión al servidor, catálogo, filtro de búsqueda, selección y navegación anterior/siguiente por índice original del catálogo, pausa, búsqueda dentro de la pista, volumen, estados/errores, portada y metadatos, espectro, forma de onda, ficha y ecualizador de seis bandas con sus presets. Si cambias mensajes o acciones, actualiza ambos extremos.
- El servidor está pensado para una LAN de confianza; no publiques la biblioteca ni añadas servicios externos de imágenes o metadatos sin pedirlo.
- Las pistas de `media/` son datos locales de prueba: no las borres, modifiques ni incorpores a commits por accidente.
- El aspecto TUI inspirado en Omarchy/Tokyo Night se define en `client/shell.qml` y los componentes `client/*.qml`; no modifica `~/.config/omarchy/`. Usa tipografía monoespaciada, bordes discretos y colores coherentes, con contraste suficiente y sin reemplazar datos reales por valores simulados.
- `uiScale` en `client/shell.qml` escala un contenedor lógico de tamaño inverso al zoom para no redimensionar la ventana. Mantén accesibles biblioteca, reproductor y ecualizador entre el 80 % y el 130 %; no escales los datos de análisis.

## Comprobación

`client/youtube.py` adapta búsqueda de ytsurf (GPL-3.0, procedencia en
`third_party/ytsurf/`). El motor ejecuta búsqueda/preparación en procesos
cancelables; nunca bloquees stdin durante yt-dlp ni publiques resultados de
trabajos cancelados. Conserva la atribución y licencia. El audio preparado vive
en el directorio temporal del motor y pasa por el mismo mpv/inspector que LAN.

Desde la raíz, ejecuta `python3 -m unittest discover -s tests -v`. Para probar visualmente, inicia `python3 server.py` y luego `quickshell -p client`; conecta a `http://127.0.0.1:8080`. La prueba opcional de captura real requiere `KARAOKE_TEST_PULSE=1` y dispositivos PulseAudio/PipeWire disponibles. El arranque de Quickshell necesita un entorno gráfico o un backend Qt compatible.
