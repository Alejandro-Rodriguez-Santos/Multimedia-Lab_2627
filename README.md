# Reproductor de audio en LAN

Proyecto del **Laboratorio de Multimedia · UCLM, ESI de Ciudad Real · Curso 2026/27**.

Permite escuchar desde un equipo Linux las canciones guardadas en otro ordenador de la misma red local. Incluye biblioteca con búsqueda, controles de reproducción, carátulas, metadatos, análisis de audio y ecualizador. También permite buscar y preparar audio de YouTube de forma opcional.

**Autores:** Alejandro Rodríguez Santos e Iván Jesús Mora García.

Este README se centra en **instalar, arrancar y utilizar la aplicación**.

## Contenido

- [Cómo funciona, en pocas palabras](#cómo-funciona-en-pocas-palabras)
- [Requisitos e instalación](#requisitos-e-instalación)
- [Arranque paso a paso: un solo ordenador](#arranque-paso-a-paso-un-solo-ordenador)
- [Arranque en dos ordenadores de la misma red](#arranque-en-dos-ordenadores-de-la-misma-red)
- [Uso básico](#uso-básico)
- [YouTube opcional](#youtube-opcional)
- [Cómo cerrar la aplicación](#cómo-cerrar-la-aplicación)
- [Problemas habituales](#problemas-habituales)
- [Pruebas](#pruebas)
- [Estructura del proyecto](#estructura-del-proyecto)

## Cómo funciona, en pocas palabras

Hay dos partes que se arrancan por separado:

| Parte | Qué hace | Cómo se inicia |
| --- | --- | --- |
| **Servidor** | Comparte por HTTP las canciones de una carpeta. | `python3 server.py` |
| **Cliente** | Abre la ventana donde eliges y escuchas las canciones. | `quickshell -p client` |

Puedes ejecutar ambas en el mismo ordenador para probar, o poner el servidor en el equipo que almacena la música y el cliente en otro.

**No tienes que abrir mpv ni ejecutar `client/engine.py` a mano.** Quickshell arranca el motor Python y este controla mpv automáticamente. El servidor no abre ninguna ventana: que la terminal se quede esperando es normal.

Para escuchar la biblioteca LAN no necesitas Internet, cuentas, Docker ni CasaOS. Omarchy tampoco es un requisito; el estilo visual está incluido en el proyecto.

## Requisitos e instalación

Primero, clona o descomprime el proyecto. **Todos los comandos siguientes se ejecutan desde la carpeta raíz del proyecto**, donde están `server.py`, `README.md` y `client/`. Abre una terminal en esa carpeta.

### Equipo servidor

Solo necesita **Python 3.10 o superior** y permiso de lectura sobre la carpeta de canciones.

### Equipo cliente

Necesita **Linux con sesión gráfica** y estas herramientas:

| Dependencia | Para qué sirve |
| --- | --- |
| Python 3.10 o superior | Ejecutar el motor del cliente. |
| Quickshell y Qt Quick Controls | Mostrar la interfaz gráfica. |
| mpv | Reproducir el audio. |
| FFmpeg y ffprobe | Obtener metadatos, portadas y análisis completo. |
| PulseAudio o PipeWire con compatibilidad Pulse | Capturar el audio del reproductor para el análisis en directo. |
| `pactl` y `parec` | Crear y leer el monitor de audio. |
| yt-dlp, opcional | Preparar audio de YouTube. |

**No hay paquetes de pip que instalar ni hace falta crear un entorno virtual.**

En **Arch Linux / Omarchy**, puedes instalar las herramientas con:

```bash
sudo pacman -S --needed python mpv quickshell qt6-declarative ffmpeg libpulse
```

Para YouTube, además:

```bash
sudo pacman -S --needed yt-dlp
```

En **Debian / Ubuntu**, las herramientas habituales se instalan con:

```bash
sudo apt update
sudo apt install python3 mpv ffmpeg pulseaudio-utils
```

Instala también **Quickshell con los módulos Qt Quick Controls de Qt 6** siguiendo las [instrucciones de Quickshell](https://quickshell.org/docs/guide/install-setup/); su disponibilidad depende de la distribución y versión. Para YouTube necesitarás además una versión actualizada de yt-dlp.

Los paquetes `libpulse` y `pulseaudio-utils` aportan utilidades, pero **no sustituyen a un servidor de audio en funcionamiento**. Usa el PulseAudio o PipeWire-Pulse de tu escritorio.

Comprueba las dependencias del cliente:

```bash
python3 --version
command -v mpv quickshell ffmpeg ffprobe pactl parec
pactl info
```

El primer comando debe indicar Python 3.10 o superior. `command -v` debe mostrar una ruta para cada herramienta; si falta alguna, instálala. `pactl info` debe poder conectar con el servidor de audio de tu sesión.

## Arranque paso a paso: un solo ordenador

Es la forma más sencilla de empezar. Necesitas **dos terminales**, ambas abiertas en la raíz del proyecto.

### 1. Añade canciones

Copia archivos de audio propios o con permiso de uso a la carpeta `media/`. Si no existe, créala:

```bash
mkdir -p media
```

Puedes organizar las canciones en subcarpetas. El catálogo reconoce **MP3, M4A, Opus, Ogg, WAV, FLAC, MP4, WebM y MKV**. La reproducción depende de que mpv admita el códec; los archivos de vídeo deben tener audio y se reproduce **solo su sonido**, no el vídeo.

### 2. Arranca el servidor en la primera terminal

Para una prueba accesible únicamente desde tu ordenador:

```bash
python3 server.py --host 127.0.0.1
```

Verás un mensaje similar a `Sirviendo .../media en el puerto 8080`. **Deja esta terminal abierta**: el servidor debe seguir funcionando mientras escuchas.

Puedes comprobarlo abriendo en el navegador:

```text
http://127.0.0.1:8080/catalog.json
```

Debe aparecer un JSON con la lista de pistas. Si aparece `{"tracks": []}`, el servidor funciona, pero no ha encontrado archivos compatibles en la carpeta servida. Abrir únicamente `/` puede devolver un error: no hay página web ni listado de directorios.

### 3. Arranca el cliente en la segunda terminal

```bash
quickshell -p client
```

Este comando abre la ventana del reproductor. Ejecútalo como tu usuario habitual, **sin `sudo`**, desde la sesión gráfica.

### 4. Conecta y reproduce

1. En el campo **HOST**, escribe `http://127.0.0.1:8080`.
2. Pulsa **[ conectar ]**.
3. Selecciona una canción de la biblioteca.
4. Comprueba que se escucha y prueba la pausa y el volumen de la barra inferior.

**La dirección de HOST no lleva `/catalog.json`**: esa ruta solo se utiliza para comprobar el servidor en el navegador.

## Arranque en dos ordenadores de la misma red

### 1. En el ordenador que tiene las canciones

Desde la raíz del proyecto, ejecuta:

```bash
python3 server.py
```

Por defecto comparte `media/` en el puerto **8080** y escucha en todas las interfaces (`0.0.0.0`). A diferencia del arranque local anterior, esto permite conexiones desde otros equipos.

Para compartir otra carpeta o cambiar el puerto:

```bash
python3 server.py --media "/ruta/a/mis canciones" --port 8081
```

Este comando es una alternativa al anterior, no un segundo servidor obligatorio. Pon entre comillas las rutas que contengan espacios. Puedes consultar todas las opciones con `python3 server.py --help`.

Consulta la IP del equipo servidor:

```bash
hostname -I
```

Utiliza su dirección de la red local; por ejemplo, `192.168.1.50`. Si aparecen varias, elige la de la interfaz conectada a la misma red que el cliente.

### 2. En el ordenador donde vas a escuchar

Con el código y las dependencias del cliente disponibles, ejecuta desde la raíz:

```bash
quickshell -p client
```

En **HOST**, introduce la IP del servidor, por ejemplo:

```text
http://192.168.1.50:8080
```

Pulsa **[ conectar ]** y elige una pista. Si cambiaste el puerto a `8081`, úsalo también en la dirección.

> **Importante:** `127.0.0.1` significa «este mismo ordenador». En una prueba con dos equipos, el cliente debe usar la IP LAN del **servidor**, no su propia IP, ni `127.0.0.1`, ni `0.0.0.0`.

Ambos equipos deben poder comunicarse. Si hay cortafuegos, permite el puerto TCP elegido desde la LAN. Las redes de invitados pueden impedir la comunicación entre dispositivos. No hace falta abrir puertos en el router.

### Seguridad

El servidor **no tiene autenticación ni TLS propio**. Utilízalo únicamente en una LAN de confianza y no lo expongas a Internet. Comparte una carpeta dedicada: aunque no se listen directorios, los archivos que contiene deben considerarse accesibles para quien pueda alcanzar el servicio. No sirvas tu carpeta personal ni documentos privados.

## Uso básico

### Biblioteca y reproducción

- **Conectar:** carga el catálogo. Vuelve a conectar para ver canciones añadidas o retiradas; no se actualiza automáticamente.
- **Buscar en LAN:** escribe en el buscador superior para filtrar títulos sin distinguir mayúsculas. Vacíalo para recuperar toda la lista.
- **Seleccionar:** pulsa una canción en la biblioteca lateral o en la lista central.
- **Controlar:** utiliza la barra inferior para pausar/reanudar, buscar una posición y regular **VOL** entre 0 y 100.
- **Anterior/siguiente:** recorren el catálogo LAN completo, aunque haya un filtro activo.
- **Fin de pista:** selecciona otra canción; no hay avance automático.

mpv recibe el audio por HTTP y usa una caché anticipada de hasta 20 segundos, con un límite de 16 MiB. **No hay que esperar obligatoriamente 20 segundos para empezar.** La interfaz muestra el búfer real disponible. Los saltos temporales aprovechan las peticiones de rangos del servidor.

### Análisis del audio

En **Inicio**, el desplegable **Análisis en directo** permite consultar el espectro y la forma de onda sin abandonar la biblioteca. La vista **02 análisis** reúne la ficha y las medidas:

| Información | Qué representa |
| --- | --- |
| **Ficha estática** | Metadatos, códec, muestreo, canales, bitrate y tamaño cuando están disponibles; forma de onda, RMS global, pico y factor de cresta. |
| **En directo** | Espectro de 64 bandas, proporciones de graves/medios/agudos, RMS, pico y frecuencia dominante del audio que está sonando. |

La ficha estática necesita leer y decodificar la pista completa en segundo plano, por lo que puede tardar y genera tráfico adicional. Espera al progreso del análisis. La forma de onda se puede pulsar para saltar a una posición.

**La ficha estática no cambia con el volumen o el EQ; las medidas en directo sí.** Estas últimas se toman después del volumen y del ecualizador de mpv, antes del volumen físico. En pausa, espera de búfer o ausencia de captura reciente se muestran como no disponibles.

La captura mide solo este reproductor: no graba el micrófono ni el audio de otras aplicaciones. Las portadas se extraen del archivo o de un fotograma; sin imagen aparece un disco de sustitución. No se consultan servicios externos de metadatos o portadas.

### Ecualizador y tamaño de interfaz

En **03 ecualizador**, ajusta las seis bandas de **60, 170, 350, 1000, 3500 y 10000 Hz**, entre **−12 y +12 dB**, o elige **Plano**, **Graves**, **Voz** o **Brillante**.

Los realces aplican una atenuación previa para reducir el riesgo de saturación; por eso un preset puede sonar más bajo. Elige **Plano** para quitar el ajuste.

Los botones **A−** y **A+** cambian la escala entre el 80 % y el 130 %. Pulsa el porcentaje para volver al 100 %. Inicio y Ecualizador permiten desplazamiento vertical. Tanto la escala como el EQ duran durante la sesión y se reinician al cerrar.

## YouTube opcional

No necesitas esta función para utilizar la biblioteca LAN. Requiere Internet, FFmpeg y `yt-dlp` disponible en el cliente:

```bash
command -v yt-dlp
```

1. Pulsa **YouTube**.
2. Escribe una consulta y pulsa **Intro** o **Buscar**.
3. Selecciona un resultado y espera a que se prepare el audio.
4. Usa **Cancelar** para interrumpir el trabajo, o **LAN** para volver al catálogo local y cancelar la operación pendiente.

El audio **se descarga antes de reproducirse** en una carpeta temporal del motor. Después utiliza los mismos controles, análisis y EQ. Para cambiar de pista de YouTube, selecciona otro resultado: anterior/siguiente pertenecen al catálogo LAN.

Se admiten vídeos de **menos de 30 minutos**, con un límite de tamaño de **200M** en la preparación; no se admiten directos. Los temporales se eliminan al cerrar normalmente. YouTube puede cambiar o bloquear peticiones, por lo que esta fuente puede fallar aunque la reproducción LAN funcione. Utiliza contenido para el que dispongas de permiso.

La búsqueda adapta código de **Stan-breaks/ytsurf**. No hace falta instalar ytsurf; la atribución y su licencia GPL-3.0 se conservan en [NOTICE.md](third_party/ytsurf/NOTICE.md) y [LICENSE](third_party/ytsurf/LICENSE).

## Cómo cerrar la aplicación

1. **Cierra la ventana del cliente.** El motor termina mpv, cancela tareas y libera los temporales y módulos de audio.
2. En la terminal del servidor, pulsa **Ctrl+C** para detenerlo.

Si cambias de auriculares o altavoces durante la sesión, reinicia el cliente: el monitor se conecta a la salida predeterminada que existía al arrancar. No cambia la salida predeterminada del sistema.

## Problemas habituales

| Problema | Qué comprobar |
| --- | --- |
| `command not found` | Falta la herramienta indicada o no está en `PATH`. Revisa las dependencias. |
| No encuentra `server.py` o `client/` | Abre la terminal en la raíz del proyecto. |
| «La carpeta de audio no existe» | Crea `media/` o revisa la ruta de `--media`. |
| `Address already in use` | El puerto ya está ocupado, quizá por otro servidor arrancado. Detén esa instancia o usa `--port 8081` y cambia HOST. |
| No conecta al servidor | Comprueba que sigue abierto, que HOST incluye `http://`, y que IP y puerto son correctos. Desde el cliente, abre `http://IP:PUERTO/catalog.json` en el navegador. |
| Funciona en local pero no desde otro PC | No arranques el servidor con `--host 127.0.0.1`; revisa cortafuegos y aislamiento de la red Wi-Fi. |
| Biblioteca vacía | Añade archivos compatibles a la carpeta servida y vuelve a conectar. |
| Quickshell no abre o informa de módulos Qt ausentes | Comprueba su instalación, Qt Quick Controls y que estás en una sesión gráfica. No uses `sudo`. |
| No se escucha | Revisa pausa, VOL, volumen y salida del sistema, y que el archivo contenga una pista de audio compatible. Si cambiaste de dispositivo, reinicia el cliente. |
| No hay espectro | Comprueba `pactl info`, `pactl` y `parec`. Necesitas PulseAudio o PipeWire-Pulse activo. Sin captura se conserva la reproducción normal y el EQ. |
| La forma de onda tarda o faltan datos | Comprueba FFmpeg/ffprobe y espera al análisis completo. Algunas etiquetas o datos técnicos pueden no existir. |
| Se interrumpe por un corte de red | La caché solo cubre cortes limitados. No hay reconexión automática: recupera la conexión y vuelve a seleccionar la pista. |
| Falla YouTube | Comprueba Internet y una versión actualizada de yt-dlp. Revisa duración, directos y restricciones del contenido. |

## Pruebas

Desde la raíz del proyecto:

```bash
python3 -m unittest discover -s tests -v
```

Las pruebas cubren catálogo, rangos HTTP, reproducción con mpv, análisis, metadatos, imágenes y búsqueda de YouTube con respuestas simuladas. La reproducción automatizada usa salida silenciosa; algunas pruebas se omiten si faltan herramientas.

La captura real requiere activación expresa y un servidor PulseAudio/PipeWire disponible:

```bash
MUSIC_LAN_TEST_PULSE=1 python3 -m unittest discover -s tests -v
```

La variable que utiliza el código es **`MUSIC_LAN_TEST_PULSE`**. No hace falta mantener un servidor manual abierto para ejecutar la batería.

Para comprobar el uso real entre dos equipos, prueba también conexión, reproducción continua, pausa, saltos y una interrupción de red. Las pruebas en localhost no verifican la calidad de tu LAN.

## Estructura del proyecto

| Ruta | Responsabilidad |
| --- | --- |
| `server.py` | Servidor HTTP, catálogo automático y rangos de bytes. |
| `media/` | Archivos locales que se quieren compartir. |
| `client/shell.qml` y componentes QML | Ventana, biblioteca, controles y visualizaciones. |
| `client/engine.py` | Coordinación del cliente y control de mpv mediante IPC. |
| `client/audio_analysis.py` | Monitor aislado, FFT y filtros del ecualizador. |
| `client/track_info.py` | Metadatos, carátulas y análisis completo con FFmpeg. |
| `client/youtube.py` | Búsqueda y preparación opcional con yt-dlp. |
| `tests/` | Pruebas automatizadas. |
| `third_party/ytsurf/` | Atribución y licencia del código adaptado. |

La interfaz y el motor se comunican mediante mensajes JSON por líneas. El motor reserva stdout para esos eventos y envía los diagnósticos a stderr.

### Alcance y limitaciones

Se distribuyen archivos de audio bajo demanda, sin transcodificación en directo, reproducción de vídeo ni sincronización entre clientes. No hay persistencia de ajustes, avance automático ni reconexión automática.

Si quieres preparar una copia comprimida antes de compartirla, puedes hacerlo opcionalmente con FFmpeg:

```bash
ffmpeg -i instrumental.wav -vn -c:a libmp3lame -b:a 192k media/instrumental.mp3
```

Esto **no forma parte del arranque obligatorio** ni modifica el archivo original.
