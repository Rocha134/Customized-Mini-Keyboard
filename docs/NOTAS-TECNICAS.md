# Notas técnicas y pruebas pendientes

## Estado (resumen)

| Parte | Estado |
|---|---|
| Keymap y teclas/perilla en macOS | ✅ Probado |
| Persistencia tras reconectar (macOS) | ✅ Probado |
| Claude Desktop en Mac | 🟡 Probado en vivo por el autor (perilla, POWER, diálogo de cambio de modelo) |
| Codex en Mac | 🔴 No probado en vivo |
| **Windows (controlador y programación del teclado)** | 🔴 **No probado.** Primera validación pendiente: seguir `AGENTS.md` |
| **Linux (GNOME)** | 🧪 Probado de punta a punta en un GNOME Shell aislado con una ventana de prueba. 🔴 Sin probar con Claude real |

## Hardware: hechos comprobados (5 dic 2026, en este Mac)

- **Identificación:** USB `VID 0x1189 / PID 0x8890`, sin nombre de producto. Expone 3 interfaces HID: dos de teclado (usage 1:6) y una de ratón (1:2).
- **Programación:** el dispositivo pertenece a la familia `ch57x-2` de [ch57x-keyboard-tool](https://github.com/kriomant/ch57x-keyboard-tool) (v1.7.0, licencia MIT). Los binarios oficiales para macOS y Windows están en `hardware/bin/`, con sus SHA-256.
- **Keymap:** `hardware/keymap.yaml` se validó y **se escribió en el dispositivo** (`upload`, exit 0). Solo se escribe el mapeo de teclas guardado en el teclado; no es un flash de firmware.
- **Configuración original:** la herramienta no puede leer el keymap original del dispositivo. Para restaurarlo, usa el software del fabricante ("Mini Keyboard", enlace en el manual) o graba otro YAML.

| Tecla | Envía |
|---|---|
| 1 FAST | F13 |
| 2 BALANCED | F14 |
| 3 POWER | F15 |
| 4 NEW CHAT | F16 |
| 5 STOP | F17 |
| 6 REVIEW | F18 |
| Perilla ⟲ | F19 |
| Perilla ⟳ | F20 |
| Pulsar perilla | **Insert** |

La pulsación usa **Insert** (macOS la ve como la tecla `help`). No se usa F21 porque macOS no tiene código de tecla para ella. Tampoco sirve Shift+F20: el teclado envía la tecla *antes* que el modificador, así que macOS recibía un F20 normal, es decir, otro giro. Ese mismo mapeo está grabado en las 3 capas del teclado.

## PENDIENTE: pruebas físicas que tienes que hacer tú

### H02: teclas y perilla — ✅ VERIFICADO (5 dic 2026, macOS)

Resultado: F13…F18 en el orden de la tabla, F19/F20 un evento por clic de giro, pulsación = Insert. Para repetir la prueba:

En este Mac, desde la carpeta del proyecto:

```bash
swift hardware/hid-test-macos.swift 60
```

Pulsa las 6 teclas en orden, gira la perilla a cada lado y púlsala. Deberías ver F13…F20 en el orden de la tabla, y Insert al pulsar la perilla.

Si no aparece nada, dale a la Terminal el permiso **Monitorización de entrada** (Ajustes → Privacidad y seguridad) y repite la prueba. En mi intento no llegó ningún evento: o no se pulsaron teclas o faltaba ese permiso.

- **Si las teclas salen en otro orden:** reordena `hardware/keymap.yaml` y ejecuta `bash hardware/program-macos.sh`.
- **Si la perilla va al revés:** intercambia `ccw` y `cw`.

### H03: persistencia

Desconecta el teclado, vuelve a conectarlo y repite la prueba H02. Después conéctalo al PC con Windows y prueba que las teclas siguen enviando lo mismo.

### W01 / A01–A03: Windows con Claude Desktop — 🔴 NO PROBADO

Nada de esta ruta se ha ejecutado en Windows. Trátala como primera prueba real: cada paso
se confirma con lo que se ve en pantalla y los fallos se anotan en `docs/compatibility.md`.

1. Instala con `install-windows.ps1`.
2. En Claude, pulsa Ctrl+Shift+I, cuenta en qué posición está cada modelo y ajusta `[profiles]` en el config.
3. Prueba los perfiles, la perilla y NEW CHAT / STOP / REVIEW.

### M01 / E01–E03: Mac con Codex

1. Instala Codex (ChatGPT.app) y `install-macos.sh`.
2. Comprueba el bundle ID con `osascript -e 'id of app "ChatGPT"'`. Si no es `com.openai.codex`, ponlo en `bundleIDs`.
3. Con Codex delante, pulsa **Cmd+Alt+Ctrl+D**. Se abre la consola con los botones y los menús que ve el controlador.
4. Con esos nombres reales, rellena `profiles.*.match` y `levels`.

## Decisiones técnicas

- **Windows** usa solo los **atajos oficiales** de Claude Desktop ([docs](https://code.claude.com/docs/en/desktop)):
  - Ctrl+N: nueva sesión.
  - Esc: detener.
  - Ctrl+Shift+I: menú de modelo.
  - Ctrl+Shift+E: menú de esfuerzo.
  - Teclas 1–9: elegir en el menú.

  Para la perilla, el **menú nativo de esfuerzo funciona como previsualización**: muestra el valor real, cada giro mueve una posición y al pulsar se aplica. Es la intención de diseño; **sin probar en Windows**. Por seguridad, la pulsación no envía Enter hasta poner `enterConfirms=1` tras comprobar que el menú se abre (si no se abriera, Enter mandaría el borrador). No uso UI Automation: no podía probarlo sin Windows, y añadía una dependencia frágil.
- **Mac** usa Hammerspoon y la API de Accesibilidad:
  - Lee el nivel actual en el botón del selector.
  - La perilla solo mueve un *candidato*; al pulsar, abre el selector (⌃⇧M), pulsa la opción y vuelve a leer para verificar.
  - Si no puede leer el nivel, abre el selector nativo y te pide que elijas a mano.
- **Seguridad:**
  - Las teclas solo están activas si la app objetivo es la ventana activa. Antes de cada envío se comprueba que el foco no ha cambiado.
  - REVIEW nunca envía. En Mac, si el cuadro ya tiene texto, no hace nada.

## Verificado en vivo con Claude Desktop para Mac (5 dic 2026)

- Menú de modelo (⌘⇧I): las opciones son AXMenuItem (`Opus 5.5`, `Sonnet 5.5`, `Haiku 5.5`, …). El botón del selector se llama `Model: Opus 5.5 High`.
- Menú de esfuerzo (⌘⇧E): `Low`, `Medium Recommended`, `High`, `Extra`, `Max …`.
- **AXPress no selecciona en los menús de Electron.** Lo que funciona es poner el foco en la opción y pulsar Return, y así lo hace el controlador.
- **Perilla:** previsualiza, aplica y verifica (Medium → High → Medium probado en vivo).
- **POWER:** elige y verifica el modelo.
- **Cambiar de modelo a mitad de sesión** abre el diálogo "Switch model?". El controlador no confirma nunca por su cuenta: avisa, y una pulsación de la perilla confirma.
- **Vista dividida (dos sesiones en una ventana):** si el foco no está en el cuadro de mensaje, la lectura puede tomar el selector de la otra sesión. Haz clic en el cuadro de mensaje antes de usar la perilla.

## Linux (GNOME): cómo funciona

En Wayland un programa normal no puede saber qué ventana está delante ni escribir en ella. Por eso hay
tres piezas:

- **Listener** (`linux/aicp`, Python sin dependencias de terceros, servicio `systemctl --user`):
  - lee el miniteclado directamente por evdev (`/dev/input/event*` con USB 1189:8890) y lo **toma en
    exclusiva** (EVIOCGRAB). Sus teclas no llegan al escritorio. Esto importa en GNOME: F13 es
    `XF86Tools` (abre Ajustes), F14–F18 son `XF86Launch5–9` y **F20 es `XF86AudioMicMute`**: la perilla
    silenciaría el micrófono. De paso resuelve el problema de no saber de qué teclado viene F13;
  - aplica las mismas acciones y reglas que Windows (atajos oficiales; `enter_confirms` apagado; REVIEW
    pega al final y no envía);
  - publica un servicio D-Bus (`io.github.rocha134.AIControllerPro`) para la app de configuración:
    pulsaciones en vivo, estado y recarga.
- **Extensión de GNOME Shell** (`linux/gnome-extension`, GNOME 45–50):
  - dice qué ventana tiene el teclado y escribe combinaciones con un teclado virtual de Clutter;
  - solo escribe, y solo usa el portapapeles, si la ventana es de una app de `[app] ids`. Lee ese valor
    del archivo de configuración en cada llamada, así que otra app no puede pedirle que escriba en la
    terminal;
  - rechaza el envío si la ventana cambió desde que empezó la acción, o si el modo Actividades u otra capa
    de GNOME tiene el teclado (si no, las teclas acabarían en el buscador).
- **App de configuración** (GTK 4 + libadwaita): dibuja el teclado como en la mesa (perilla arriba, 3×2),
  edita `~/.config/ai-controller-pro/config.ini` y recarga el listener al guardar.

**Perilla:** el teclado envía cada clic de giro como F19/F20 (pulsar y soltar con 8 ms de diferencia) y
nunca envía dos clics a menos de ~56 ms. Si se gira más rápido, el propio teclado se salta clics; en el
PC no se pierde ninguno. En *Ajustes → Sensibilidad de la perilla* se elige cuántos clics hacen un
paso (`[knob] clicks_per_step`), y se puede hacer que un clic «rápido» cuente por varios pasos
(`fast_ms`: umbral en ms, 0 = apagado; `fast_steps`). Para medir la rapidez se usa la hora que el
kernel pone a cada evento, no la hora a la que el listener lo procesa: tras abrir el menú, el listener
espera `menu_wait` y los clics que llegan mientras tanto se procesan juntos.

**Permisos:** la regla udev (`linux/70-ai-controller-pro.rules`) usa `uaccess`. Da acceso solo al usuario
sentado delante y solo a ese teclado, tanto para leer sus teclas como para grabarle el keymap. No hace
falta añadir el usuario al grupo `input`, que permitiría leer todos los teclados.

**Posiciones:** el listener reconoce cada tecla por el código que envía, no por su sitio. Los códigos por
defecto son los de `hardware/keymap.yaml`, y la app supone que el teclado está con la perilla arriba (el
keymap girado 90° a la izquierda). Si una tecla se ilumina en otro sitio, «Detectar» lo corrige. Esto
también sirve con un teclado de fábrica sin programar: se puede asignar cualquier código, incluso la
rueda del ratón si la perilla viene configurada así.

## Limitaciones conocidas: lee esto

1. **Windows, pestaña Chat:** los atajos documentados son los de la pestaña **Code**. En el chat normal, Ctrl+Shift+I/E pueden no existir. Lo probable es que funcionen NEW CHAT (Ctrl+N) y STOP (Esc), pero los perfiles y la perilla podrían no hacer nada. Sin probar.
2. **Windows:**
   - **STOP** envía Esc sin poder saber si hay una generación activa. Esc no hace daño cuando no la hay.
   - **REVIEW** no puede leer el borrador: va al final del texto (Ctrl+End) y pega ahí. No reemplaza nada ni envía.
   - **Perfiles:** la confirmación es visual (el aviso dice "comprueba en pantalla").
3. **Mac / Codex:**
   - No probado en vivo: en este Mac solo hay Claude.app.
   - Los nombres de modelo por defecto (Luna, Terra, Sol) salen de la documentación y **seguramente haya que ajustarlos**.
   - Solo verificado con un mock (`tests/test_hs_mock.lua`).
4. **Mac / Claude Desktop (preset `claude-desktop`):** verificado en vivo solo para la perilla, POWER y el diálogo de cambio de modelo. NEW CHAT, STOP y REVIEW no se han probado en vivo.
5. **F13–F20 e Insert** también los oye cualquier otro teclado que los envíe. El listener no distingue de qué dispositivo vienen. Es raro, porque los teclados normales no tienen esas teclas. El listener no distingue de qué dispositivo vienen.
6. **Linux:**
   - Solo GNOME (Wayland). Otros escritorios (KDE, Sway…) no tienen la extensión.
   - **Sin probar con Claude Desktop real.** Que Ctrl+Shift+I / Ctrl+Shift+E abran los menús de modelo y
     esfuerzo en la versión de Linux está por comprobar; en apps GTK, Ctrl+Shift+I abre el inspector.
   - Tras instalar hay que cerrar sesión una vez para que GNOME cargue la extensión.
   - La extensión expone en el bus de sesión un método que escribe teclas. Cualquier proceso de tu usuario
     puede llamarlo, pero solo escribe en las apps de `[app] ids` y solo mientras están delante.
   - Ningún aviso verifica el resultado (como en Windows): comprueba en pantalla.
