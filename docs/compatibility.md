# Matriz de compatibilidad y estado de pruebas

Fecha de la última revisión: 5 dic 2026.

Leyenda:
- ✅ **verificado** en el equipo real, con el resultado observado
- 🟡 **verificado en parte** (solo lo indicado)
- 🧪 **solo automatizado** (pruebas unitarias o simulación; no prueba la app real)
- 🔴 **no probado**: no se ha ejecutado en el equipo indicado
- ⚠️ limitación conocida

## Hardware (teclado)

| ID | Prueba | Plataforma | Estado | Notas |
|---|---|---|---|---|
| H01 | Identificar teclado | macOS | ✅ | 1189:8890, 3 interfaces HID, modelo ch57x-2 |
| H02 | Teclas y perilla | macOS | ✅ | 6 teclas F13–F18 en orden; giro F19/F20 (un evento por clic); pulsación de perilla = Insert |
| H03 | Persistencia tras reconectar | macOS | ✅ | Mismo resultado que H02 tras desconectar y reconectar |
| H04 | Grabar keymap | macOS | ✅ | `upload` sin errores (macOS 26, Darwin 25.5) |
| H05 | Identificar y grabar keymap | Windows | 🔴 | Requiere UsbDk. `detect-windows.ps1` y `program-windows.ps1` sin probar |
| H06 | Persistencia al cambiar de sistema | Windows | 🔴 | Pendiente de H05 |

## Mac: Claude Desktop (preset `claude-desktop`)

| ID | Prueba | Estado | Notas |
|---|---|---|---|
| C-M01 | Perilla: girar y aplicar | ✅ | Probado en vivo: Medium → High → Medium, con aviso de verificación |
| C-M02 | POWER: elegir modelo | ✅ | Probado en vivo: elige Opus y verifica |
| C-M03 | Diálogo "Switch model?" | ✅ | Probado en vivo: se detecta y no se confirma solo. La perilla confirma; si no se pulsa en 6 s, se cancela. Cancelar con el botón de la app sigue funcionando. |
| C-M04 | FAST / BALANCED | 🔴 | Sin prueba completa en vivo; ver nota |
| C-M05 | NEW CHAT | 🔴 | Atajo oficial ⌘N; no probado en vivo |
| C-M06 | STOP | 🔴 | Busca un botón "Stop"; no probado en vivo |
| C-M07 | REVIEW | 🔴 | Inserta en cuadro vacío; no probado en vivo |
| C-M08 | Vista dividida | ⚠️ | Puede leer el selector de la otra sesión si no hay foco en el cuadro de mensaje |

Nota C-M04: en la prueba de BALANCED apareció el diálogo "Switch model?" y no se confirmó, así que el cambio no se verificó. La detección del diálogo se añadió después de esa prueba; FAST y BALANCED completos no se han probado en vivo.

## Mac: Codex (predeterminado)

| ID | Prueba | Estado | Notas |
|---|---|---|---|
| M01 | Bundle ID y nombres de modelo | 🔴 | `com.openai.codex` (dentro de ChatGPT.app) no comprobado en vivo. Los nombres Luna/Terra/Sol son suposición |
| M02 | Perfiles, perilla, NEW CHAT, STOP, REVIEW | 🧪 🔴 | Solo simulación (`tests/test_hs_mock.lua`) |

## Windows (no probado)

Nada de esta sección se ha ejecutado en Windows. Ver [`AGENTS.md`](../AGENTS.md) para el procedimiento.

| ID | Prueba | Estado | Notas |
|---|---|---|---|
| W00 | Instalar AutoHotkey v2 y ejecutar `install-windows.ps1` | 🔴 | |
| W01 | Teclas FAST / BALANCED / POWER en Claude Desktop | 🔴 | Usa atajos de la pestaña Code. Índices de menú sin calibrar |
| W02 | Perilla: girar y aplicar | 🔴 | Usa el menú de esfuerzo (Ctrl+Shift+E); sentido de giro sin comprobar |
| W03 | NEW CHAT / STOP / REVIEW | 🔴 | STOP envía Esc; REVIEW pega al final del texto |
| W04 | Diagnóstico | 🔴 | Ctrl+Alt+Shift+D |
| W05 | Reinstalar y desinstalar | 🔴 | `install-windows.ps1` / `uninstall-windows.ps1` |
| W06 | Chat normal (no Code) | 🔴 | Los atajos de modelo y esfuerzo pueden no existir en el chat |

## Automatizado (sin app real)

| ID | Prueba | Estado | Cómo ejecutar |
|---|---|---|---|
| T01 | Lógica de la perilla (límites, coalescing, cancelación) | 🧪 ✅ | `lua tests/test_knob.lua` |
| T02 | Reconocimiento de texto de niveles y modelos | 🧪 ✅ | `lua tests/test_textmatch.lua` |
| T03 | Integración con Hammerspoon simulado | 🧪 ✅ | `lua tests/test_hs_mock.lua` |
| T04 | Instalar dos veces sin duplicar; desinstalar sin borrar lo ajeno | 🧪 ✅ (macOS) | `bash tests/test-install-macos.sh` |
| T05 | Keymap válido para ch57x-keyboard-tool | 🧪 ✅ | `hardware/bin/ch57x-keyboard-tool-macos validate < hardware/keymap.yaml` |

Todas las pruebas automatizadas se ejecutan con `bash tests/run-all.sh`.

## Plataformas

| Plataforma | App | Modo | Atajos usados | Estado |
|---|---|---|---|---|
| macOS | Claude Desktop (`com.anthropic.claudefordesktop`) | Code | ⌘N, ⌘⇧I, ⌘⇧E, Return | 🟡 perilla y POWER probados en vivo |
| macOS | Codex (`com.openai.codex`, dentro de ChatGPT.app) | Codex | ⌘N, ⌃⇧M | 🔴 sin probar en vivo |
| Windows | Claude Desktop (`claude.exe`) | Code | Ctrl+N, Esc, Ctrl+Shift+I, Ctrl+Shift+E | 🔴 sin probar |
