Статус: обсуждается

# Звук и музыка

- **Звуки:** бесплатные ассеты — клики мыши, клавиатура, гул ПК, уведомления, звуки ОС, улица.
- **Эмбиент и музыка:** бесплатные или по лицензии с указанием автора.
- **Где какой звук нужен** — список мест: `sound-list.md`.

## Правила по лицензиям

- Берём только то, что разрешено в коммерческой игре (игра может пойти в Steam): CC0, CC-BY и аналоги.
- **Не берём** лицензии «только некоммерческое использование» (CC-BY-NC) — потом придётся всё менять.
- Каждый файл сразу вносим в таблицу ниже. Из неё собираются титры.

## Где искать (проверять лицензию у каждого файла)

- Kenney.nl — звуки интерфейса, CC0.
- Freesound.org — у каждого звука своя лицензия, смотреть отдельно.
- OpenGameArt.org — звуки и музыка, лицензия у каждого файла.

## Реестр файлов

| Файл в игре | Что это | Автор | Источник (ссылка) | Лицензия | Нужно указать в титрах |
| --- | --- | --- | --- | --- | --- |
| `assets/audio/sfx_ui_click.wav` | Щелчок интерфейса | Собран своим скриптом | `tools/audio/voice_samples.py` | Своё | Нет |
| `assets/audio/sfx_text_tick.wav` | Стук набора текста | Собран своим скриптом | `tools/audio/voice_samples.py` | Своё | Нет |
| `assets/audio/sfx_mouse_click_1.wav`, `_2`, `_3` | Щелчок мыши на столе ПК: три нажатия клавиш, по звуку как мышь | Joseph SARDIN | bigsoundbank.com/slow-imac-keyboard-s1730.html | CC0 | Нет |
| `assets/audio/sfx_pc_run.wav` | Запуск ПК (2,8 с) и гул по кругу (36 с), сведено из четырёх записей | kyles; VKProduktion; FOSSarts; Joseph SARDIN | freesound.org/people/kyles/sounds/453818, freesound.org/people/VKProduktion/sounds/344974, freesound.org/people/FOSSarts/sounds/740546, bigsoundbank.com/computer-2-ventilation-s0126.html | CC0 (страницы проверены 24.12.2026) | Нет |
| `assets/audio/sfx_pc_beep.wav` | Писк проверки железа | Собран своим скриптом | `tools/audio/sfx_samples.py`, `06a` | Своё | Нет |
| `assets/audio/amb_ward.wav` | Писк аппаратуры в палате, по кругу | Собран своим скриптом | `tools/audio/sfx_samples.py`, `21a` | Своё | Нет |
| `assets/audio/music_credits.ogg` | Титры, **пробный**: первые 87 с трека Synthwave (remaster) из Retro Synthwave Music Pack, конец приглушён, WAV пережат в OGG | Swarajthegreat | swarajthegreat.itch.io/retro-synthwave-music-pack | CC0 (по странице пака, 24.12.2026) | Не обязательно, указываем. Музыка создана с помощью ИИ (подтвердил автор) — для Steam указать в анкете |
