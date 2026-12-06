# 🎄 AI Controller Pro

Un miniteclado de 6 teclas y una perilla, ya programado, para controlar tu IA sin tocar el ratón:
cambiar de modelo, elegir cuánto razonar, abrir una conversación nueva, detener una respuesta o
preparar una revisión de código.

```
 ┌──────────┬──────────┬──────────┐
 │  FAST    │ BALANCED │  POWER   │    ⟲  menos razonamiento
 ├──────────┼──────────┼──────────┤   (●) pulsar = aplicar
 │ NEW CHAT │   STOP   │  REVIEW  │    ⟳  más razonamiento
 └──────────┴──────────┴──────────┘
```

## ⚠️ Estado de las pruebas (léelo primero)

No todo está probado. Esta tabla dice exactamente qué sí y qué no:

| Parte | Estado |
|---|---|
| Teclado: keymap grabado y teclas/perilla verificadas | ✅ Probado en macOS (6 teclas, giros y pulsación; se mantiene tras reconectar) |
| Claude Desktop en **Mac** (controlador de Hammerspoon) | 🟡 Probado en vivo por el autor: perilla (aplicar y verificar), POWER y el diálogo "Switch model?" |
| Codex en **Mac** | 🔴 No probado en vivo (solo con simulación). Los nombres de modelo hay que ajustarlos |
| **Windows** (AutoHotkey + Claude Desktop) | 🔴 **No probado.** Ni la instalación ni el controlador se han ejecutado en Windows |
| Programar el teclado desde **Windows** | 🔴 No probado (requiere UsbDk) |
| **Linux** (GNOME + Claude Desktop): listener, extensión de GNOME y app de configuración | 🧪 Probado de punta a punta en un GNOME Shell aislado con una ventana de prueba, **no con Claude real**. 🔴 Sin probar con Claude Desktop |
| Teclado en **Linux** | 🟡 Se detecta (1189:8890, 3 interfaces). Las teclas aún no se han probado en Linux |

**Windows y Linux son las partes que faltan por probar.** La primera vez que se use en Windows o
Linux, el asistente debe seguir [`AGENTS.md`](AGENTS.md) como una prueba: cada paso se confirma con lo que se ve en
pantalla, y cualquier fallo se documenta en [`docs/compatibility.md`](docs/compatibility.md). No
asumas que funciona.

Detalles, límites y lo que queda por verificar: [`docs/NOTAS-TECNICAS.md`](docs/NOTAS-TECNICAS.md).

## Elige tu app en Mac: Codex o Claude Desktop

El controlador de Mac sirve para las dos apps. Solo cambia la configuración que se instala:

| Quiero controlar… | Comando | Estado |
|---|---|---|
| **Codex** (predeterminado) | `bash install-macos.sh` | 🔴 Sin probar en vivo: hay que ajustar los nombres de modelo |
| **Claude Desktop** (pestaña Code) | `AICP_PRESET=claude-desktop bash install-macos.sh` | 🟡 Probado en vivo por el autor: perilla, POWER y el diálogo de cambio de modelo |

Si ya instalaste una de las dos y quieres pasar a la otra, vuelve a ejecutar el comando correspondiente.
El instalador **guarda una copia** de tu configuración anterior en
`~/.hammerspoon/ai_controller_config.lua.bak-<fecha>` antes de cambiarla. Nunca borra nada.

Con Claude el instalador usa los atajos oficiales de la pestaña Code: ⌘N (nueva sesión), ⌘⇧I (menú de
modelo) y ⌘⇧E (menú de esfuerzo). El nombre de la app (`com.anthropic.claudefordesktop`) se configura en
`bundleIDs`.

## Empezar: la forma fácil (con tu IA)

1. Clona el repo:

   ```bash
   git clone https://github.com/Rocha134/Customized-Mini-Keyboard.git
   ```

2. Ábrelo con **Claude** (pestaña Code) en Windows o Linux, o con **Codex** en Mac. Si tu Mac usa Claude
   Desktop, dile al asistente: *"Configura el controlador para Claude Desktop en Mac"*.
3. Escribe:

   > Configura este proyecto en mi computadora siguiendo AGENTS.md

El asistente comprueba el teclado, te pide permiso antes de instalar cada cosa, ajusta los nombres de
los modelos de tu cuenta y te guía en la prueba. Si algo falla en Windows, lo anota: es la parte
pendiente de validar.

