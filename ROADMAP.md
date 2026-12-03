# Pulse roadmap

Goal: a PC Linux distro that boots the normal desktop and also has a console-style "big screen" mode that works as a full console dashboard.

## What is in this folder
- `PS5UPDATE.PUP` (1.23 GB): Sony's signed and encrypted PS5 firmware.
- SteamOS: **not present**. Needs downloading (see below).

## Reality check on the PS5 firmware
- It is an encrypted, signed package for PS5 hardware (custom AMD APU, secure boot chain, FreeBSD-derived kernel). It cannot boot or run on a PC.
- The UI inside it is Sony's proprietary code and assets. Getting at it means breaking the encryption, which is circumvention and which I won't help with.
- Conclusion: build an **original, PS5-inspired** dashboard. Same feel (horizontal game row, big tiles, blurred backgrounds, sounds, controller-first), but our own code and assets.

## Architecture
Base: Arch-based SteamOS 3 (Valve's open components) or Bazzite (immutable, Fedora, SteamOS-like gaming mode). Bazzite is the easier base for a PC; SteamOS 3 recovery images target Steam Deck hardware first.

Two sessions at login (selectable in the display manager, or auto-boot into big screen):
1. **Desktop session**: KDE Plasma (stock).
2. **Pulse session**: Gamescope compositor, with our dashboard as the shell (like Steam's gamescope-session, but ours).

Dashboard shell (the main thing we write):
- Qt/QML or Tauri/Web (Svelte) fullscreen app, controller-first (SDL gamepad input).
- Game library: Steam, Heroic (Epic/GOG), Lutris, emulators, native apps, via launchers' local data.
- Media hub, settings (Wi-Fi, Bluetooth, audio, display, controllers, users), power menu, notifications, trophies/achievements overlay.
- Game launch inside Gamescope, plus an in-game quick menu overlay (Steam's overlay for Steam titles).

"Full native support" means: Steam/Proton for Windows games, native Linux games, Flatpak apps, controller (DualSense) support via hid-playstation (already in the kernel), Bluetooth, HDR/VRR via Gamescope.

## Phases
0. Environment: Linux dev VM or spare disk, private git repo, this ROADMAP.
1. Base image: install Bazzite/SteamOS on a test machine or VM, confirm Gamescope session boots.
2. Dashboard prototype: fullscreen controller-navigable home screen with a static game row.
3. Library integration: Steam + Heroic + Lutris scanning, launching, cover art.
4. System panels: network, audio, Bluetooth, display, power, users.
5. Overlay and in-game menu, notifications, trophies.
6. Polish: boot animation, sounds, themes, dynamic backgrounds.
7. Packaging: custom ISO/image build (mkarchiso or Bazzite's image build), auto-update.

## Decisions made
- Base: **Bazzite** (decided 2026-12-02).

## Decisions needed
- Where to develop: Linux VM on this Windows PC, or a spare PC or drive for real hardware.
- UI stack: QML (Qt) vs Web (Tauri/Svelte).
- GPU of the target PC (AMD is smoothest; NVIDIA works but needs care with Gamescope).
