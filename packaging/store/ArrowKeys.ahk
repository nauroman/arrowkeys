#Requires AutoHotkey v2.0
KeyHistory 0
;@Ahk2Exe-SetName Arrow Keys
;@Ahk2Exe-SetDescription Arrow Keys keyboard navigation
; Per-monitor DPI awareness, so the menu stays sharp at every display scale.
;@Ahk2Exe-AddResource ArrowKeys.manifest
ListLines false

if A_Args.Length && A_Args[1] = "--stop"
    ExitApp

; A Store update closes the running app. Without this, Arrow Keys stays closed until the next
; sign-in. Windows restarts it after an update only, and only once it has run for 60 seconds.
; 1 + 2 + 8: not after a crash, a hang or a reboot (the startup task covers sign-in).
DllCall("RegisterApplicationRestart", "ptr", 0, "uint", 1 + 2 + 8)

; Menus follow the Windows light or dark app mode, as in HotkeyAI. uxtheme exposes this only by
; ordinal; on Windows versions without it the menu stays light.
uxtheme := DllCall("LoadLibrary", "str", "uxtheme.dll", "ptr")
setPreferredAppMode := uxtheme ? DllCall("GetProcAddress", "ptr", uxtheme, "ptr", 135, "ptr") : 0
refreshColorPolicy := uxtheme ? DllCall("GetProcAddress", "ptr", uxtheme, "ptr", 104, "ptr") : 0
flushMenuThemes := uxtheme ? DllCall("GetProcAddress", "ptr", uxtheme, "ptr", 136, "ptr") : 0
if setPreferredAppMode && flushMenuThemes {
    DllCall(setPreferredAppMode, "int", 1) ; AllowDark
    DllCall(flushMenuThemes)
    OnMessage(0x1A, ThemeChanged) ; WM_SETTINGCHANGE
}

ThemeChanged(wParam, lParam, *) {
    if lParam && StrGet(lParam) = "ImmersiveColorSet" {
        if refreshColorPolicy
            DllCall(refreshColorPolicy)
        DllCall(flushMenuThemes)
    }
}

A_IconTip := "Arrow Keys"
shortcuts := Menu()
for item in ["Up`tCaps Lock+I", "Left`tCaps Lock+J", "Down`tCaps Lock+K", "Right`tCaps Lock+L",
        "Line start`tCaps Lock+U", "Line end`tCaps Lock+O", "Previous word`tCaps Lock+H", "Next word`tCaps Lock+;"] {
    shortcuts.Add(item, (*) => 0)
    shortcuts.Disable(item)
}
shortcuts.Add()
shortcuts.Add("Alt works in place of Caps Lock", (*) => 0)
shortcuts.Disable("Alt works in place of Caps Lock")

A_TrayMenu.Delete()
A_TrayMenu.Add("Keyboard Shortcuts", shortcuts)
A_TrayMenu.Add()
A_TrayMenu.Add("Startup Settings…", (*) => Run("ms-settings:startupapps"))
A_TrayMenu.Add("Privacy Policy…", (*) => Run("https://github.com/nauroman/arrowkeys/blob/main/PRIVACY.md"))
A_TrayMenu.Add("About Arrow Keys…", (*) => Run("https://nauroman.github.io/arrowkeys/"))
A_TrayMenu.Add()
A_TrayMenu.Add("Exit Arrow Keys", (*) => ExitApp())

; There is no window: a left click opens the same menu as a right click.
OnMessage(0x404, TrayClicked) ; AHK_NOTIFYICON
TrayClicked(wParam, lParam, *) {
    if lParam = 0x202 { ; WM_LBUTTONUP
        A_TrayMenu.Show()
        return 1
    }
}

; Windows supplies the same per-package LocalState on upgrades. The flag keeps its old name,
; so people who already saw the shortcut guide are not greeted again.
familyLength := 0
statePath := ""
if DllCall("GetCurrentPackageFamilyName", "uint*", &familyLength, "ptr", 0) = 122 {
    family := Buffer(familyLength * 2)
    if DllCall("GetCurrentPackageFamilyName", "uint*", &familyLength, "ptr", family) = 0
        statePath := EnvGet("LOCALAPPDATA") "\Packages\" StrGet(family, "UTF-16") "\LocalState"
}
if !statePath || !FileExist(statePath "\guide-seen") {
    ; 4 + 32: the app's own icon, large.
    TrayTip "Hold Caps Lock and press I, J, K or L to move the cursor. "
        . "U and O go to the line start and end, H and `; move by word. "
        . "All shortcuts are in the Arrow Keys menu in the system tray.", "Arrow Keys is running", 4 + 32
    if statePath {
        DirCreate statePath
        FileAppend "", statePath "\guide-seen"
    }
}

; The Store and standalone versions share all keyboard mappings.
#Include ..\..\arrowkeys.ahk
