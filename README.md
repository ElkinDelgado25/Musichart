<p align="center">
  <img src="Musichart/Assets.xcassets/AppIcon.appiconset/light.png" width="92" alt="Icono de Musichart">
</p>

<h1 align="center">Musichart</h1>

<p align="center">Una biblioteca de música local para iPhone, con playlists propias, portadas y exportación MP3.</p>
<p align="center"><strong>iOS 26.1+ · SwiftUI · Reproducción sin conexión</strong></p>

<p align="center">
  <a href="#biblioteca-y-reproductor">Biblioteca y reproductor</a> ·
  <a href="#compilar-en-iphone">Compilar en iPhone</a> ·
  <a href="#pruebas">Pruebas</a>
</p>

<p align="center">
  <img src="docs/images/musichart-ios-preview.png" width="980" alt="Vista de diseño de Musichart con las pantallas Inicio, Playlist y Reproductor">
</p>
<p align="center"><sub>Vista de diseño de Inicio, Playlist y Reproductor.</sub></p>

## Biblioteca y reproductor

| Función | Qué puedes hacer |
| --- | --- |
| Biblioteca | Importa audio desde Archivos y organiza tu colección en playlists editables. |
| Reproductor | Escucha archivos guardados, explora la cola y usa reproducción aleatoria, repetición y AirPlay. |
| Portadas | El reproductor muestra la portada incorporada en cada archivo cuando está disponible. |
| Playlists | Abre enlaces de YouTube y YouTube Music, selecciona pistas y consulta el avance de la cola. |
| MP3 | Guarda las nuevas descargas como MP3 con título, artista, álbum y portada. |

Las canciones quedan en **Archivos → En mi iPhone → Musichart** o en la carpeta que elijas. Usa tus propios archivos o contenido cuya descarga esté autorizada.

## Compilar en iPhone

Necesitas un iPhone con **iOS 26.1 o posterior** y un equipo de firma de desarrollo de Apple.

### macOS con Xcode

1. Abre `Musichart.xcodeproj` en Xcode 26.1 o posterior.
2. Selecciona tu equipo en **Signing & Capabilities**.
3. Elige tu iPhone como destino y ejecuta la app.

### Windows con WSL

Configura `xtool` y el SDK de Darwin en Ubuntu. Conecta el iPhone a WSL por USB. [Instalación oficial de xtool](https://xtool.sh/documentation/xtool/installation-linux/)

Desde la raíz del repositorio, ejecuta:

```sh
test -f Config/Info.xtool.plist || cp Config/Info.xtool.example.plist Config/Info.xtool.plist
MUSICHART_IOS_BUILD=1 xtool dev run --usb
```

El archivo `Config/Info.xtool.plist` es local. Para las tareas de descarga prolongadas en segundo plano, configura `BGTaskSchedulerPermittedIdentifiers` con el identificador de la app firmada seguido de `.descarga.*`.

## Pruebas

Desde la raíz del repositorio, ejecuta:

```sh
swift test
```

Las pruebas del núcleo cubren enlaces y listas con respuestas simuladas, orden de reproducción, integridad de los tramos de audio y metadatos ID3. Se ejecutan también en Linux.

## Estructura

- [`Musichart/Views`](Musichart/Views) contiene la interfaz SwiftUI para inicio, biblioteca, playlists y reproductor.
- [`Musichart/Services`](Musichart/Services) gestiona bibliotecas, reproducción local, archivos y codificación MP3.
- [`Musichart/Core`](Musichart/Core) reúne las reglas que prueban los casos de [`Tests`](Tests).

El proyecto usa [YouTubeKit](https://github.com/alexeichhorn/YouTubeKit) para las fuentes compatibles y [LAME](https://github.com/Phisto/swift-lame) para codificar MP3.
