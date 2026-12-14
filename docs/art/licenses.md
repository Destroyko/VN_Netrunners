Статус: живой реестр (29.11.2026); каждый внешний ассет вносится сюда сразу, из таблиц собираются титры

# Лицензии внешних ассетов

Игра может пойти в продажу (Steam, itch.io), поэтому берём только то, что разрешено в коммерческом проекте. У каждого
внешнего файла запись в реестре: источник, автор, лицензия, дата, где используется, как изменён. Без записи ассет в игру не
идёт.

| Источник | Лицензия | Где подробнее |
| --- | --- | --- |
| Фотографии с Unsplash | Unsplash License | раздел ниже |
| 3D-модели и материалы CC0 | CC0 (проверять каждую вещь) | `art/blender-scenes.md`, «Лицензии» |
| Звуки и музыка | CC0, CC-BY и аналоги, без CC-BY-NC | `art/audio.md`, реестр файлов |
| Шрифт | SIL Open Font License 1.1 | `art/style-guide.md`, `assets/fonts/OFL.txt` |
| Клипы анимации VRM (`.vrma`) | условия библиотеки shapeweld.com | раздел ниже |
| Одежда VRoid с BOOTH (`.vroidcustomitem`) | условия на странице вещи | раздел ниже |
| Модели ИИ и LoRA | по лицензии модели | `art/archive/ai-pipeline.md` (архив) |

## Unsplash License

Решено 29.11.2026: на часть сцен идут бесплатные фотографии с Unsplash, обработанные под палитру игры (`docs/art/blender-scenes.md`).

**Разрешено** (условия на странице лицензии Unsplash, скриншот разработчика от 29.11.2026):

- изображения можно скачивать и использовать бесплатно;
- в коммерческих и некоммерческих целях;
- разрешение спрашивать не нужно (указание автора приветствуется, но не требуется).

**Не разрешено:**

- продавать изображения **без существенной переработки** (продавать нужно игру, а не фото как таковое; наша обработка под палитру
  делает картинку частью сцены, а не самостоятельным товаром);
- собирать изображения с Unsplash, чтобы повторить аналогичный или конкурирующий сервис (в игру кладутся отдельные фото, не подборка).

**Правила проекта:**

1. Фото не отдаётся отдельным файлом в готовом виде: в игре и в репозитории лежит обработанная картинка сцены, исходник остаётся
   в `assets/_source/`.
2. **Указание автора — делаем** (в титрах «Об игре»), хотя лицензия его не требует: это уважение к автору и страховка.
3. Лицензия Unsplash не даёт прав на **людей в кадре, товарные знаки, логотипы и чужие произведения искусства** (на фото
   узнаваемые лица, вывески, бренды). Такие фото не берём или обрабатываем так, чтобы этого не было видно; отметка в реестре.
4. Условия лицензии могут меняться: при добавлении фото сверять страницу `unsplash.com/license` и записывать дату.

### Реестр фотографий Unsplash

