# Свет комнат: посмотреть в окне и отрендерить

Как устроен свет и почему такие числа — `../blender-scenes.md` («Свет комнаты», «Свет
комнаты Джейн», «Свет кухни-гостиной», «Свет всей квартиры») и шапки скриптов. Числа по фазам — таблица `PHASES` в начале каждого скрипта.

Свет кадров **не живёт в сцене**: скрипты создают источники `rf_*` на время работы и убирают
их. Поэтому в обычном окне Blender комнаты тёмные — свет нужно включить скриптом.

## Свет в окне Blender — один переключатель

Свет включается **во всей квартире сразу**: что горит в эту фазу, то видно в любом кадре,
через двери и арку тоже (`apartment_light.py`, `../blender-scenes.md` «Свет всей квартиры»).
Нужна сцена, где материалы уже с узлом света `VN_Light` (`apartment_lit.blend` такая; свою
обновить — `palette-scene.md`).

1. Вкладка **Скриптинг**, в **Текстовом редакторе** **Открыть** → `tools/blockout/room_light_gui.py`.
2. Вверху файла три строки:
   - `PHASE` — `day`, `evening`, `night`, `morning` или `off`;
   - `CAMERA` — камера кадра: `frame_main`, `frame_pc` (герой), `frame_jane`, `frame_living_kitchen`, `frame_living_sofa`,
     `frame_corridor_entry`, `frame_corridor_room`; `""` — активная камера сцены. По камере
     берётся настройка кадра её комнаты (небо, отклик материалов, солнце);
   - `PC` — `on` или `off`: компьютеры героя и Джейн включены (экраны, их свет, подсветка системника) или выключены.
3. **Запустить скрипт** (`Alt+P`). Окно 3D переключится в шейдинг **Рендер** и покажет вид
   через камеру кадра. Двигать предметы и красить материалы можно и так: рендер обновляется
   сам. Колёсико и средняя кнопка мыши выводят из вида камеры, `Numpad 0` возвращает.
4. Другое время суток или другой кадр — поправить `PHASE` или `CAMERA` и запустить снова.
5. **Перед сохранением** — `PHASE = "off"` и запуск: убирает источники `rf_*`, возвращает
   абажуры, лампы ассетов и нейтральный свет материалов. Иначе лампы останутся в вашей сцене.

Из **Консоли Python** то же самое:

```python
import sys; sys.path.append(r"C:\PROJECTS\VN-netrunners\tools\blockout")
import apartment_light as A; A.gui("night", "frame_jane")
```

Убрать — `A.gui("off")`. После правки скриптов удобнее `room_light_gui.py`: он перечитывает их сам.

## Рендер кадров

Без окна, сцену скрипты не сохраняют. Кадры попадают в `assets/_source/blockout/renders/<место>/`: `room` — комната героя, `jane_room` — Джейн, `phone` — телефон, `city` — карта, `blockout` — обзорные кадры блокаута. В игре фоны и маски лежат так же по папкам мест: `assets/backgrounds/room/`, `assets/masks/room/`.

Комната героя (`room/room_<кадр>_<фаза>_pc_on.png` и `_pc_off.png`):

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b assets\_source\blockout\apartment_lit.blend --python tools\blockout\room_frames.py -- --phase evening --render main,pc
```

Ключи: `--phase` (`day`, `evening`, `night`), `--render` (`main`, `pc`), `--pc` (`on`, `off`,
`both` — по умолчанию оба состояния ПК), `--res 2560,1440`, `--samples 256`, `--grain 0.004`
(0 — без зерна). Для быстрой пробы: `--res 1280,720 --samples 16`.

Комната Джейн (`jane_room/jane_<кадр>_<фаза>.png`):

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b assets\_source\blockout\apartment_lit.blend --python tools\blockout\jane_frames.py -- --phase evening
```

В игру кадры попадают через `export_room_backgrounds.py` (копии в `assets/backgrounds/room/`).

## Камеры

Скрипты берут камеры по имени: `frame_main`, `frame_pc` (герой), `frame_jane`,
`frame_corridor_entry`, `frame_corridor_room`. Камеру, которой нет, скрипт ставит сам;
существующую не трогает — ракурс, подобранный руками, не сбивается. Двигать камеру:
выбрать её, `Numpad 0` — вид через неё, затем `N` → вкладка **Вид** → **Привязать камеру к
виду** и двигать вид мышью. После — снять галочку, иначе камера уедет при следующем движении вида.
