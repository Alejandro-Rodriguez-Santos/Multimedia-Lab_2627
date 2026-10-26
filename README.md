# Karaoke LAN — Multimedia Lab 2026/27

Primera fase del proyecto de la UCLM ESI Ciudad Real: streaming de audio entre
dos PC de la misma red. Quickshell solo presenta la interfaz; un motor Python
controla mpv por IPC. El servidor entrega archivos por HTTP con soporte de rangos.

## Requisitos

- **Servidor:** Python 3.10 o superior. No necesita CasaOS ni Docker.
- **Cliente Linux:** Python 3.10 o superior, mpv y Quickshell con Qt Quick Controls.
  FFmpeg y ffprobe para la ficha estática, las carátulas y la forma de onda.
  Para el espectro: servidor PulseAudio o PipeWire-Pulse y los comandos `pactl`
  y `parec` (en Arch, paquete `libpulse`; en Debian/Ubuntu, `pulseaudio-utils`).
- Ambos equipos deben poder comunicarse por la LAN.

No hay dependencias de pip. Ejecuta los comandos desde la raíz del repositorio.

## 1. PC servidor

Copia las bases instrumentales a `media/` (también se admiten subcarpetas).
Formatos de catálogo: MP3, M4A, Opus, Ogg, WAV, FLAC, MP4, WebM y MKV;
su reproducción depende de los códecs disponibles en mpv. De los vídeos se
reproduce solo el sonido (deben incluir una pista de audio). No se incluyen canciones con derechos.

```bash
python3 server.py
```

También puedes servir otra carpeta o puerto:

```bash
python3 server.py --media /ruta/a/canciones --port 8080
```

Consulta la IP LAN del servidor con `hostname -I`. Permite TCP 8080 en su
cortafuegos si es necesario. No abras puertos en el router. La red de invitados
puede impedir la comunicación entre PCs.

El servidor escucha en todas las interfaces y no tiene autenticación: úsalo en
una LAN de confianza y sirve exclusivamente una carpeta destinada a canciones.
`http://IP-DEL-SERVIDOR:8080/catalog.json` devuelve el catálogo automáticamente.

### Preparar audio comprimido (opcional)

Con FFmpeg instalado, convierte una base antes de servirla:

```bash
ffmpeg -i instrumental.wav -vn -c:a libmp3lame -b:a 192k media/instrumental.mp3
```

No hay transcodificación en directo. A 192 kbit/s el audio consume aproximadamente
24 kB/s. No uses gzip sobre los archivos de audio ya comprimidos.

## 2. PC cliente

```bash
quickshell -p client
```

Introduce `http://IP-DEL-SERVIDOR:8080`, pulsa **[ conectar ]** y selecciona
una canción. La búsqueda de la parte superior filtra la biblioteca; también puedes
ir a la canción anterior o siguiente del catálogo, pausar, cambiar el volumen y
buscar en la pista.
En la barra superior, **A−** y **A+** cambian el tamaño de toda la interfaz
(letra, iconos y controles) entre el 80 % y el 130 %. Pulsa el porcentaje para
volver al 100 %. El ajuste dura hasta que cierres el cliente; no se guarda.
Las vistas de Inicio y Ecualizador se pueden desplazar cuando el zoom deja
menos espacio vertical.
Para probar todo en un único equipo, usa `http://127.0.0.1:8080`.

Quickshell inicia `client/engine.py`; este inicia una instancia de mpv sin interfaz
ni configuración de usuario. El motor recibe órdenes JSON por stdin y emite eventos
JSON por stdout. Los diagnósticos van a stderr. Al cerrar el cliente, el cierre
de stdin hace que el motor termine su reproductor.

## Reproducción y búfer

### Música de YouTube

Selecciona **YouTube**, escribe en el buscador superior y pulsa **Intro** o
**Buscar**. Los resultados incluyen título, canal y duración. Selecciona una
pista para preparar su audio; **Cancelar** interrumpe la búsqueda o preparación.
Seleccionar **LAN** vuelve al catálogo local y cancela la operación pendiente.
El cliente requiere `yt-dlp` en PATH (además de FFmpeg y mpv). No requiere
instalar ni ejecutar ytsurf.

La extracción de resultados adapta código de `Stan-breaks/ytsurf`; consulta
`third_party/ytsurf/NOTICE.md` y su licencia GPL-3.0. Si esa extracción falla,
se intenta la búsqueda mediante yt-dlp. YouTube puede bloquear peticiones o
cambiar su API: los fallos se muestran junto al buscador.

El audio se descarga antes de reproducirse, dentro de la carpeta temporal del
motor, y se borra al cerrar normalmente. Se admiten vídeos de menos de 30 minutos
y hasta 200 MB, no emisiones en directo. La preparación puede tardar; los
controles siguen disponibles. Se reproduce con el mismo mpv y monitor aislado:
pausa, búsqueda, volumen, FFT, análisis completo y EQ siguen funcionando.
Anterior/siguiente recorren el catálogo LAN; para YouTube selecciona otro
resultado. No se descargan miniaturas externas; la carátula depende del archivo.

mpv solicita el audio por HTTP y mantiene una caché anticipada de hasta 20 segundos
(límite de 16 MiB). Esto no obliga a esperar 20 segundos antes de empezar.
El servidor admite rangos de bytes individuales para buscar sin descargar toda
la pista. La interfaz muestra el búfer disponible y usa la posición real de mpv.

Si se agota la caché, mpv puede esperar a la red; un fallo definitivo se muestra
como error. No se implementa reintento automático: recupera la conexión y vuelve
a seleccionar la canción. Usa preferentemente Ethernet para el servidor.