| Файл в проекте | Исходный файл | Автор | Ссылка на фото | Дата скачивания | Где используется | Как изменено | Людей, знаков, чужих работ в кадре нет |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `assets/_source/posters/poster_alghozy_Av2dv4LkbSs.blend` | `alghozy-Av2dv4LkbSs-unsplash.png` | alghozy | unsplash.com/photos/Av2dv4LkbSs | 29.11.2026 | плакаты на стенах (сцены Blender) | 7 цветов палитры, приглушён, рамка и графитовое поле (`--paper graphite`, 04.12.2026), `tools/art/posters.py` | да: силуэт человека, узнаваемых лиц и знаков нет |
| `assets/_source/posters/poster_masantocreative_tu8UHcHumDA.blend` | `masantocreative-tu8UHcHumDA-unsplash.png` | masantocreative | unsplash.com/photos/tu8UHcHumDA | 29.11.2026 | плакаты на стенах (сцены Blender) | 7 цветов палитры, приглушён, рамка и поле, `tools/art/posters.py` | иллюстрация (чужое произведение, автор указан); есть иероглифы, логотипов нет |
| `assets/_source/posters/poster_kinjal_sanchaniya_8VWfXOIX4l0.blend` | `kinjal-sanchaniya-8VWfXOIX4l0-unsplash.png` | kinjal sanchaniya | unsplash.com/photos/8VWfXOIX4l0 | 29.11.2026 | плакаты на стенах (сцены Blender) | 7 цветов палитры, приглушён, рамка и поле, `tools/art/posters.py` | иллюстрация (чужое произведение, автор указан); человек нарисован, не фотография |
| `assets/_source/posters/poster_mario_gogh_go3wQCG0HFQ.blend` | `mario-gogh-go3wQCG0HFQ-unsplash.jpg` | mario gogh | unsplash.com/photos/go3wQCG0HFQ | 29.11.2026 | плакаты на стенах (сцены Blender) | 10 цветов палитры, `tools/art/posters.py` | да: гитары, надписей и логотипов не различить |
| `assets/_source/posters/poster_nik_s9RNW9irZVo.blend` | `nik-s9RNW9irZVo-unsplash.png` | nik | unsplash.com/photos/s9RNW9irZVo | 29.11.2026 | плакаты на стенах (сцены Blender) | 7 цветов палитры, приглушён, рамка и поле, `tools/art/posters.py` | да: виниловая пластинка, знаков нет |
| `assets/_source/posters/poster_dimitar_donovski__TT3v5s_dE4.blend` | `dimitar-donovski-_TT3v5s_dE4-unsplash.png` | dimitar donovski | unsplash.com/photos/_TT3v5s_dE4 | 30.11.2026 | плакаты на стенах: коридор | 6 цветов палитры (`--colors 10`), приглушён под стену коридора (`--wall steel_dark`), рамка и поле | да: лес в тумане, домик без надписей |
| `assets/_source/posters/poster_public_domain_vectors_pX80zyL9kVE.blend` | `public-domain-vectors-pX80zyL9kVE-unsplash.png` | Public Domain Vectors | unsplash.com/photos/pX80zyL9kVE | 30.11.2026 | плакаты на стенах: коридор | 7 цветов палитры, `--wall steel_dark`, рамка и поле | иллюстрация (горы, ели, луна), знаков нет |
| `assets/_source/posters/poster_public_domain_vectors_T38mTClaOMA.blend` | `public-domain-vectors-T38mTClaOMA-unsplash.png` | Public Domain Vectors | unsplash.com/photos/T38mTClaOMA | 30.11.2026 | плакаты на стенах: коридор | 7 цветов палитры, `--wall steel_dark`, рамка и поле | иллюстрация (птица на дереве, закат), знаков нет |
| `assets/_source/posters/poster_karem_adem_VYhlOMPORj8.blend` | `karem-adem-VYhlOMPORj8-unsplash.png` | karem adem | unsplash.com/photos/VYhlOMPORj8 | 30.11.2026 | плакаты на стенах: кухня-гостиная | 8 цветов палитры (`--colors 12`), `--wall cream`, рамка и поле | иллюстрация; силуэт человека, узнаваемых лиц и знаков нет |
| `assets/_source/posters/poster_robin_granqvist_olP9nSZefas.blend` | `robin-granqvist-olP9nSZefas-unsplash.png` | robin granqvist | unsplash.com/photos/olP9nSZefas | 30.11.2026 | плакаты на стенах: кухня-гостиная | 8 цветов палитры, `--wall cream`, рамка и поле | иллюстрация (крыша, труба, море), знаков нет |
| `assets/_source/posters/poster_anna_magenta_ua598LHEvBE.blend` | `anna-magenta-ua598LHEvBE-unsplash.png` | anna magenta | unsplash.com/photos/ua598LHEvBE | 30.11.2026 | плакаты на стенах: кухня-гостиная | 8 цветов палитры (`--colors 12`), `--wall cream`, рамка и поле | иллюстрация (горы, листья), знаков нет |
| `assets/_source/posters/poster_mjh_shikder_U62hhCof3xA.blend` | `mjh-shikder-U62hhCof3xA-unsplash.jpg` | mjh shikder | unsplash.com/photos/U62hhCof3xA | 03.12.2026 | плакаты на стенах: комната героя, над кроватью под полкой | 14 цветов палитры, `--wall blue_dark`, без рамки и поля | да: рендер-пейзаж (сетка, горы, солнце), знаков нет |
| `assets/_source/posters/poster_puzzle_creative_70ZGbt2cQpE.blend` | `puzzle-creative-70ZGbt2cQpE-unsplash.png` | puzzle creative | unsplash.com/photos/70ZGbt2cQpE | 03.12.2026 | не в кадре: снят со стены комнаты героя 04.12.2026 (слишком броский), объект спрятан в сцене | 10 цветов палитры, `--wall brown_light`, поле без рамки | иллюстрация (чужое произведение, автор указан); человек нарисован, узнаваемых знаков нет |
| `assets/_source/posters/poster_public_domain_vectors_K7M_Rfa_JAQ.blend` | `public-domain-vectors-K7M-Rfa-JAQ-unsplash.png` | Public Domain Vectors | unsplash.com/photos/K7M-Rfa-JAQ | 04.12.2026 | плакаты на стенах: комната героя, справа от стеллажа | перекрашен из коричневого в сине-серый (`--ramp blue_deep,blue_dark,steel_mid,grey,steel_light,silver,snow`), 8 цветов палитры, `--sat 1 --mix 0.06 --wall steel_dark --size 0.5`, рамка и поле | иллюстрация (спутник, планета, звёзды), знаков нет |