## Instalación a mano

El teclado no necesita drivers. Solo conéctalo por USB-C.

### Mac

```bash
bash install-macos.sh
```

El instalador ofrece instalar **Hammerspoon** (gratis, vía Homebrew) y preguntar si arranca al iniciar sesión.

> ⚠️ **Permiso manual, una sola vez:** *Ajustes del Sistema → Privacidad y seguridad → Accesibilidad* →
> activa **Hammerspoon**. Después, icono del martillo 🔨 en la barra de menús → **Reload Config**.

Para Claude Desktop en Mac, ver [Elige tu app en Mac](#elige-tu-app-en-mac-codex-o-claude-desktop).

### Windows (sin probar)

```powershell
powershell -ExecutionPolicy Bypass -File .\install-windows.ps1
```

El instalador ofrece instalar **AutoHotkey v2** (gratis, vía winget). Esta ruta no se ha ejecutado en
Windows todavía.

### Linux (GNOME, sin probar con Claude real)

```bash
bash install-linux.sh
```

Funciona en **GNOME** (Wayland), que es el escritorio de Ubuntu. El instalador:

- copia el listener a `~/.local/share/ai-controller-pro` y lo arranca como servicio de usuario
  (`systemctl --user`), con inicio automático si quieres;
- instala una **extensión de GNOME** pequeña: en Wayland es la única forma de saber qué ventana está
  delante y de escribirle atajos. Solo escribe en las apps de tu configuración (Claude por defecto);
- pide tu contraseña de **sudo una sola vez** para una regla udev que deja a tu usuario leer el miniteclado
  (y solo ese teclado);
- añade la app **AI Controller Pro** a la lista de aplicaciones para configurarlo.

> ⚠️ **Una vez:** cierra sesión y vuelve a entrar después de instalar. GNOME solo carga extensiones
> nuevas al iniciar sesión.

El listener toma el miniteclado en exclusiva: sus teclas ya no llegan al escritorio. Así F13 no abre
Ajustes de GNOME ni la perilla silencia el micrófono, que es lo que hacen esas teclas en GNOME.

#### App de configuración

![App de configuración en Linux](docs/img/linux-config-app.png)

El teclado se ve como está en la mesa: perilla arriba y 3 filas de 2 teclas. Haz clic en una tecla o en la
perilla para elegir qué hace: cambiar de modelo, nueva conversación, detener, pegar un texto, un atajo
cualquiera o el nivel de esfuerzo. Al pulsar una tecla física se ilumina en la app. Si una tecla se
ilumina en otro sitio, usa **Detectar** y púlsala. **Guardar** aplica los cambios al momento.

En *Ajustes → Sensibilidad de la perilla* eliges cuántos clics hacen un paso del menú de esfuerzo. Si giras
rápido, el teclado se salta clics (no envía más de ~18 por segundo): activa «Compensar giros rápidos»
para que cada clic rápido cuente por varios pasos.

## Qué hace cada tecla

| Tecla | Qué hace |
|---|---|
| **FAST / BALANCED / POWER** | Cambia al modelo rápido, equilibrado o potente. **En Mac**, si la app pide confirmar el cambio, pulsa la perilla en unos segundos; si no, se cancela solo. En Windows confírmalo a mano. |
| **Perilla: girar** | Elige el nivel de razonamiento, de uno en uno y sin dar la vuelta. |
| **Perilla: pulsar** (tecla **Insert**) | Aplica el nivel elegido. Si no la pulsas en unos segundos, no cambia nada. |
| **NEW CHAT** | Abre una conversación nueva. |
| **STOP** | Detiene la respuesta en curso. |
| **REVIEW** | Escribe un prompt de revisión de código en el cuadro de mensaje. **No lo envía**: tú pulsas Enter. |

**En Mac**, el cambio de modelo, de nivel y STOP se verifican leyendo la app: el aviso dice ✓ o
**no se pudo verificar**. NEW CHAT y REVIEW solo confirman que se envió la tecla. **En Windows y Linux**
ningún aviso verifica nada: solo indica que se enviaron las teclas; comprueba el resultado en pantalla.
En Linux pulsar la perilla tampoco envía Enter hasta activarlo en la app (*Ajustes → Pulsar la perilla
envía Enter*). En Linux todo esto es lo predeterminado y cada tecla se puede cambiar en la app.
En Windows, pulsar la perilla no envía Enter hasta calibrarla (`enterConfirms=1`), para no mandar un
borrador por accidente.

## Personalizar

Los nombres de los modelos cambian con cada versión de las apps.

- **Mac:** edita `~/.hammerspoon/ai_controller_config.lua`. En `profiles` pon las palabras del modelo
  tal como aparecen en el menú, y en `levels` los niveles de razonamiento. Luego **Reload Config**.
  Para ver los nombres reales: abre el menú de modelos (Codex: ⌃⇧M · Claude: ⌘⇧I) y pulsa **Cmd+Alt+Ctrl+D**; los nombres quedan en `~/.hammerspoon/ai_controller_diag.txt`.
- **Linux:** abre la app **AI Controller Pro**. En *Teclas* eliges qué hace cada tecla (en «Cambiar de
  modelo», la posición del modelo en el menú de Ctrl+Shift+I); en *Ajustes*, los atajos y la perilla.
  También puedes editar `~/.config/ai-controller-pro/config.ini` y ejecutar
  `systemctl --user restart ai-controller-pro`.
- **Windows (sin probar):** clic derecho en el icono **H** de la bandeja → *Editar configuración*.
  En `[profiles]` pon en qué posición del menú de Claude (Ctrl+Shift+I) está cada modelo. Luego clic derecho en **H** → *Reload Script*.

## Si algo falla

| Problema | Solución |
|---|---|
| No pasa nada al pulsar | Comprueba que la app sea la ventana activa. En Mac, revisa el permiso de Accesibilidad. |
| "No encontré … en el menú de modelos" (Mac) | Ese modelo no aparece en tu cuenta o tiene otro nombre. Cambia `match` en la configuración. |
| Cambia al modelo equivocado (Windows) | Ajusta en `[profiles]` la posición del modelo en el menú de Ctrl+Shift+I. |
| La perilla no confirma | Haz clic en el cuadro de mensaje de la app y vuelve a pulsar. |
| Diagnóstico | Mac: **Cmd+Alt+Ctrl+D**. Windows: **Ctrl+Alt+Shift+D**. Linux: app **AI Controller Pro** → *Ajustes* (estado y «Ventana activa → Comprobar»), y `bash hardware/detect-linux.sh`. |
| Linux: la app dice «Falta la extensión de GNOME» | Cierra sesión y vuelve a entrar. Si sigue, `gnome-extensions enable ai-controller-pro@rocha134.github.io`. |
| Linux: «Sin permiso para leer el miniteclado» | Falta la regla udev: vuelve a ejecutar `bash install-linux.sh` y reconecta el teclado. |
| Linux: no pasa nada con Claude delante | En la app, *Ajustes → Ventana activa → Comprobar* y añade el identificador que salga. Registro: `journalctl --user -u ai-controller-pro -f`. |
| Desinstalar | `bash uninstall-macos.sh`, `bash uninstall-linux.sh` o `powershell -ExecutionPolicy Bypass -File .\uninstall-windows.ps1`. Solo borra lo de este proyecto. |

## Privacidad

Todo corre en tu computadora y no se envía nada a ningún servidor: sin telemetría, cuentas ni API keys.
Solo se guardan la configuración y, si ejecutas el diagnóstico, un archivo local con los nombres de
botones y menús de la app (no el contenido de tus conversaciones; revísalo antes de compartirlo).

En Linux el listener solo lee el miniteclado, nunca tu teclado normal. La extensión de GNOME solo mira
qué ventana está delante, y usa el portapapeles únicamente con Claude delante: para pegar el texto de
una tecla, y luego deja lo que tenías.

## Para desarrolladores

`bash tests/run-all.sh` ejecuta las pruebas automáticas (lógica de la perilla, reconocimiento de
texto, integración con un Hammerspoon simulado e instaladores; en Linux, el listener y su instalador).
En Linux, `AICP_E2E=1 bash tests/run-all.sh` añade una prueba de punta a punta en un GNOME Shell sin
pantalla y aislado de tu sesión. Estas pruebas **no** sustituyen a las
pruebas con la app real, que es lo que indica la tabla de arriba.
