Статус: живой реестр — пополняется по ходу

# Метки имён

Решено 25.11.2026 (разработчик). Пока имена компаний, корпораций и персонажей не придуманы, в
текстах стоят **метки**. Имя выбирается потом один раз, и искать, где оно упоминалось, не нужно.

## Как писать

| Где | Как | Пример |
| --- | --- | --- |
| Документы (`docs/`) | метка в обратных кавычках | `name_company_1` прислала заявку |
| Данные: просто имя | `{метка}` — подставится из `data/names.json` | `"Привет от {name_curator}"` |
| Данные: имя с выделением и подсказкой | `[[id]]` — статья из `data/notes/`, у которого `title` равен `{метка}` | `"Ты теперь в [[company_1]]"` |

Выделение цветом и подсказка при наведении — тот же механизм, что у названий программ
(`../tech/dialogue-format.md`, «Термины с подсказкой»). Само имя хранится только в
`data/names.json`; глоссарий ссылается на него подстановкой.

## Виды меток

| Префикс | Что |
| --- | --- |
| `name_company_N` | обычные компании, фирмы, бренды |
| `name_corp_N` | крупные корпорации |
| `name_group_N` | хакерские группы |
| `name_npc_side_N` | второстепенные персонажи, сайды |
| `name_media_N` | издания и новостные сайты |
| `name_event_N` | события мира, если у них будет своё название |
| `name_<роль>` | постоянные персонажи по роли: `name_roommate`, `name_curator` |
| `name_nick_<роль>` | ник персонажа в группе: `name_nick_roommate` |

Номер не несёт смысла — это просто следующий свободный.

## Культура имён

Решено 26.11.2026 (разработчик): имена — **американского типа** (Джейн), не славянские и не
японские. Остальные персонажи города — в той же культуре. Ники в группе — **игровые**, как у настоящих игроков.

### Правила ников (разработчик, 26.11.2026)

- **Не про хакинг и не про образ жизни в лоб.** Если у всех ники «про ночь, тишину и консоль»,
  это выглядит придуманным. Настоящий ник часто случаен: любимая еда, питомец, персонаж игры,
  шутка, слово, которое когда-то понравилось.
- **Не звучать как программа или компания.** Программы в игре — составные технические слова
  в нижнем регистре (`passhound`, `gridrunner`, `rootstep`, `logwipe`, `deepscan`); ник не должен
  на них походить, как и на бренд.
- **Форма любая:** одно слово или два, `CamelCase`, нижний регистр, цифры, подчёркивания
  (`BlackPuppy`, `RedRabbit` — примеры формы, а не правило «два слова»).
- Смысл, если он есть, — личный и скрытый: его узнают по ходу истории персонажа.
- Хакеры не кричат ником «посмотрите, какой я хакер» (разработчик): ник выглядит нейтрально и
  случайно. Запас ников на будущее — `../../ideas/inbox.md`, «Запас ников».

## Дисклеймер

Решено 02.12.2026 (разработчик): в игре будет дисклеймер — все названия выдуманы и не имеют ничего
общего с реальными событиями, людьми и компаниями. Перед релизом названия всё равно проверить
поиском: совпадение с настоящим брендом лучше убрать. Общие слова (HiTech — «высокие технологии») можно:
нельзя только представлять игру чужими брендами и брать зарегистрированные логотипы (12.12.2026).

## Запас (12.12.2026)

Готовые выдуманные названия и имена: берём отсюда, когда нужна метка или фоновый персонаж
(отправитель письма-отказа, владелец чужого ПК, сотрудник в переписке). Взятое — вычеркнуть и
записать в реестр ниже. Культура — американская (выше).

### Компании

