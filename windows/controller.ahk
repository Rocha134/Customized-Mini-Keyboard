; AI Controller Pro — Windows listener for Claude Desktop (AutoHotkey v2).
; Keys come from the macropad (see hardware/keymap.yaml):
;   F13 FAST  F14 BALANCED  F15 POWER  F16 NEW CHAT  F17 STOP  F18 REVIEW
;   F19 knob left  F20 knob right  Insert knob press
; Hotkeys only fire while Claude Desktop is the active window; elsewhere
; F13-F20 behave as normal keys.
#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent

global CFG_DIR := A_AppData "\AIControllerPro"
global CFG := FileExist(CFG_DIR "\config.ini") ? CFG_DIR "\config.ini" : A_ScriptDir "\config.ini"
global Exes := StrSplit(StrLower(Ini("app", "exe", "claude.exe")), ",", " ")
global knobOpen := false, knobHwnd := 0, busy := false

A_IconTip := "AI Controller Pro (Claude)"
A_TrayMenu.Add()
A_TrayMenu.Add("Diagnóstico", (*) => Diagnose())
A_TrayMenu.Add("Editar configuración", (*) => Run('notepad.exe "' CFG '"'))

Ini(section, key, default := "") => IniRead(CFG, section, key, default)

Notify(msg, ms := 1600) {
    ToolTip(msg, A_ScreenWidth // 2 - 150, 40, 1)
    SetTimer(() => ToolTip(, , , 1), -ms)
}

IsClaudeActive(*) {
    try return HasVal(Exes, StrLower(WinGetProcessName("A")))
    return false
}

HasVal(arr, v) {
    for x in arr
        if (x = v)
            return true
    return false
}

; Sends keys only if the same Claude window is still active (S02).
SafeSend(hwnd, keys) {
    if (WinActive("A") != hwnd || !IsClaudeActive()) {
        Notify("Foco cambiado: acción cancelada")
        return false
    }
    Send(keys)
    return true
}

Profile(name) {
    global busy
    if busy
        return
    busy := true
    hwnd := WinActive("A")
    label := Ini("profiles", name "Name", name)
    if SafeSend(hwnd, Ini("shortcuts", "modelMenu", "^+i")) {
        Sleep(Integer(Ini("knob", "menuWait", 350)))
        if SafeSend(hwnd, Ini("profiles", name, "1"))
            Notify(label " — enviado. Comprueba el modelo en pantalla.", 2200)
    }
    busy := false
}

NewChat() {
    if SafeSend(WinActive("A"), Ini("shortcuts", "newChat", "^n"))
        Notify("Nueva conversación")
}

StopRun() {
    ; Claude's documented "Stop response" key. Esc is harmless when nothing runs
    ; (it only closes an open menu); the listener cannot see whether a reply is
    ; streaming, so it never sends anything more aggressive than this.
    if SafeSend(WinActive("A"), Ini("shortcuts", "stop", "{Esc}"))
        Notify("■ Stop enviado")
}

Review() {
    hwnd := WinActive("A")
    saved := ClipboardAll()
    A_Clipboard := Ini("review", "prompt", "")
    if !ClipWait(1) {
        A_Clipboard := saved
        return Notify("No pude preparar el texto")
    }
    ; Ctrl+End first: appends after any draft instead of replacing a selection.
    ; Never sends Enter.
    if SafeSend(hwnd, "^{End}^v")
        Notify("Prompt de revisión insertado (no enviado)")
    Sleep(300)
    A_Clipboard := saved
}

; Knob: the native effort menu is the preview (it shows the real current value).
KnobTurn(dir) {
    global knobOpen, knobHwnd
    hwnd := WinActive("A")
    if (!knobOpen || knobHwnd != hwnd) {
        if !SafeSend(hwnd, Ini("shortcuts", "effortMenu", "^+e"))
            return
        knobOpen := true, knobHwnd := hwnd
        Sleep(Integer(Ini("knob", "menuWait", 350)))
        Notify("Esfuerzo: gira para elegir, pulsa la perilla para aplicar", 2500)
    } else {
        SafeSend(hwnd, dir > 0 ? Ini("knob", "cwKey", "{Down}") : Ini("knob", "ccwKey", "{Up}"))
    }
    SetTimer(KnobTimeout, -1000 * Integer(Ini("knob", "timeout", 4)))
}

KnobPress() {
    global knobOpen
    if !knobOpen
        return Notify("Gira la perilla primero")
    SetTimer(KnobTimeout, 0)
    knobOpen := false
    ; Enter would SEND the draft if the effort menu did not open (e.g. Chat tab).
    ; It is only sent once someone has checked the menu opens: [knob] enterConfirms=1.
    if (Ini("knob", "enterConfirms", "0") != "1")
        return Notify("Confirma el nivel en el menú con Enter (perilla sin calibrar)", 3000)
    if SafeSend(knobHwnd, "{Enter}")
        Notify("Enter enviado. Comprueba el nivel en el selector.", 2000)
}

KnobTimeout() {
    global knobOpen
    if !knobOpen
        return
    knobOpen := false
    if (WinActive("A") = knobHwnd)
        Send("{Esc}")
    Notify("Sin confirmar: no se cambió nada")
}

Diagnose() {
    try {
        exe := WinGetProcessName("A"), cls := WinGetClass("A"), path := WinGetProcessPath("A")
    } catch {
        exe := "?", cls := "?", path := "?"
    }
    info := "Ventana activa:`n  proceso: " exe "`n  clase: " cls "`n  ruta: " path
        . "`n`nProcesos objetivo (config): " Ini("app", "exe")
        . "`n¿Es objetivo?: " (IsClaudeActive() ? "SÍ" : "NO")
        . "`nConfig: " CFG
    ; Also saved to a file so a setup assistant can read it.
    try {
        DirCreate(CFG_DIR)
        f := FileOpen(CFG_DIR "\diag.txt", "w", "UTF-8")
        f.Write(FormatTime(, "yyyy-MM-dd HH:mm:ss") "`n" info "`n")
        f.Close()
    }
    MsgBox(info "`n`n(guardado en " CFG_DIR "\diag.txt)", "AI Controller Pro — diagnóstico")
}

^!+d:: Diagnose()

#HotIf IsClaudeActive()
F13:: Profile("fast")
F14:: Profile("balanced")
F15:: Profile("power")
F16:: NewChat()
F17:: StopRun()
F18:: Review()
F19:: KnobTurn(-1)
F20:: KnobTurn(1)
Insert:: KnobPress()
#HotIf
