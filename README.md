# HiDPI Dock

A bottom dock for Omarchy that shows pinned apps and open windows on each display. Icons render at the display’s pixel density. The dock uses the active theme’s colors and reserves space for itself.

![HiDPI Dock with six pinned applications on a 2× display](preview.png)

## Install

```sh
omarchy plugin add https://github.com/acr-sed/omarchy-hidpi-dock.git --enable
```

Requires Omarchy with its Quickshell-based shell, a Wayland session with layer-shell and foreign-toplevel support, Python 3 (standard library), `uwsm-app` (uwsm) and `gtk-launch` (gtk3).

## Use the dock

Open an app from your usual launcher to see it in the dock. Right-click its icon and select **Im Dock behalten** to pin it. The dock menus are in German.

| Action | Result |
| --- | --- |
| Click an icon | Launch a pinned app, focus its only window, or pick from its open windows by title. |
| Middle-click | Ask the app to open another instance. |
| Right-click | Pin or unpin the app, launch it, or choose a window to close. |
| Right-click → **Auf freiem Arbeitsbereich öffnen** | On Lua-based Hyprland, open the app as the only tiled window on the first unused numbered workspace and switch to it. The dock and bar stay visible. For running apps, choose a new window or an existing window by title. Apps that reuse their only window can be moved by choosing its title. |
| Drag an icon horizontally | Reorder the dock. Pinned apps keep their relative order after login. |

Dots below an icon show up to three open windows. The accent color marks the active app. Pins are saved to `~/.config/omarchy/dock-pinned`, one desktop entry ID per line. The plugin reads installed desktop entries and local icon directories. It writes the pins file when you change pins or their order.

For Spotifast and Spotify, the right-click menu also offers **Play/Pause**, **Zurück** and **Nächstes Lied**. The dock uses the matching MPRIS player. For the Spotify web app on Hyprland it can also send playback shortcuts to the Spotify window. Controls are dimmed while unavailable.

Icons come from desktop entries, locally installed artwork and Chromium-based PWA manifests. When a web app has no usable local icon, the dock requests `/favicon.ico` and, if needed, `/apple-touch-icon.png` from its HTTPS origin. A colored monogram identifies apps whose artwork is unavailable.

## Remove

```sh
omarchy plugin remove alexander.dock
```

Your pins remain in `~/.config/omarchy/dock-pinned` for a future installation.

## License

HiDPI Dock is available under the [MIT License](LICENSE).
