# Pulse

**A console-style shell for Windows 11 built for gamers.** Pulse gives your PC a controller-first home screen, a Mac-style dock, a Finder-style file manager, animated themes and one-click performance modes. It sits on top of Windows, or replaces the desktop entirely if you want.

> Original code and art. Pulse is *inspired by* the feel of a game-console home screen; it contains no Sony (or any other) assets and is not affiliated with or endorsed by any console maker.

## What you get

| Part | What it does |
|---|---|
| **Dashboard** | Full-screen home screen with Games / Media / Apps / Settings tabs. Auto-finds your Steam (all libraries) and Epic games with cover art, last played and play time. Works with a gamepad, keyboard or mouse. Spans every monitor; a second monitor becomes a companion screen (clock + selected game). |
| **Spotlight search** | `/` or `Ctrl+K` searches tiles, every installed program, your files and quick commands. Also does maths (`2*(3+4)`). |
| **Smart modes** | Home, Game, Work, Chill and Stream. A mode can switch the theme, Windows power plan, do-not-disturb, volume and free memory. Switches to Game mode automatically when a game starts and back when it closes. |
| **Game Boost** | Lists background apps and their RAM use; you tick what to close. It never touches Windows, shells, dev tools, Steam/Epic or a running game. |
| **Themes** | 10 animated backgrounds (Pulse Blue, Aurora, Synthwave, Matrix, Deep Ocean, Nebula, Ember, Sakura, Hyperspace, Liquid Glass) that flow across all your monitors. Drag tiles to reorder them. |
| **Dock** | Mac-style taskbar replacement: frosted glass, icons that grow under the pointer, running-app dots, pins you can edit. |
| **Pulse Files** | Finder-style file manager: icon / list / column views, tabs, quick look, drag and drop, Recycle Bin deletes. |
| **Shell switcher** | `Ctrl+Alt+S` turns the dashboard, dock and file manager on or off independently. |
| **Windows theme** | Optional, reversible tweak (dark mode, accent colour, tidier taskbar, wallpaper) that makes Windows itself match Pulse. |

## Requirements

- Windows 11 (developed and tested there; Windows 10 may work but is untested)
- Microsoft Edge (ships with Windows). The dashboard runs in an Edge app window
- Windows PowerShell 5.1 (ships with Windows)
- Node.js 18+ **only if you run from source**; the installer bundles its own
- A gamepad is optional. Xbox and DualSense-style pads work through the browser Gamepad API

## Install

### Option A: installer (easiest)

1. Download **`Pulse-Setup.exe`** from the [latest release](https://github.com/shade2363/PULSE/releases/latest).
2. Run it. It installs for your user only (no admin prompt) to `%LOCALAPPDATA%\Programs\Pulse`.
3. Pick your options: desktop shortcut, Start menu shortcut, start at sign-in, and (optional) use Pulse as your Windows shell.

> The installer is not code-signed, so Windows SmartScreen may warn you. Choose **More info -> Run anyway**, or build it yourself (see below).
> Uninstall from **Settings -> Apps**, or run `uninstall.ps1` from the install folder. It also restores the normal Windows shell.

### Option B: run from source

```powershell
git clone https://github.com/shade2363/PULSE.git
cd PULSE\dashboard
.\start-dashboard.cmd
```

This is the safe "try it" mode: nothing in Windows is changed, and you can close Pulse from its power menu (or `Alt+F4`).

## Using Pulse

**Controller:** D-pad / left stick moves, **X (A)** selects, **O (B)** goes back, **Options/Start** opens the power menu, **LB / RB** switch tabs, **Y** opens the Options menu, **X** opens Game Boost.

**Keyboard and mouse:** arrows + Enter + Esc, `F1` or `Tab` for the power menu, `/` or `Ctrl+K` for search. Click once to select a tile, again to launch.

| Hotkey | Action |
|---|---|
| `Ctrl+Alt+Home` / `Ctrl+Alt+P` / Guide button | Bring the dashboard back to the front |
| `Ctrl+Alt+S` | Open the shell switcher (dashboard / dock / file manager) |
| `/` or `Ctrl+K` | Spotlight search |

Launching any app or game drops the dashboard behind it, so what you launch opens on top and works normally.

Full feature guide, file manager shortcuts, modes and theming options: **[dashboard/README.md](dashboard/README.md)**.

### Make it your real Windows shell (optional)

```powershell
cd dashboard
.\install-shell.ps1      # per-user shell override; sign out and back in
.\uninstall-shell.ps1    # undo at any time
```

If you ever get stuck, press `Ctrl+Shift+Esc` -> **Run new task** -> `explorer.exe`, or boot into Safe Mode. If the taskbar stays hidden: `.\winctl.ps1 restore-taskbar`.

### Customise

- Add apps and media tiles in `config.json` (see the dashboard README).
- Edit pinned dock apps in `dock.json` (or right-click an icon).
- Edit what each mode does from **Settings -> Modes -> Edit modes...**
- These files are created on your machine and are not part of the repo, so updates never overwrite your setup.

## How it works

```
 Edge app window  <----  public/ (HTML + JS UI, animated backgrounds)
        |  localhost only, token-protected
 server.js  (Node.js, no dependencies; port 4777)
        |
 PowerShell helpers: winctl (window + hotkeys), dock, filemanager,
                     shellmenu / shellstate, boost, modectl, modehost, theme
```

- The UI is plain HTML/CSS/JS served by a dependency-free Node.js server bound to `127.0.0.1`. Every state-changing request needs a per-session token.
- Windows integration (multi-monitor sizing, hotkeys, dock, file manager, volume, power plans) is done with PowerShell and WPF.
- Everything is per-user (HKCU); nothing needs admin rights, and every system change has an undo.

## Build the installer yourself

```powershell
cd installer
.\build-installer.ps1 -Version 1.0.0     # produces installer\Pulse-Setup.exe (built with Windows' built-in IExpress)
```

The installer bundles `node.exe`, so end users do not need Node.js. Personal files (your games, layout, settings, browser profile) are never included.

## Status and known limitations

Pulse is young and built by one person. Honest list:

- Not fully tested yet: shell-mode replacement of the Windows desktop end to end, and real-game launches across every launcher.
- Libraries: Steam and Epic only. GOG, Xbox and Battle.net are not supported yet.
- Not built yet: Wi-Fi / battery indicators in the top bar, in-game quick-menu overlay, `Win+E` file manager takeover.
- Monitor layout is read at launch. Re-launch after changing displays.
- Windows only.

See [ROADMAP.md](ROADMAP.md) for where it is heading. Issues and ideas are welcome.

## License

[MIT](LICENSE). Pulse is not affiliated with Microsoft, Valve, Epic Games, Sony or any other trademark holder mentioned. Names are used only to describe compatibility.
