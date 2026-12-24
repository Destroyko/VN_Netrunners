Статус: **справка** (24.12.2026)

# Какие тексты сейчас в игре

Список для сверки, ведёт Claude. Какие сцены идут в игре и где их исходник. «В игре» не значит «утверждено»: статус
сцены — в первой строке её файла.

## Диалоги: реплики совпадают с исходником

Проверено 24.12.2026 скриптом `tools/check_script.py`: 248 реплик, расхождений нет.

| Сцена | Исходник | Файлы игры (`data/dialogues/`) |
| --- | --- | --- |
| Пролог | [act0-intro-short.md](act0-intro-short.md) | `dlg_intro_short` |
| Знакомство с Джейн, ввод имени, пустая комната | [act1-jane-introduction.md](act1-jane-introduction.md) | `dlg_day1_meet`, начало `dlg_day1_room` |
| Вечер первого дня: ПК, флешка, возврат, сон, разговор по клику на Джейн | [act1-day1-jane-usb.md](act1-day1-jane-usb.md) | остальные `dlg_day1_*`, `dlg_talk_roommate` |
| День 2: звонок мамы | [act1-day2-mom-call.md](act1-day2-mom-call.md) | `dlg_day2_mom_call` |
| День 2: кухня | [act1-day2-jane-kitchen.md](act1-day2-jane-kitchen.md) | `dlg_day2_kitchen`, `dlg_day2_fridge_shy`, `dlg_day2_fridge`, `trigger_day2_kitchen_leave` |
| День 2: поиск работы | [act1-day2-job-search.md](act1-day2-job-search.md) | `dlg_day2_job_search` |
| День 2: пробежка | [act1-day2-jogging.md](act1-day2-jogging.md) | `dlg_day2_jog_idea`, `dlg_day2_jogging` |
| День 5: не успел отключиться, арест | [act1-day5-caught.md](act1-day5-caught.md) | `dlg_day5_caught` |

Файлы `dlg_test*` — технические пробы, к сюжету не относятся.

## Письма, файлы и сообщения

| Что | Исходник | Файлы игры |
| --- | --- | --- |
| Приём на работу, заказы 1–6: письма, файлы, памятки, мысли героя | [act1-work-rewrite.md](act1-work-rewrite.md) | `data/mail/mail_job_*`, `data/nodes/node_job*`, `data/triggers/trigger_job_*`, `data/notes/` |
| Отказы и письмо о листовках, утро дня 3 | [act1-work-rewrite.md](act1-work-rewrite.md) | `data/mail/mail_reply_*`, `data/triggers/trigger_reply_*` |
| Договор, записки Даны и Оуэна, копии на сервере | [act1-jobs-missing-texts.md](act1-jobs-missing-texts.md) | `mail_job_offer`, `node_job1_*`, `node_job3_server` |
| Сообщение мамы с адресом школы, день 4 | [act1-day4-favour.md](act1-day4-favour.md) | `data/messages/msg_mom_school` (сам звонок — `dlg_day4_mom_call`) |
| Предупреждение Джейн и отсчёт | [act1-day5-night-talk.md](act1-day5-night-talk.md) | `data/messages/msg_job6_*` |

## Сценарий есть, в игру ещё не перенесён

- Ночной разговор на кухне — [act1-day5-night-talk.md](act1-day5-night-talk.md).
- Повторные пробежки — [день 3](act1-day3-first-shift.md) и [день 5](act1-day5-last-shift.md).
- Темы для разговора с Джейн — [jane-optional-topics.md](jane-optional-topics.md).

## В игре заглушки

- **Письмо хозяина о просрочке аренды** (`data/mail/mail_rent_reminder.json`) — черновик без сцены в этой папке.
- **«Рано ещё спать.»** (первый день, `trigger_day1_no_sleep`) — временная мысль героя, в сценарии её нет.
- **Новости** (`data/news/*.json`) — старые заглушки. Новые тексты в [news-first-week.md](news-first-week.md), в игру не
  перенесены.