- *IT и софт:* Pinegate Services (кандидат для компании первой подработки, ждёт ответа разработчика; Brightloop не брать: есть настоящая фирма и товарные знаки, 24.12.2026), Halcyra Systems, Tessium, Dataraft, Ovenbird Software, Quillnet.
- *Корпорации:* Meridiane Group, Halvorsen Holdings, Orvane Industries, Castellane Corp., Aster & Vane.
- *Медицина и фарма:* Vitalyne, Sanomed Dynamics, Curaline, Medicaltek (пример разработчика — корпорация медтехнологий).
- *Банки и финансы:* Gildstone Bank, Copperleaf Finance, Paypocket, Ledgerly.
- *Связь:* Skylark Mobile, Ninebar Telecom, Echobridge.
- *Доставка еды:* Spoonrunner, Hotplate Express, Grabbit.
- *Фастфуд и кафе:* Burger Baron, Cluck & Co., Frytopia, Kettle & Crumb, Steam Owl Coffee.
- *Супермаркеты:* FreshCart, ValueBasket, Daily Pantry.
- *Одежда:* Threadline, Northpaw, Urbanfold, Loomwell.
- *Издания:* The Morning Signal, Daily Pulse, Lantern News, Buzzcast, Headline Hub.
- *Игры:* Pixel Moth Games, Hollow Lantern Studio, Sixfold Interactive.
- *Машины и энергия:* Ostra Motors, Kelvar Automotive, Brightwatt, Solvane Energy.
- *Камеры и безопасность:* Sentra Vision, Oculis Systems (кандидат для «Умного квартала»).
- *Город, мелочи:* Dog-Eared Books, Paper Lantern Books (книжные), Second Byte, Rewire Market (барахолка железа), IronHaus Fitness, Pulse Gym (фитнес), CarePoint Pharmacy, Keystone Lettings (агентство аренды).

### Имена

Для фоновых персонажей (`name_npc_side_N`), владельцев узлов, подписей в письмах и файлах.

- *Женские:* Abigail, Ava, Brooke, Chloe, Claire, Dana, Ellie, Grace, Hannah, Holly, Iris, Jenna,
  Kayla, Laura, Megan, Molly, Nora, Paige, Rachel, Sadie, Tessa, Vivian, Wendy, Zoe.
- *Мужские:* Aaron, Ben, Caleb, Connor, Dean, Derek, Eli, Ethan, Gavin, Grant, Henry, Isaac,
  Jake, Kyle, Leo, Logan, Mason, Nathan, Owen, Ray, Sean, Toby, Vince, Wyatt.
- *Фамилии:* Abbott, Barlow, Brennan, Carver, Dalton, Ellison, Fletcher, Garner, Hale, Hartley,
  Keller, Lawson, Mercer, Nolan, Parrish, Quinn, Radley, Sawyer, Talbot, Upton, Vance, Whitmore,
  Yates, Ziegler.
- Имя «Ник» не брать — совпадает со словом «ник» (решено 12.12.2026). «Max Miller» — подставное
  имя куратора в письмах (`../story/side-quests/first-job.md`).

## Реестр

| Метка | Что это | Где | Имя |
| --- | --- | --- | --- |
| `name_hero` | главный герой | везде | **вводит игрок** во вступлении |
| `name_roommate` | соседка | везде | **Джейн** (26.11.2026) |
| `name_nick_roommate` | ник Джейн в группе | мессенджер группы | **pudding42** (26.11.2026) |
| `name_nick_hero` | ник героя в группе | мессенджер, сайт группы | **вводит игрок** (или выбирает из списка) |
| `name_landlord` | домовладелец | `story/main-arc.md` | не выбрано |
| `name_mother` | мать героя | `story/main-arc.md` | не выбрано |
| `name_city` | город | везде | не выбрано |
| `name_company_1` | компания первой подработки — просто ступенька, с большим сюжетом не связана | `story/side-quests/first-job.md` | в данных рабочее «HiTech» (24.12.2026), не утверждено |
| `name_group_1` | хакерская группа героя | `world/factions.md` | **Blindspot** (12.12.2026: «слепая зона» — группа работает там, где её не видно, и берёт новичков слепыми агентами) |
| `name_group_2` | конкурирующая группа, в главе 1 не участвует | `world/factions.md` | не выбрано |
| `name_company_2` | сеть фастфуда (фоновая новость) | `world/world-facts.md` | не выбрано |
| `name_corp_1` | корпорация медтехнологий (фоновая новость «выходит на мировой рынок») | `world/world-facts.md` | не выбрано |
| `name_curator` | «куратор» первой подработки, человек группы | `story/side-quests/first-job.md` | не выбрано |
| — | башни города в меню и финале, просто корпорации фона (названия предложены 24.12.2026, ждут взгляда разработчика) | `art/city-models.md` | Meridiane (самая высокая), Castellane, Orvane, Halvorsen, Halcyra, Aster & Vane, Tessium, Gildstone, Sentra |
| — | бренды на билбордах города (предложены 24.12.2026) | `art/city-models.md` | Spoonrunner, Steam Owl, Skylark, Vitalyne, Northpaw, Solvane, Pixel Moth, Ostra |
