<p align="center">
  <img src="docs/images/icon-256.webp" width="112" alt="ArrowKeys icon">
</p>

<h1 align="center">ArrowKeys</h1>

<p align="center"><b>Move the cursor without leaving the letters.</b><br>
Hold <kbd>Caps Lock</kbd> and press <kbd>J</kbd> <kbd>K</kbd> <kbd>L</kbd> <kbd>I</kbd>. They work as arrow keys in every app.<br>
Free for <b>Windows</b> and <b>Mac</b>.</p>

<p align="center">
  <a href="https://apps.microsoft.com/detail/9NTNKTVCJ1J1"><img alt="Get it from Microsoft Store" src="https://img.shields.io/badge/Get_it_from-Microsoft_Store-111111?style=for-the-badge&labelColor=111111"></a>
  <a href="https://github.com/nauroman/arrowkeys/releases/latest/download/ArrowKeys-macOS.pkg"><img alt="Download for Mac: notarized by Apple" src="https://img.shields.io/badge/Download_for_Mac-notarized_by_Apple-e0611c?style=for-the-badge&labelColor=111111"></a>
</p>

<p align="center">
  <a href="https://nauroman.github.io/arrowkeys/"><b>Website</b></a>
  &nbsp;&nbsp;
  <a href="#shortcuts">Shortcuts</a>
  &nbsp;&nbsp;
  <a href="#install">Install</a>
  &nbsp;&nbsp;
  <a href="#questions">Questions</a>
  &nbsp;&nbsp;
  <a href="https://ko-fi.com/nauroman">Support on Ko-fi</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/readme-demo-dark.webp">
    <img src="docs/images/readme-demo-light.webp" width="720" alt="Animation of the website's demo: with Caps Lock held, I moves the cursor up a line, J moves it left, L right and K down, and the keys light up as they are pressed">
  </picture>
</p>

## Why use it

When you type, your fingers rest on the middle row of letters. The arrow keys sit in the far corner of the keyboard, and many laptop and compact keyboards make them tiny. Every time you fix a typo or move to another word, you reach over, look down, and find your place again.

ArrowKeys puts the arrows under your right hand instead. **Caps Lock** is right next to your left little finger and most people rarely use it. ArrowKeys turns it into a navigation key, much as **Shift** turns letters into capitals:

1. Hold **Caps Lock** with your left little finger.
2. Press **J**, **K**, **L** or **I** with your right hand. The cursor moves as if you had pressed an arrow key.
3. Let go of Caps Lock and keep typing.

This helps anyone who writes a lot: emails, documents, chats or code. People who know touch typing get the most out of it.

## Shortcuts

<img src="docs/images/keycaps.png" width="402" alt="Keycaps: Caps Lock on the left, and I, J, K and L on the right with orange arrows: I up, J left, K down, L right">

Hold **Caps Lock** and press:

| Key | Moves the cursor | Like pressing |
| --- | --- | --- |
| **J** | One letter left | ← |
| **L** | One letter right | → |
| **I** | One line up | ↑ |
| **K** | One line down | ↓ |
| **H** | Back one word | Option + ← on Mac, Ctrl + ← on Windows |
| **;** | Forward one word | Option + → on Mac, Ctrl + → on Windows |
| **U** | To the start of the line | Command + ← on Mac, Home on Windows |
| **O** | To the end of the line | Command + → on Mac, End on Windows |

Holding a key repeats it, just like a real arrow key.

**What happens to Caps Lock?** While ArrowKeys is running, Caps Lock no longer switches to capital letters. Use **Shift** for capitals as usual. Quit ArrowKeys and Caps Lock works as before.

## Install

<p>
  <a href="https://apps.microsoft.com/detail/9NTNKTVCJ1J1"><img alt="Get it from Microsoft Store" src="https://img.shields.io/badge/Get_it_from-Microsoft_Store-111111?style=for-the-badge&labelColor=111111"></a>
  <a href="https://github.com/nauroman/arrowkeys/releases/latest/download/ArrowKeys-macOS.pkg"><img alt="Download for Mac: notarized by Apple" src="https://img.shields.io/badge/Download_for_Mac-notarized_by_Apple-e0611c?style=for-the-badge&labelColor=111111"></a>
</p>

