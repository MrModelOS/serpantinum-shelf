# Shelf for Serpantinum

Drag files from different folders to the **middle of the right screen edge**. Pull the group out to send the files together, or right-click it to make a ZIP. Shelf also takes text, web links and images. Removing an item never deletes the original.

![Shelf with two photos selected in the third stack and a photo preview](preview.png)

## Install

Requires Serpantinum 2.8.0 or later. To install from this repository and show the empty shelf:

```sh
serpantinum plugin install MrModelOS/serpantinum-shelf
serpantinum plugin ipc mrmodel.shelf reveal
```

You can switch edges in **Settings → Plugins → Shelf**. Scroll over the small tab to browse, drag an item straight from it or click to open the full shelf. Pin it to keep it open on that monitor. Use **+** for another stack. Scroll over the numbered strip to switch stacks.

Click files to select a subset. Drag a selected row or the group to take that selection. Right-click for actions. **Undo** restores the last removal for five seconds, unless you add something to that stack first.

**Temporary by design:** stacks live in memory until the plugin or shell reloads. Files are references, not backups. ZIPs are created in the plugin’s runtime directory (`mrmodel.shelf/archives`); drag a copy somewhere permanent before logging out. ZIP accepts local files and folders, not symlinks or special files.

## Optional tools and permissions

Edge drops and drag-out work without plugin permissions. Shelf only accepts transfers that allow copying. A source must offer usable data; a broken desktop file-transfer portal can prevent file drops.

- **Clipboard:** copy text, links and paths with `wl-copy`. Shelf never reads clipboard history. With **exec** it passes the text on stdin and shows a checkmark after `wl-copy` succeeds. Otherwise it uses the shell’s clipboard API.
- **Exec:** `python3` for ZIP and `ski` for **Show in Ski**. Neither is needed to move items between applications.
- **Compositor + exec:** optional gestures on Hyprland with Lua (tested on 0.57.2), `hyprctl` and Python 3.8+. Start dragging to reveal a tab, or change direction twice quickly to bring a drop target to the pointer. Each gesture can be disabled independently.

The gesture helper uses `hyprctl eval` to register temporary, non-consuming mouse bindings. It samples movement only while the left button is down. A brief Wayland target checks the offered formats, not the contents; links offered as URIs may also show the tab. Payloads are requested only on drop. Shelf does not edit compositor files or contact a server.

## По-русски

Перетащите файл к середине правого края экрана. Соберите файлы из разных папок, выделите нужные кликом и потяните за любую отмеченную строку. Через правую кнопку можно создать ZIP. На полку также можно положить ссылку, текст или изображение.

Листайте мини-полку колёсиком, откройте её кликом. Кнопка **+** создаёт стопку, колесо над номерами переключает стопки. Крестик убирает запись с полки, не удаляя оригинал. На отмену есть пять секунд, пока вы не добавили новую запись в эту стопку.

Стопки очищаются при перезагрузке плагина или оболочки. Архивы хранятся до конца сеанса — сохраните нужные в другую папку. Для ZIP нужен Python 3, для копирования — `wl-copy`, для показа файла в Ski — `ski`. Полка не читает историю буфера обмена.

В **Настройки → Плагины → Shelf** можно поменять край и отключить жесты по отдельности. На Hyprland с Lua, `hyprctl`, Python 3.8+ и разрешениями `compositor` и `exec` при переносе появляется выступ. Дважды быстро смените направление, чтобы вызвать карман у курсора. Конфигурация Hyprland на диске не меняется. На других композиторах и без разрешений перетащите файл прямо к краю экрана.

## Local checks

```sh
serpantinum plugin validate "$PWD"
node tests/shelf.cjs
lua tests/test_shelf_shake.lua
python3 -B -m unittest discover -s tests -p test_shelf_archive.py
```

[AGPL-3.0-or-later](LICENSE)
