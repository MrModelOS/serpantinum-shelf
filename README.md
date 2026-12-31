# Shelf for Serpantinum

Drag files from different folders to the Shelf tab. By default, it’s halfway down the right edge of the screen. Bring the files close to the tab to open Shelf. Pull the group out to send the files together, or right-click it to make a ZIP. Shelf also takes text, web links and images. Removing an item never deletes the original.

![Shelf with two photos selected in the third stack and a photo preview](preview.png)

## Install

Requires Serpantinum 2.8.3 or later. To install from this repository and open Shelf on the focused monitor:

```sh
serpantinum plugin install MrModelOS/serpantinum-shelf
serpantinum plugin ipc mrmodel.shelf reveal
```

## Set up the tab

Open **Settings → Plugins → Shelf**. Drag the sample file to the selected edge in the preview, or click it for a demonstration. Nothing is added to your stacks.

Choose the left or right **Screen edge**. **Vertical position** moves the tab from the top of the available space (0) to the bottom (100), with 50 in the middle. The outer edge is reserved for Quick Actions. Shelf hides on monitors with a fullscreen app.

- **Empty tab → Auto** hides the tab until you start dragging. If drag detection is off or unavailable, the tab stays visible so you can still drop items on it.
- **Empty tab → Always visible** keeps the tab on screen even when all stacks are empty. You can still use both gestures.

As long as any stack has items, the tab stays visible in either mode.

Scroll over the tab to browse, drag an item straight from it or click to open the full shelf. Pin it to keep it open on that monitor. Use **+** for another stack. Scroll over the numbered strip to switch stacks.

Click files to select a subset. Drag a selected row or the group to take that selection. Right-click for actions. **Undo** restores the last removal for five seconds, unless you add something to that stack first.

**Temporary by design:** stacks live in memory until the plugin or shell reloads. Files are references, not backups. ZIPs are created in the plugin’s runtime directory (`mrmodel.shelf/archives`); drag a copy somewhere permanent before logging out. ZIP accepts local files and folders, not symlinks or special files.

## Optional tools and permissions

Edge drops and drag-out work without plugin permissions. Shelf only accepts transfers that allow copying. A source must offer usable data; a broken desktop file-transfer portal can prevent file drops.

- **Clipboard:** copy text, links and paths with `wl-copy`. Shelf never reads clipboard history. With **exec** it passes the text on stdin and shows a checkmark after `wl-copy` succeeds. Otherwise it uses the shell’s clipboard API.
- **Exec:** `python3` for ZIP and `ski` for **Show in Ski**. Neither is needed to move items between applications.
- **Compositor + exec:** optional gestures require Hyprland with Lua (tested on 0.57.2), `hyprctl` and Python 3.8+.

## Gestures

Turn either gesture on or off independently in Shelf settings:

- **Show tab when dragging** reveals the tab or widens it if it’s already visible.
- **Shake to summon Shelf** brings a drop target to the pointer. While dragging, make two quick changes of direction, for example right, left, right. Raise **Sensitivity** for smaller movements or lower it if you trigger the gesture by accident.

The status in Shelf settings shows which gestures are ready. If permissions are missing, grant the ones listed (`exec`, `compositor` or both). If startup fails, check that `python3` and `hyprctl` are on your PATH. If Hyprland rejects the mouse bindings, check that your session supports Lua and `hyprctl eval`. Then click **Retry**.

The gesture helper uses `hyprctl eval` to register temporary, non-consuming mouse bindings. It samples movement only while the left button is down. A brief Wayland target checks for files, links, text or images that allow copying. Payloads are requested only on drop. Shelf does not edit compositor files or contact a server.

## По-русски

Для Shelf нужен Serpantinum 2.8.3 или новее. Перетащите файл к вкладке полки. По умолчанию она находится посередине правого края экрана. Сам край остаётся для быстрых действий. Полка скрывается на экране с полноэкранным приложением.

Соберите файлы из разных папок, выделите нужные кликом и потяните за любую отмеченную строку. Через правую кнопку можно создать ZIP. Полка также принимает ссылки, текст и изображения.

Листайте мини-полку колёсиком, откройте её кликом. Кнопка **+** создаёт стопку, колесо над номерами переключает стопки. Крестик убирает запись с полки, не удаляя оригинал. На отмену есть пять секунд, пока вы не добавили новую запись в эту стопку.

Стопки очищаются при перезагрузке плагина или оболочки. Архивы хранятся до конца сеанса — сохраните нужные в другую папку. Для ZIP нужен Python 3, для копирования — `wl-copy`, для показа файла в Ski — `ski`. Полка не читает историю буфера обмена.

### Вкладка и предпросмотр

Откройте **Настройки → Плагины → Shelf**. В области предпросмотра потяните значок файла к выбранному краю или нажмите на него, чтобы посмотреть пример. В стопки ничего не добавится.

Выберите левый или правый край экрана. Ползунок **«Положение по вертикали»** перемещает вкладку от верхней границы доступной области (0) до нижней (100). Значение 50 ставит вкладку посередине.

- **Пустая вкладка → Авто** — вкладка скрыта до начала переноса. Если распознавание перетаскивания выключено или недоступно, вкладка остаётся видимой. Перетаскивайте файлы прямо на неё.
- **Пустая вкладка → Всегда видна** — вкладка остаётся на экране, даже когда все стопки пусты. Оба жеста по-прежнему можно использовать.

Пока хотя бы в одной стопке есть записи, вкладка видна в обоих режимах.

### Жесты

В настройках полки каждый жест можно включить или выключить отдельно:

- **«Показывать вкладку при переносе»** — в начале переноса вкладка появляется или становится шире. Поднесите к ней файл, чтобы открыть полку.
- **«Вызов полки встряхиванием»** — дважды быстро смените направление, например вправо-влево-вправо. У курсора появится карман для файла. Повысьте **«Чувствительность»**, чтобы хватало короткого движения, или снизьте её, если жест срабатывает случайно.

В настройках видно, какие жесты работают и каких разрешений не хватает. Выдайте полке указанные разрешения (`compositor`, `exec` или оба). Для жестов нужен Hyprland с Lua, `hyprctl` и Python 3.8 или новее. Если жесты не запускаются, проверьте, доступны ли `python3` и `hyprctl` в `PATH`. Если Hyprland отклоняет привязки мыши, проверьте поддержку Lua и `hyprctl eval` в текущем сеансе. Затем нажмите **«Повторить»**. Конфигурация Hyprland на диске не меняется.

## Local checks

```sh
serpantinum plugin validate "$PWD"
node tests/shelf.cjs
lua tests/test_shelf_shake.lua
python3 -B -m unittest discover -s tests -p test_shelf_archive.py
```

[AGPL-3.0-or-later](LICENSE)
