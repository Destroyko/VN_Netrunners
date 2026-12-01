# Работа в Blender: инструкции

Пошаговые инструкции для работы руками в Blender: что открыть, что нажать, какой скрипт
запустить. Зачем всё устроено именно так (стиль, палитра, свет, маски) — в `../blender-scenes.md`.

Названия кнопок и меню — как в **русском интерфейсе Blender 5.3**. Они взяты из словаря
переводов самого Blender (`bpy.app.translations`), а не переведены на глаз. Если пункт
меню в Blender не переведён, он записан по-английски, как его видно на экране.

| Файл | Когда открывать |
| --- | --- |
| [libraries.md](libraries.md) | один раз подключить библиотеки; брать материалы палитры и вещи из браузера ассетов |
| [palette-scene.md](palette-scene.md) | после правки палитры или шейдера обновить сцену; перевести чужие материалы на палитру |
| [light.md](light.md) | посмотреть свет комнаты в окне Blender; отрендерить кадры комнат |
| [scene-check.md](scene-check.md) | перед рендером: дубли, тяжёлые модели, порядок коллекций |
| [clothes.md](clothes.md) | сделать вещь в библиотеке одежды и поставить её в комнату |

Скрипты блокаута и их ключи — `tools/blockout/README.md`.

## Что где лежит

Папка `assets/_source/blockout/` не в git (кроме `apartment_detail.blend`): сцены большие,
а истина — в скриптах `tools/blockout/`.

- `apartment_lit.blend` — **рабочая сцена**: квартира со светом, вид из окна, камеры кадров.
  Скрипты из `tools/blockout/` запускаются на ней.
- `apartment_detail.blend` — прежняя детальная сцена блокаута, лежит в git.
- `renders/` — кадры, которые делают скрипты (`room_frames.py`, `jane_frames.py`); игра берёт
  копии из `assets/backgrounds/<место>/` (`export_room_backgrounds.py`).
  Кадры разложены по папкам мест: `renders/room/`, `renders/jane_room/`, `renders/phone/`,
  `renders/city/`, `renders/blockout/`.
- `assets/`, `_library/` — скачанные модели и материалы.
- `old_scenes/` — копии сцены перед крупными правками и прежние сцены.
- `old_checks/` — картинки старых проверок.

Библиотеки ассетов (в git): палитра материалов — `assets/_source/palette_library/`
(«VN Palette»), одежда и вещи — `assets/_source/props_library/` («VN Props»).

## Как запускаются скрипты

**Без окна** — из PowerShell, Blender открывает файл, делает своё и закрывается:

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b assets\_source\blockout\apartment_lit.blend --python tools\blockout\<скрипт>.py -- <ключи>
```

**В открытом Blender** — вкладка **Скриптинг**, в **Текстовом редакторе** **Открыть** → файл
скрипта → **Запустить скрипт** (`Alt+P`). Либо одной строкой в **Консоли Python** той же вкладки:

```python
exec(open(r"C:\PROJECTS\VN-netrunners\tools\blockout\<скрипт>.py", encoding="utf-8").read(), {"bpy": bpy})
```

Скрипт, запущенный в открытом Blender, меняет открытую сцену, но не сохраняет её:
сохраняете вы, `Ctrl+S`.

## Частые названия

| В английских уроках | В русском Blender |
| --- | --- |
| Edit → Preferences | Правка → Настройки |
| File Paths → Asset Libraries | Пути к файлам → Библиотеки ассетов |
| Import Method: Link / Append / Append (Reuse Data) | Метод импорта: Связать / Добавить / Добавить (повторно использовать данные) |
| Asset Browser, Current File | Браузер ассетов, Текущий файл |
| Mark as Asset / Clear Asset | Отметить как ассет / Очистить ассет |
| Shading, Scripting (вкладки) | Шейдинг, Скриптинг |
| Text Editor, Open, Run Script | Текстовый редактор, Открыть, Запустить скрипт |
| Viewport Shading: Solid / Material Preview / Rendered | Шейдинг вьюпорта: Сплошной / Предпросмотр материала / Рендер |
| Render Properties → Color Management → View Transform → Standard | Настройки рендера → Управление цветом → View Transform → Стандартный |
| Modifier Properties, Add Modifier | Настройки модификаторов, Добавить модификатор |
| Decimate: Collapse / Planar, Ratio, Angle Limit | Упростить: Свернуть / Планарно, Соотношение, Ограничение угла |
| Bevel, Segments | Фаска, Сегменты |
| Subdivision Surface, Levels Viewport | Подразделение поверхности, Уровни - Вьюпорт |
| Physics Properties: Cloth, Collision | Настройки физики: Ткань, Столкновение |
| Quality Steps; Collisions → Object Collisions → Distance | Шаги качества; Столкновения → Столкновения с объектами → Расстояние |
| Shape → Pin Group | Форма → Группа закрепления |
| Vertex Groups, Assign | Группы вершин, Назначить |
| Mesh → Plane; Object Mode / Edit Mode | Меш → Плоскость; Объекты / Редактирование |
| Mirror (модификатор), Subdivide, Bridge Edge Loops | Зеркало, Подразделить, Связать петли рёбер мостом |
| Apply; Apply → All Transforms | Применить; Применить → Все типы трансформаций |
| Proportional Editing | Пропорциональное редактирование |
| Move to Collection, New Collection | Переместить в коллекцию, Новая коллекция |
