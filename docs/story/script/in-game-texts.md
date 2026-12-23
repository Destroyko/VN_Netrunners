Статус: **справка** (22.12.2026)

# Какие тексты сейчас в игре

Список для сверки, ведёт Claude. Какие сцены идут в игре и где их исходник. «В игре» не значит «утверждено»: статус
сцены — в первой строке её файла.

## Диалоги: реплики совпадают с исходником

Проверено 23.12.2026 скриптом `tools/check_script.py`: 292 реплики, расхождений нет.

| Сцена | Исходник | Файлы игры (`data/dialogues/`) |
| --- | --- | --- |
| Пролог, основной | [act0-intro-short.md](act0-intro-short.md) | `dlg_intro_short` |
| Пролог прежний, с медсестрой. Запускается только из консоли разработчика | [act0-intro.md](act0-intro.md) | `dlg_intro` |
| Знакомство с Джейн, ввод имени, пустая комната | [act1-jane-introduction.md](act1-jane-introduction.md) | `dlg_day1_meet`, начало `dlg_day1_room` |
| Вечер первого дня: ПК, флешка, возврат, сон, разговор по клику на Джейн | [act1-day1-jane-usb.md](act1-day1-jane-usb.md) | остальные `dlg_day1_*`, `dlg_talk_roommate` |
| День 2: звонок мамы | [act1-day2-mom-call.md](act1-day2-mom-call.md) | `dlg_day2_mom_call` |
| День 2: кухня | [act1-day2-jane-kitchen.md](act1-day2-jane-kitchen.md) | `dlg_day2_kitchen`, `dlg_day2_fridge_shy`, `dlg_day2_fridge`, `trigger_day2_kitchen_leave` |
| День 2: поиск работы | [act1-day2-job-search.md](act1-day2-job-search.md) | `dlg_day2_job_search` |
| День 2: пробежка | [act1-day2-jogging.md](act1-day2-jogging.md) | `dlg_day2_jog_idea`, `dlg_day2_jogging` |

Файлы `dlg_test*` — технические пробы, к сюжету не относятся.

## Сценарий есть, в игру ещё не перенесён

Дни 3–5: `act1-day3-first-shift.md`, `act1-day4-favour.md`, `act1-day5-last-shift.md`,
`act1-day5-night-talk.md`, а также `jane-optional-topics.md`.

## В игре заглушки

- **Письма подработки** (`data/mail/mail_job_*.json`) — старые тексты: пишет диспетчер, другие темы и порядок заявок.
  Новые письма от Max Miller лежат в сценариях дней 3–5, в игру не перенесены. Опираться на сценарий.
- **Письмо хозяина о просрочке аренды** (`data/mail/mail_rent_reminder.json`) — черновик без сцены в этой папке.
- **«Рано ещё спать.»** (первый день, `trigger_day1_no_sleep`) — временная мысль героя, в сценарии её нет.
- **Новости** (`data/news/*.json`) — шесть старых заглушек. Новые тексты в [news-first-week.md](news-first-week.md), в игру не
  перенесены.
