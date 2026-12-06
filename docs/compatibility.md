# Matriz de compatibilidad y estado de pruebas (5 dic 2026)

Leyenda: ✅ verificado · 🧪 verificado solo con mock/automatizado · ⏳ pendiente de prueba física · ⚠️ limitación

| ID | Prueba | Estado | Notas |
|---|---|---|---|
| H01 | Identificar teclado | ✅ | 1189:8890, 3 interfaces HID, modelo ch57x-2 |
| — | Grabar keymap | ✅ | `upload` exit 0 desde macOS 26 (Darwin 25.5) |
| H02 | Teclas y perilla | ✅ | 5 dic 2026, macOS: 6 teclas F13–F18 en orden, giro F19/F20 (1 evento por clic), pulsación Shift+F20 |
| H03 | Reconectar / cambiar de OS | ✅ / ⏳ | Reconexión verificada en macOS (mismo resultado que H02). Falta probar en Windows |
| W01 | Perfiles en Claude (Windows) | ⏳ ⚠️ | Usa atajos oficiales de la pestaña Code; ajustar índices |
| M01 | Perfiles en Codex (macOS) | 🧪 ⏳ | Mock OK; ajustar nombres reales |
| E01 | Perilla: un nivel por paso, con límites | 🧪 ⏳ | Pruebas unitarias + mock |
| E02 | Cambio manual | 🧪 ⏳ | Siempre lee la UI real; si no puede, abre el selector nativo |
| E03 | Giro rápido | 🧪 ⏳ | Los giros se agrupan en un solo cambio al pulsar |
| A01 | NEW CHAT | ⏳ | Cmd+N / Ctrl+N (atajo oficial) |
| A02 | STOP | 🧪 ⏳ ⚠️ | Mac: solo si existe el botón Stop. Windows: envía Esc |
| A03 | REVIEW | 🧪 ⏳ ⚠️ | Mac: no toca borradores. Windows: añade al final |
| S01 | Otra app en primer plano | 🧪 | Hotkeys desactivados fuera de la app objetivo |
| S02 | Cambio de foco | 🧪 ⏳ | Comprueba el foco antes de cada envío |
| S03 | Modelo ausente o sin permisos | 🧪 | Aviso claro, nunca un falso éxito |
| I01 | Instalar dos veces | 🧪 (mac) ⏳ (win) | `tests/test-install-macos.sh` |
| I02 | Desinstalar | 🧪 (mac) ⏳ (win) | Conserva init.lua y el config del usuario |

| Plataforma | App | Modo | Atajos usados |
|---|---|---|---|
| Windows 10/11 | Claude Desktop (claude.exe) | Code (recomendado), Chat (parcial) | Ctrl+N, Esc, Ctrl+Shift+I, Ctrl+Shift+E |
| macOS | Codex en ChatGPT.app (`com.openai.codex`, a confirmar) | Codex | Cmd+N, ⌃⇧M + Accesibilidad |
