# Arrow Keys in Microsoft Store

Build on Windows with the Windows SDK, PowerShell, Python and Pillow installed.
Use the four values assigned to this app under **Partner Center → Product identity**.

```powershell
.\packaging\build-store.ps1 -IdentityName '<Package/Identity/Name>' -Publisher '<Package/Identity/Publisher>' -PublisherDisplayName '<publisher display name>' -DisplayName 'Arrow Keys' -Version 1.1.4.0
```

The unsigned submission package and 300 × 300 listing logo are written to
`dist/store`. Without a Windows PC, run the **Build the Microsoft Store package** workflow on GitHub
with the same four values; it uploads `dist/store` as the `store-submission` artifact. CI uses a separate identity and signs only its disposable test build.
Tag a Windows-only release as `windows-vX.Y.Z` to publish the verified standalone Windows installer on GitHub.

## Store description

Hold Caps Lock to move through text with the letter keys. Use I, J, K and L to move up, left, down and right. U and O take you to the start and end of a line. H and the semicolon key move one word at a time.

Open Arrow Keys once after installing it. Windows will then start it automatically whenever you sign in. You can turn this off in Settings → Apps → Startup.

Arrow Keys has no window. It lives in the system tray: click its icon to see all keyboard shortcuts, open the website or the privacy policy, or choose Exit Arrow Keys to restore normal Caps Lock behavior for the rest of the session. The menu follows the Windows light or dark mode.

The Windows edition works offline and includes the AutoHotkey runtime.

Arrow Keys is open source. Review the code at https://github.com/nauroman/arrowkeys. You can also download the standalone Windows installer and verify its SHA-256 checksum at https://github.com/nauroman/arrowkeys/releases.

## Screenshot

The Store screenshot, 1920 × 1080, is built from [screenshot.html](screenshot.html): the website's Caps Lock + I J K L keycaps and the real tray menu in Windows dark and light mode. `menu-dark.png` and `menu-light.png` come from the `store-menu` artifact of the **Build and verify installers** workflow; replace them when the menu changes. Render it on a Mac with Chrome:

```shell
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless --hide-scrollbars --window-size=1920,1080 --screenshot="$PWD/dist/ArrowKeys-Microsoft-Store.png" "file://$PWD/packaging/store/screenshot.html"
```

## Certification notes

Run Arrow Keys from Start. It has no window: on first launch Windows shows an "Arrow Keys is running" notification, and the Arrow Keys icon appears in the system tray (it may be under the ^ overflow arrow). Open Notepad and type a few lines. Hold Caps Lock and tap J, L, H or O to move the cursor. Release Caps Lock and type normally. Click the tray icon to see all shortcuts, or choose Exit Arrow Keys to quit.

Arrow Keys requires runFullTrust to register a desktop keyboard hook and send the eight navigation commands to the focused desktop app. It runs at the signed-in user's normal privilege level. It does not save keystrokes, collect account data or use the network.

Product support: https://github.com/nauroman/arrowkeys/issues

Product website: https://nauroman.github.io/arrowkeys/

Privacy policy: https://github.com/nauroman/arrowkeys/blob/main/PRIVACY.md