## Espectro, análisis y ecualización

La interfaz de Quickshell adopta un aspecto TUI inspirado en Omarchy/Tokyo Night:
paneles rectos, tipografía monoespaciada, acentos azules, biblioteca lateral,
carátula y barra de reproducción fija. Los colores se definen en los QML del
proyecto; no se modifica el tema del escritorio ni se requiere tener Omarchy.
Las portadas se extraen de las imágenes incrustadas en el archivo. Para vídeos sin
carátula se utiliza un fotograma; si no hay imagen, aparece un diseño de disco.
Título, artista y álbum se leen de las etiquetas, cuando existen. No se consultan
servicios externos para buscar imágenes ni se inventan metadatos.

En **Análisis del audio** hay dos secciones:

- **Ficha de la canción (estática):** formato, duración, frecuencia de muestreo,
  canales, bitrate de audio si el contenedor lo informa, tamaño del archivo,
  forma de onda completa, RMS global, pico de muestras y factor de cresta.
  No cambia al pausar, buscar, mover el volumen o ecualizar.
- **En directo:** espectro y medidas de lo que está sonando ahora.

La inspección estática se ejecuta en segundo plano con FFmpeg al elegir una canción.
Lee el audio completo desde el servidor (tráfico adicional al de reproducción),
informa del progreso y cancela la lectura anterior al cambiar de pista. No bloquea
los controles. Las imágenes temporales se eliminan al cerrar el motor.
La envolvente de picos se resume en hasta 240 puntos y se puede pulsar para buscar.
RMS/pico/cresta se calculan sobre la decodificación estéreo a 48 kHz en coma flotante,
antes del EQ y del volumen; no son LUFS ni true peak. Un bitrate desconocido se
muestra como no disponible, no se sustituye por el bitrate total del vídeo.

- **Inicio:** lista de canciones con búsqueda y selección directa. El desplegable «Análisis en directo» muestra el espectro, los niveles y la forma de onda navegable de la canción actual sin cambiar de pantalla.
- **Análisis del audio:** espectro animado con 64 bandas logarítmicas de 20 Hz a 20 kHz.
- **Análisis del audio:** energía relativa de graves (20–250 Hz), medios
  (250 Hz–4 kHz) y agudos (4–20 kHz), nivel RMS, pico de muestras y frecuencia
  dominante. Esta última no equivale a detección de notas para el karaoke.
- **Ecualizador:** seis filtros de campana de una octava, ±12 dB, presets
  Plano/Graves/Voz/Brillante. Se aplica en mpv con FFmpeg/lavfi. Un preamplificador
  reduce el nivel por la suma de realces positivos para dejar margen; por eso
  algunos presets suenan más bajos. No es normalización de sonoridad.

El motor crea una salida virtual **temporal y exclusiva de esta instancia**,
envía allí mpv y la conecta a la salida predeterminada que había al arrancar.
Captura su monitor, no el micrófono ni la mezcla de otras aplicaciones.
No cambia la salida predeterminada del sistema. Al cambiar de auriculares/salida,
reinicia el cliente. Los módulos se descargan al cerrar normalmente o por SIGTERM.

La FFT estéreo usa ventana Hann de 4096 muestras a 48 kHz (~12 actualizaciones/s)
sin dependencias de NumPy. Se combinan las potencias de ambos canales para no
cancelar señales en contrafase. Las barras muestran magnitud normalizada entre
−72 y 0 dB; a bajas frecuencias varias barras comparten bins de la FFT. El análisis
es posterior al EQ y volumen de mpv, anterior al volumen del dispositivo físico.
Los porcentajes de graves, medios y agudos son la proporción de potencia de la FFT
en cada rango respecto a la suma de esos tres rangos; no identifican instrumentos
ni expresan el volumen absoluto. La interfaz muestra «—» si no hay una lectura
reciente (pausa, espera de búfer o captura no disponible), en lugar de reutilizar
el último valor.
El monitor y el loopback añaden algo de latencia: no es una medición de laboratorio
ni una calibración de sincronización para el futuro karaoke.

Si no está disponible la captura, aparece un aviso y se conserva la reproducción
normal y el ecualizador. No se generan animaciones falsas. Los ajustes del EQ
se mantienen entre canciones durante la sesión, pero no se guardan al salir.

## Comprobación

```bash
python3 -m unittest discover -s tests -v
```

Las pruebas verifican catálogo, rangos HTTP y reproducción real con mpv en salida
silenciosa. La prueba de reproducción se omite si mpv no está instalado.
También comprueban el análisis con tonos conocidos, silencio y estéreo en contrafase.
Para verificar la captura real con PipeWire/PulseAudio y mpv, sin emitir sonido
por los altavoces:

```bash
KARAOKE_TEST_PULSE=1 python3 -m unittest discover -s tests -v
```

En dos equipos, comprueba también arranque, pausa, saltos y reproducción continua.
Prueba una interrupción de red más larga que el búfer y observa el estado y los
errores. La calidad de una LAN real no puede verificarse con pruebas de localhost.

## Alcance actual

Implementado: servidor LAN, catálogo automático, streaming, búfer, controles,
espectro real, análisis de bandas y EQ de seis bandas en una ventana independiente
Quickshell. No modifica archivos de configuración del escritorio.

Pendiente: captura del micrófono, detector de afinación, melodías de referencia,
letras sincronizadas, calibración de latencia y puntuación. Esas funciones se
añadirán al motor local; la voz no necesita viajar al servidor.
