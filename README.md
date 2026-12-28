# macOS Music para KDE Plasma (Liquid Glass) — bifurcación en español

Widget de «ahora suena» para KDE Plasma 6 con estética Liquid Glass estilo macOS/iOS:
carátula adaptable, controles de reproducción, color muestreado del álbum, logos
oficiales del artista y **letras sincronizadas palabra por palabra** (karaoke) con
barras de voz para duetos.

> Esta es una **bifurcación no oficial** del proyecto
> [liquidglass-kde-widgets](https://github.com/jaxparrow07/liquidglass-kde-widgets),
> mantenida para la comunidad hispanohablante. La documentación y los ajustes del
> widget están en español.

## Características

- **Material Liquid Glass auténtico**: refracción y blur del fondo de escritorio,
  con tinte que se muestrea de la carátula y hace crossfade entre canciones.
  Modos Glass y sólido, oscuro y claro.
- **Layouts adaptativos**: cuadrado, panorámico (2:1), alto-ancho, compacto de panel
  y barra. Carátulas cuadradas, horizontales o verticales sin recortar.
- **Letras sincronizadas** con karaoke palabra por palabra, vista de lectura con
  scroll, indicadores de interludios y créditos al final de la canción.
- **Barras de voz laterales** para canciones con dos vocalistas/personajes:
  cada voz tiene su línea junto a su letra; los coros conjuntos encienden ambas.
- **Logos oficiales del artista** en vez del nombre cuando están disponibles
  (ver «API key de Fanart.tv» más abajo), con foto circular del artista
  servida por Deezer (sin clave).
- Botón de letras configurable: óvalo con texto o círculo solo con icono,
  con aro de cristal tintado al presionar.
- **Botón «seguir leyendo»**: al scrollear lejos de la línea activa aparece
  una flecha junto al botón de letras; al dejar de scrollear 3,5 s, el
  widget retoma el seguimiento solo.
- Pestaña de configuración **«Animación e interfaz»** (puente y grosor de
  barras de voz, aro del botón) y botón **«Usar config del autor»** en
  *Más y soporte* para aplicar los ajustes afinados del autor — los mismos
  que vienen por defecto en instalaciones nuevas.
- Interfaz traducida al español (y a otros idiomas).

## Requisitos

- **KDE Plasma 6.x** con Qt 6 (Wayland o X11).
- Ninguna dependencia extra para instalar el `.plasmoid`: los shaders (`.qsb`) y las
  traducciones ya vienen compilados dentro del paquete.

## Instalación

### Opción A: descargar el `.plasmoid` (recomendada)

1. Ve a la pestaña [Releases](https://github.com/douklas9-dev/liquidglass-music-widget/releases)
   y descarga el archivo `music-1.5.plasmoid` de la última versión.
2. Instálalo de cualquiera de estas dos formas:
   - **Desde el escritorio:** clic derecho en el escritorio → *Entrar en modo
     edición* → *Añadir widget* → *Obtener widgets* → *Instalar desde archivo
     local… (Install from local file)* y elige el `.plasmoid` descargado.
   - **Desde la terminal:**
     ```bash
     kpackagetool6 --type=Plasma/Applet -i music-1.5.plasmoid
     ```
3. Añade el widget «macOS Music» al escritorio o al panel como cualquier widget.

Para **actualizar** a una versión nueva, descarga el `.plasmoid` nuevo y usa
`kpackagetool6 --type=Plasma/Applet -u music-1.5.plasmoid` (o repite la
instalación desde archivo local, que lo actualiza). Si el widget no refresca,
reinicia plasmashell:

```bash
systemctl --user restart plasma-plasmashell.service
```

> En algunos sistemas la unidad de plasmashell se llama distinto; si el comando
> anterior no funciona, simplemente cierra y vuelve a iniciar sesión.

### Opción B: instalar desde el código

La **raíz de este repositorio es el paquete del widget** (`metadata.json` +
`contents/`), todo autocontenido (los componentes compartidos y shaders van
incluidos como archivos reales, sin enlaces a otros proyectos):

```bash
git clone https://github.com/douklas9-dev/liquidglass-music-widget.git
cd liquidglass-music-widget
kpackagetool6 --type=Plasma/Applet -i .
```

Para actualizar con `git pull` + `kpackagetool6 --type=Plasma/Applet -u .`,
o reinstala con la opción A.

## API key de Fanart.tv (logos de artista en HD)

El widget puede reemplazar el nombre del artista por su **logo oficial** (HD
ClearLogo). El orden de búsqueda por defecto es:

1. **Apple Music** (logos editoriales, **sin clave**).
2. **Fanart.tv** (logos HD) — **requiere tu API key personal**.
3. **TheAudioDB** (respaldo, **sin clave**) si los anteriores no tienen logo.

El orden Apple/Fanart es configurable en la pestaña **APIs**. MusicBrainz
solo se usa para identificar al artista cuando se consulta Fanart.tv, y la
**foto circular** del artista se sirve desde **Deezer** (sin clave).

Sin clave de Fanart.tv el widget funciona igual: Apple Music y TheAudioDB
cubren la mayoría de artistas. Con clave, Fanart.tv aporta los logos HD
oficiales cuando existen.

### Cómo obtener tu clave (gratis)

1. Crea una cuenta gratuita en [fanart.tv](https://fanart.tv/register/) e inicia sesión.
2. Entra a [fanart.tv/get-an-api-key](https://fanart.tv/get-an-api-key/)
   y copia tu **API key personal**.

### Cómo conectarla en el widget

1. Clic derecho sobre el widget → **Configurar widget…**
2. Ve a la pestaña **APIs**.
3. En la sección de logos del artista:
   - Activa **«Reemplazar el nombre del artista por el logo oficial cuando esté
     disponible»**.
   - Pega tu clave en el campo **«Fanart.tv API key:»** (el campo es tipo
     contraseña: no se muestra en texto plano).
4. Pulsa **Aceptar/Aplicar**.

Si tras conectar la clave un artista sigue sin logo:

- Pulsa el botón **«Limpiar caché de logos»** en la misma sección y cambia de pista.
- Algunos artistas simplemente no tienen logo en Fanart.tv: en ese caso se usa
  TheAudioDB o el nombre en texto.
- Fanart.tv puede limitar las peticiones si se abusa; el widget cachea los logos
  en tu equipo, así que no vuelven a pedirse.

### Seguridad de tu clave

- Tu clave se guarda **localmente** en la configuración de Plasma de tu usuario
  (archivo de configuración del plasmoid). No se sube a ningún servidor de este
  proyecto.
- **No la compartas ni la subas a GitHub** (ni en issues, ni en capturas).
- Si alguna vez se filtra, genera una nueva en
  [fanart.tv/get-an-api-key](https://fanart.tv/get-an-api-key/) y pégala en el widget.

## Letras, proveedores y privacidad

Las letras se descargan de los proveedores que actives en la pestaña **APIs**
de la configuración (lrc.red, Better Lyrics, Lastwave y LRCLIB están disponibles;
vienen activados por defecto). La primera vez que abres la vista de letras —y en
cada cambio de pista— se envían el título, artista, álbum y duración de la pista
a esos servicios para buscar la letra; como toda petición web, también ven tu
dirección IP. Los logos consultan Apple Music/iTunes, Fanart.tv, TheAudioDB
y MusicBrainz cuando la opción de logos está activada, y la foto del artista
consulta Deezer.

Las letras pueden estar protegidas por derechos de autor: este widget es para
uso personal.

## Problemas frecuentes

- **El widget no cambia tras instalar/actualizar:** reinicia plasmashell
  (`systemctl --user restart plasma-plasmashell.service`) o vuelve a iniciar sesión.
- **No salen las letras:** abre la vista de letras una vez (botón de letra arriba
  a la derecha) para que se descarguen, y revisa que en la pestaña **APIs** haya
  al menos un proveedor activado.
- **Un logo no aparece:** puede no existir en Fanart.tv/TheAudioDB para ese
  artista; limpia la caché de logos y prueba con otra pista.

## Licencia y créditos

Bifurcación de
[liquidglass-kde-widgets](https://github.com/jaxparrow07/liquidglass-kde-widgets)
de Jack Faith (jaxparrow07), distribuida bajo la **GNU GPL v3** (ver
[`LICENSE`](LICENSE)). El motor de glass/shaders y el widget original son obra
de ese proyecto; esta bifurcación añade traducción al español, correcciones de
letras/barras de voz y ajustes de experiencia para la comunidad hispanohablante.

Las carátulas, logos y letras que muestra el widget pertenecen a sus respectivos
autores y se usan solo para reproducir localmente lo que estás escuchando.
