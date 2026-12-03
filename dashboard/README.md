# Pulse dashboard (Windows)

A console-style, controller-first home screen for Windows. Original code and art, no Sony assets.

## Try it (safe, nothing changes in Windows)
Double-click `start-dashboard.cmd`. It starts the local service and opens the dashboard fullscreen in Edge kiosk mode.

- **Controller:** D-pad or left stick moves, X (A) selects, O (B) goes back, Options/Start opens the power menu, LB/RB switch tabs.
- **Keyboard:** arrows, Enter, Esc, F1 or Tab for the power menu.
- **Desktop tile (Apps tab):** minimises the dashboard so you can do normal desktop work.
- **Back to the dashboard:** click the small **Pulse Dashboard** pill at the top-centre of the desktop, or press **Ctrl+Alt+Home** (or **Ctrl+Alt+P**, or the controller Guide/PS button).
- **Close it:** Power menu -> Close Dashboard (or Alt+F4).

## Multiple monitors
`start-dashboard.cmd` opens one borderless window across ALL monitors. The main console-style UI sits on the primary monitor.
The other monitor is a companion screen (big clock, and the selected game's cover and details). The animated background
flows across both. A watchdog in the hotkey helper re-applies the sizing if Windows or Edge undoes it.
Monitor positions are read at launch, so re-launch after changing your display layout.

## Shell switcher (hotkey menu)
Press **Ctrl+Alt+S** (changeable) from anywhere to open the Pulse Shell menu. Three switches, each independent:
1. **Main shell** - the Pulse dashboard. Off closes it and you are on the normal desktop.
2. **Taskbar** - the Mac-style dock (`dock.ps1`). On starts the dock and hides the Windows taskbar; off removes the dock and brings the Windows taskbar back exactly as it was.
3. **File Explorer** - on: the dock's Files icon and the dashboard's Files tile open Pulse Files (the Finder-style file manager) instead of Windows Explorer. Off: Windows Explorer.
Keys **1 / 2 / 3** toggle. **Change** next to the hotkey lets you press a new combo; it refuses combos Windows or another app already uses.
State is in `shell.json`. If the taskbar is ever stuck hidden: `powershell -File winctl.ps1 restore-taskbar`.
Dock: pinned apps are in `dock.json` (right-click an icon for Open / Close / Keep in Dock / Remove / Quit Dock). It hides itself while the dashboard or a fullscreen game is in front.
## Pulse Files (file manager)
`filemanager.ps1` - Finder-style window: traffic-light buttons, sidebar (Favorites and drives), Back/Forward, icon and list views, search, status bar.
Mac-style drawn icons, image thumbnails and real app icons. Keys: Enter open, Backspace / Alt+Left back, Alt+Right forward, Alt+Up enclosing folder,
Space quick look, F2 rename, Delete to Recycle Bin (recoverable), Ctrl+C / X / V, Ctrl+Shift+N new folder, Ctrl+F search, Ctrl+1 / Ctrl+2 / Ctrl+3 views (icons, list, columns), Ctrl+Shift+. hidden files.
Run directly: `powershell -STA -File filemanager.ps1 [-Path C:\folder]`. Right-click for the context menu. Column view: click a folder to open the next column, a file shows a preview; Left/Right arrows move between columns. Tabs: Ctrl+T new tab, Ctrl+W close, Ctrl+Tab / Ctrl+Shift+Tab switch, middle-click a folder or use the + button; each tab keeps its own folder, history and view. Drag and drop: drag files onto a folder, a sidebar entry or a tab to move them (same drive) or copy them (other drive, or hold Ctrl); drag out to other apps, or in from Explorer. Not yet: Win+E takeover.
## Windows over the dashboard
Launching anything (Discord, a game, an app) drops the dashboard behind other windows, so the launched window opens
on top and works normally (calls, Go Live, etc). Get the dashboard back with Ctrl+Alt+Home, Ctrl+Alt+P or the Guide button.
The Discord tile (when Discord is installed) restores or starts Discord.

## Game Boost and Options
- Lightning-bolt icon in the top bar (or **X** on the pad / **B** key): lists background apps and big apps with their RAM use. Background apps come pre-ticked, big apps unticked; you tick what to close, press **Boost now**, and it closes them politely (save first), then trims memory. It never touches anything in C:\Windows, shells/terminals/dev tools, Steam/Epic, or a running game, and only offers apps from its own scan.
- The **...** button next to Play (or **Y** on the pad / **O** key): Play, open install folder, store page, Game Boost.

## Mouse
Click tabs, icons, tiles (click once to select, again to launch), Play and the power menu; the wheel scrolls the row.
The pointer hides itself after a few idle seconds.

## What it shows
- **Games:** your installed Steam games (all libraries, cover art, last played and play time) and Epic games.
- **Media:** YouTube, Twitch, Netflix, Disney+, Prime Video, Spotify as Edge app windows. Add more in `config.json`: `{ "media": [ { "name": "Plex", "url": "https://app.plex.tv" } ] }`
- **Apps:** Desktop, Files, Browser, Terminal, Task Manager. Add your own in `config.json`:
  `{ "apps": [ { "name": "Discord", "path": "C:\\path\\Discord.exe", "sub": "Chat" } ] }`
- **Settings:** shortcuts into Windows Settings (network, controllers, screen, sound, storage, update).

## Make it your real shell (optional, only when you are happy with it)
Nothing here has been applied. When you want it:
1. `powershell -File install-shell.ps1` (sets a per-user shell override), then sign out and in.
2. Undo any time: `powershell -File uninstall-shell.ps1`. If you get stuck: Ctrl+Shift+Esc -> Run new task -> `explorer.exe`, or boot Safe Mode.
In shell mode the Desktop tile starts explorer.exe, which becomes your taskbar and desktop.

## Not done / not tested yet
- Not tested: real kiosk launch, a real game launch, the Ctrl+Alt+Home hotkey end to end, and shell mode itself.
- Missing: GOG/Xbox/Battle.net libraries, Epic cover art, Wi-Fi/battery in the top bar, trophies, a quick-menu overlay while in a game.

## Files
`server.js` local service (localhost only, token-protected) | `public/` UI | `winctl.ps1` hide/show/hotkey | `pulse-shell.cmd` shell entry.


## Windows theme

make Windows itself match Pulse (dark mode, blue accent on window title bars, file extensions shown, Task View / Widgets / search buttons hidden, Pulse wallpaper). Per-user only (HKCU), fully reversible.

```powershell
.\theme.ps1 -Action status          # what would change
.\theme.ps1 -Action apply -DryRun    # preview, changes nothing
.\theme.ps1 -Action apply            # apply (saves your old settings to theme-backup.json first)
.\theme.ps1 -Action restore          # put everything back
```
Options: `-Accent '#RRGGBB'`, `-NoWallpaper`, `-NoTaskbarTweaks`. Taskbar button changes may need an Explorer restart or sign-out to show.


## Themes and tile layout

Settings > Themes picks one of 10 animated backgrounds (Pulse Blue, Aurora, Synthwave, Matrix, Deep Ocean, Nebula, Ember, Sakura, Hyperspace, Liquid Glass); the background changes live as you move through the list and Back/Cancel restores your current one. Tiles: drag a tile to reorder it, or drop it on the Games / Media / Apps tab to move it there; with a controller use Options (...) > Move tile. The layout is saved in `layout.json` (delete it to reset); hidden tiles are in `hidden.json`.


## Spotlight search

Press `/` or Ctrl+K (or the search button) to search tiles, every installed program (Start menu apps, including Store apps), your Desktop/Documents/Downloads/Pictures/Videos/Music files, and quick commands (boost, themes, sleep...). Type maths like `2*(3+4)` for an answer, or pick 'Search the web'. With a controller an on-screen keyboard appears: d-pad to move, A to type, X to delete, B to close.

The dashboard is a normal full-screen window, not 'always on top', so any program opened from anywhere appears over it.

## Smart modes
Pick a mode in **Settings > Modes**, in the Control Center, or by typing e.g. "Work mode" in Spotlight. A mode can change: the theme, the Windows power plan, notifications (do not disturb), the speaker volume, and free up memory (it never closes your apps by itself).

- **Home** (nothing forced), **Game** (high performance, no pop-ups, memory freed), **Work**, **Chill**, **Stream**. "Edit modes..." lets you change what each one does.
- When a mode leaves a setting alone, Pulse puts back what you had before it first changed it (for example your own power plan).
- **Auto-switch**: when a game from your Games tab starts, Pulse switches to Game mode, and goes back to the previous mode when the game closes. Turn it off in the Modes menu. For one game, use Options (...) > "Game mode..." to pick a different mode for it.
- A small badge in the top bar shows the active mode when it is not Home.
- Files: `modes.json` (your choices), `modectl.ps1` (volume), `modehost.ps1` (game watcher), `gameroots.json` (written by the server).
