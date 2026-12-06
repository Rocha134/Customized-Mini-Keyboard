# 🎄 AI Controller Pro

Tu miniteclado ya viene programado. Sirve para controlar **Claude Desktop en Windows** y **Codex en Mac** sin tocar el ratón.

```
 ┌──────────┬──────────┬──────────┐
 │  FAST    │ BALANCED │  POWER   │    ⟲  menos razonamiento
 ├──────────┼──────────┼──────────┤   (●) pulsar = aplicar
 │ NEW CHAT │   STOP   │  REVIEW  │    ⟳  más razonamiento
 └──────────┴──────────┴──────────┘
```

Solo funciona cuando Claude (Windows) o Codex (Mac) es la ventana activa. En cualquier otra app las teclas no hacen nada.

## ✨ La forma fácil: que tu IA lo instale

1. Clona este repo:

   ```
   git clone https://github.com/Rocha134/Customized-Mini-Keyboard.git
   ```

2. Ábrelo con **Claude** (pestaña Code) en Windows o con **Codex** en Mac.
3. Escríbele:

   > Configura este proyecto en mi computadora siguiendo AGENTS.md

El asistente instala todo, te pide permiso antes de cada paso, ajusta los nombres de los modelos de tu cuenta y te guía en la prueba.

Si prefieres hacerlo a mano, sigue los pasos de abajo.

## Instalación (una sola vez)

### 1. Conecta el teclado por USB-C

No necesita drivers.

### 2. Instala

**Windows (Claude Desktop):** abre PowerShell en esta carpeta y ejecuta:

```powershell
powershell -ExecutionPolicy Bypass -File .\install-windows.ps1
```

Si no tienes AutoHotkey v2, el instalador te ofrece instalarlo. Es gratis y viene de la fuente oficial (winget).

**Mac (Codex):** abre Terminal en esta carpeta y ejecuta:

```bash
bash install-macos.sh
```

Si no tienes Hammerspoon, el instalador te ofrece instalarlo. Es gratis y viene de Homebrew.

> ⚠️ **Solo en Mac, a mano y una sola vez:** entra en *Ajustes del Sistema → Privacidad y seguridad → Accesibilidad* y activa **Hammerspoon**. Después, en el icono del martillo de la barra de menús, elige **Reload Config**.

Los dos instaladores te preguntan si quieres que arranque solo al iniciar sesión.

### 3. Prueba

Abre Claude o Codex y pulsa **NEW CHAT**. Arriba de la pantalla aparece un aviso.

## Qué hace cada tecla

| Tecla | Qué hace |
|---|---|
| **FAST / BALANCED / POWER** | Cambia al modelo rápido, equilibrado o potente. Si la app pide confirmar el cambio, pulsa la perilla para aceptar o Esc para cancelar. |
| **Perilla: girar** | Elige el nivel de razonamiento o esfuerzo, de uno en uno y sin dar la vuelta. |
| **Perilla: pulsar** | Aplica el nivel elegido. Si no la pulsas en unos segundos, no cambia nada. |
| **NEW CHAT** | Abre una conversación nueva. |
| **STOP** | Detiene la respuesta en curso. |
| **REVIEW** | Escribe un prompt de revisión de código en el cuadro de mensaje. **No lo envía**: tú pulsas Enter. |

Cada acción muestra un aviso pequeño que dice si se confirmó o si **no se pudo verificar**. El controlador nunca da por hecho un cambio que no pudo comprobar.

## Personalizar

Los nombres de los modelos cambian con cada versión de las apps.

- **Mac:** edita `~/.hammerspoon/ai_controller_config.lua`. En `profiles` pon las palabras del modelo tal como las muestra Codex, y en `levels` los niveles de razonamiento. Después usa *Reload Config*.
  - Para ver qué nombres expone Codex: con Codex delante pulsa **Cmd+Alt+Ctrl+D**.
- **Windows:** clic derecho en el icono **H** de la bandeja → *Editar configuración*. En `[profiles]` pon qué número ocupa cada modelo en el menú de Claude (Ctrl+Shift+I), contando desde arriba. Después usa clic derecho → *Reload Script*.

## Si algo falla

| Problema | Solución |
|---|---|
| No pasa nada al pulsar | Comprueba que Claude o Codex sea la ventana activa. En Mac, revisa el permiso de Accesibilidad. En Windows, revisa que el icono H esté en la bandeja. |
| "No encontré … en el selector" | Ese modelo no aparece en tu cuenta. Cambia su nombre en la configuración. |
| La perilla va al revés (Windows) | En `config.ini`, intercambia `cwKey` y `ccwKey`. |
| Diagnóstico | Mac: **Cmd+Alt+Ctrl+D**. Windows: **Ctrl+Alt+Shift+D**. |
| Desinstalar | `bash uninstall-macos.sh` o `.\uninstall-windows.ps1`. Solo borra lo de este proyecto. |

No se guarda ni se envía nada: ni conversaciones, ni prompts, ni telemetría. Todo funciona en tu computadora, sin cuentas ni API keys.