- **Windows:** [Arrow Keys in the Microsoft Store](https://apps.microsoft.com/detail/9NTNKTVCJ1J1). The Store keeps it updated, and Microsoft reviews every version first.
- **Mac:** [ArrowKeys-macOS.pkg](https://github.com/nauroman/arrowkeys/releases/latest/download/ArrowKeys-macOS.pkg), signed and notarized, for macOS 13 or newer. It updates itself.

## Set up the Mac download

The Mac download needs macOS 13 or newer and works on Apple silicon and Intel Macs. It is about 1 MB.

**1. Download and open the installer.** Download [**ArrowKeys-macOS.pkg**](https://github.com/nauroman/arrowkeys/releases/latest/download/ArrowKeys-macOS.pkg) and double-click it. Choose **Continue**, then **Install**, and enter your Mac password when asked. The package is signed by the developer and checked by Apple, so it opens without warnings.

<img src="docs/images/mac-installer.webp" width="560" alt="The ArrowKeys installer welcome screen">

**2. Allow ArrowKeys to move the cursor.** ArrowKeys starts by itself after installation. For it to move the cursor in other apps, macOS needs your permission in **Accessibility** settings. ArrowKeys shows this window:

<img src="docs/images/mac-access-guide.webp" width="300" alt="ArrowKeys window: Allow ArrowKeys to move the cursor, with Open Accessibility Settings and Later buttons">

Choose **Open Accessibility Settings** and turn on the switch next to **ArrowKeys**. The ArrowKeys window closes by itself as soon as access is on.

**3. Check the menu bar.** ArrowKeys lives in the menu bar at the top of the screen. It has no window or Dock icon. Click its keycap icon to see its menu:

<img src="docs/images/mac-menu.webp" width="300" alt="ArrowKeys menu: Navigation active, Accessibility Settings…, Open at Login (checked), Check for Updates…, About ArrowKeys…, Quit ArrowKeys">

**Navigation active** means everything is ready. Open any text, hold **Caps Lock** and press **J**. The cursor moves one letter left.

ArrowKeys starts automatically when you log in. To change that, click **Open at Login** in the menu. It also works on every connected keyboard, including keyboards you plug in or pair later.

### Update or remove it on a Mac

- **Update:** versions after 1.2.4 update themselves. Once a day ArrowKeys checks for a new version, downloads it in the background and installs it when you are away from the computer, or when you quit it. To check right away, choose **Check for Updates…** in its menu. If macOS asks for an administrator password for an update, ArrowKeys was installed with a package older than 1.2.8: install the [current package](https://github.com/nauroman/arrowkeys/releases/latest/download/ArrowKeys-macOS.pkg) over it once, and later updates won't ask. In a standard (not administrator) account, macOS always asks. Version 1.2.4 or older can't update itself, so install the current package over it too. Updates keep the Accessibility permission. Updating from version 1.1.4 or older is the one exception: turn ArrowKeys on in Accessibility settings once more.
- **Remove:** choose **Quit ArrowKeys** in its menu, then move **ArrowKeys** from the **Applications** folder to the Trash. Caps Lock goes back to how it was.

## Set up on Windows

Install **[Arrow Keys from the Microsoft Store](https://apps.microsoft.com/detail/9NTNKTVCJ1J1)** and open it once. It starts automatically when you sign in.

After installation, open any text, hold **Caps Lock** and press **J**. To remove ArrowKeys, uninstall it in **Settings → Apps → Installed apps**.

## Questions

<details><summary><b>The cursor doesn't move. What should I check?</b></summary>

On a Mac, click the ArrowKeys keycap in the menu bar. If the menu does not say **Navigation active**, choose the item at the top and follow the steps. Some apps, games and windows running as administrator on Windows may ignore simulated keys.

</details>
<details><summary><b>The Accessibility switch is on, but ArrowKeys still asks for access.</b></summary>

Choose **Accessibility Settings…** in the ArrowKeys menu to open the list of apps. Select ArrowKeys and click **−**. Then click **+**, add **ArrowKeys** from **Applications**, and turn it on.

</details>
<details><summary><b>Can I still type capital letters?</b></summary>

Yes, with **Shift**. Only the Caps Lock toggle is turned off while ArrowKeys runs.

</details>
<details><summary><b>Is it safe to give ArrowKeys Accessibility access?</b></summary>

macOS asks for this permission for any app that presses keys for you. ArrowKeys only reacts to its eight shortcuts. It does not record what you type or collect data. The Mac download goes online only to check GitHub for its own updates. The [source code](macos/ArrowKeys.m) is public, and every release is built on GitHub from that code and scanned for viruses. See the [privacy policy](PRIVACY.md).

</details>
<details><summary><b>Does it work with my keyboard layout?</b></summary>

Yes. ArrowKeys uses key positions, not letters, so the shortcuts stay on the same physical keys with a Russian or any other layout. Windows versions up to 1.1.8 follow the letters instead, so there **;** may be on a different key.

</details>

## More details

<details><summary><b>For technical users: how each edition works, running from source, verifying the Mac download</b></summary>

### Mac

Caps Lock acts as **Option**, so either physical Option key also works with the shortcuts. Holding a third key such as Shift leaves that combination to the app. A shortcut takes priority over the special character Option would normally type. ArrowKeys reads eight physical key positions through a macOS event tap. Other Option shortcuts, such as switching input sources with Option + Shift, pass through.

If the menu says **Keyboard connection unavailable — retrying**, macOS has granted access and ArrowKeys is reconnecting to the keyboard automatically. Navigation also pauses, and Caps Lock works as usual, while a password field has the keyboard and while another user is active on the Mac. If another program changes what Caps Lock does, the first menu item becomes **Use Caps Lock for Navigation Again**. If the menu shows **Open at Login (Approval Required…)**, select it to open the macOS Login Items settings.

Quitting ArrowKeys, or moving the running app to the Trash, restores the previous Caps Lock assignment on each keyboard it changed. If you set Caps Lock to Option by hand for an older version, choose **Caps Lock** for that key in **System Settings → Keyboard → Keyboard Shortcuts… → Modifier Keys**. Switching from the old Karabiner-Elements edition? Remove its ArrowKeys rule in **Complex Modifications** so the shortcuts are not handled twice.

The downloaded edition updates itself with [Sparkle](https://sparkle-project.org). It reads the list of versions (`appcast.xml`) from the newest GitHub release and installs an update only when both the list and the update carry the ArrowKeys update key's signature, and the app has its Developer ID signature. It sends nothing but these two downloads. Builds from source never update themselves.

A separate sandboxed edition for the Mac App Store targets macOS 15.2 and later. [Build and test it](packaging/mac-app-store/README.md)

### Windows

The Windows edition is an [AutoHotkey v2](https://www.autohotkey.com/) script, [`arrowkeys.ahk`](arrowkeys.ahk). The Microsoft Store edition is this script compiled with AutoHotkey, so it needs nothing else installed.

The script maps Caps Lock to **Alt** (`CapsLock::Alt`), so the physical Alt key also triggers the shortcuts. A single Caps Lock tap sends an Alt press and release, which can open an app's menu. Plain letters type normally when Caps Lock and Alt are released. Adding Ctrl or Shift does not select text.

The Caps Lock toggle is kept off with `SetCapsLockState "AlwaysOff"`. A check every 250 ms also switches it off if another program turns it on. This is a recovery measure, not a guarantee against every input fault. Every change is checked with synthetic input: 48 cursor movements, with single and repeated presses and with French and Russian layouts. These checks do not cover physical hardware faults.

**Run from source:**
1. Install [AutoHotkey v2](https://www.autohotkey.com/) (v2.0 or a later v2 release; v1 is incompatible).
2. Choose **Code → Download ZIP** and extract it to a permanent folder.
3. Double-click `arrowkeys.ahk`. An AutoHotkey icon appears in the system tray.
4. To start it at sign-in, press **Win + R**, enter `shell:startup`, and put a shortcut to `arrowkeys.ahk` in that folder.

To reload after editing, right-click the tray icon and choose **Reload Script**. Choose **Exit** to stop it and restore Caps Lock.

### Verify a download

The [release workflow](.github/workflows/build.yml) builds the Mac package from the tagged source, tests installation, and scans it with ClamAV. Each release links to its scan log and includes **SHA256SUMS.txt**. A clean scan means the scanner found no known threats in those files at the time of the scan.

You can check that the download matches GitHub's signed build record with the [GitHub CLI](https://cli.github.com/):

```shell
gh attestation verify ArrowKeys-macOS.pkg --repo nauroman/arrowkeys
```

</details>

## Support ArrowKeys

ArrowKeys is free. If it saves you time, you can [leave a tip on Ko-fi](https://ko-fi.com/nauroman). It pays for the Apple developer membership and for time to keep ArrowKeys updated.

## Contributing

Suggestions and fixes are welcome in [Issues](https://github.com/nauroman/arrowkeys/issues). For a keyboard problem, include your system version, keyboard layout, the app where it happens, any other key remapping tools, and the order in which you press and release the keys. Please don't include private text.

## License

[MIT](LICENSE)