## Клипы анимации VRM (shapeweld.com)

Библиотека shapeweld.com/tools/vrm-animations, условия от 02.11.2026 (`handoff.md`): бесплатно, в любом проекте, в том
числе коммерческом, без указания авторства; перепродавать сами клипы нельзя. В игру идёт не клип, а рендер позы: клип
ставится на модель, кости дорабатываются руками и записываются в файл позы.

| Файл | Клип | Источник | Дата | Где используется | Как изменён |
| --- | --- | --- | --- | --- | --- |
| `assets/_source/blockout/vroid/pose/Arms_Crossed_Idle-adapted.vrma` | Arms crossed | shapeweld.com/tools/vrm-animations | 13.12.2026 | спрайт Джейн по пояс, поза `jane_sprite_cross` | взяты руки и плечи одного кадра; корпус, голова и взгляд — свои |

## Одежда VRoid с BOOTH

Вещи для VRoid Studio с booth.pm. Условия — на странице каждой вещи (раздел 利用にあたっての注意事項 / 注意事項);
снимок страницы и условий с датой — `art/license-proofs/booth_<номер>_*.jpg`, по желанию (разработчик,
14.12.2026: у бесплатных вещей с условиями «как CC0» достаточно записи здесь и автора в титрах). В игру идёт рендер
персонажа, сами файлы вещей не распространяются.

| Вещь | Автор | Источник | Условия | Дата | Где используется | Как изменена |
| --- | --- | --- | --- | --- | --- | --- |
| Майка без рукавов «ありきたりなノースリーブのインナー», `kuro_SleevelessShirt` | くろの倉庫 (kurosakiworks) | booth.pm/items/8480426 | «по правилам CC0»: изменение, коммерческое использование и распространение без указания автора; выгрузки VRoid — по условиям VRoid Studio | 13.12.2026 | домашний наряд Джейн (`jane_home.vrm`) | средняя длина (`[Middle]`), оранжевый; живот открыт намеренно — длинная читалась однотонной водолазкой |
| Кардиган «軽く羽織れる一点ホックのカーディガン», `kuro_HookedUpCardigan` | くろの倉庫 (kurosakiworks) | booth.pm/items/8372903 | «по правилам CC0» / свободно: изменение, коммерческое использование и распространение работ с вещью без указания автора; выгрузки VRoid — по условиям VRoid Studio | 14.12.2026 | уличный наряд Джейн (`jane_outdoor.vrm`) | бордовый цвет |
| Короткая маечка «ちょっと短めキャミソール», `キャミv2` | くろの倉庫 (kurosakiworks) | booth.pm/items/6041542 | «по правилам CC0» / свободно: изменение, коммерческое использование и распространение работ с вещью без указания автора; выгрузки VRoid — по условиям VRoid Studio | 14.12.2026 | уличный наряд Джейн | серый (灰) |
| Шорты «ちょっと短すぎたかもしれないタックショートパンツ», `タックショート` | くろの倉庫 (kurosakiworks) | booth.pm/items/6162575 | «по правилам CC0» / свободно: изменение, коммерческое использование и распространение работ с вещью без указания автора; выгрузки VRoid — по условиям VRoid Studio | 14.12.2026 | уличный наряд Джейн | тёмный цвет |

## Титры

Список для титров собирается из реестров этого файла, `art/audio.md` и `assets/fonts/OFL.txt`: автор, название, источник, лицензия.
Экран «Об игре» (`src/ui/about.tscn`) — место для титров; пополнять вместе с реестром.
