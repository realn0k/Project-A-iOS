# Форматы данных Project A

Форматы сверены с кодом версии 1.2.0 (ветка `livecontainer-1.2.0`). Версия 2.x читает и пишет их без
изменений, чтобы данные со старой версии и обмен с Project A для Windows продолжали работать. **Не меняй эти форматы.** Всё новое лежит в
отдельных файлах (раздел «Новые файлы»).

## Где лежат данные

`Library/Application Support/ProjectA/Data/` внутри контейнера приложения. Все файлы — текст
UTF-8, строки через `\n`, колонки через табуляцию (`⇥`). Bundle id: `com.alikhan.projecta`.

## Старые файлы (общие с Windows)

| Файл | Строка |
|---|---|
| `visits.txt` | `yyyy-MM-dd` |
| `strength.txt` | `id⇥exId⇥date⇥M или W⇥вес⇥повторы` (M — максимум, W — рабочий) |
| `weight.txt` | `date⇥кг` |
| `workouts.txt` | `date⇥день программы⇥exId:подходы,…⇥добавленные,…⇥убранные,…`; день 0–6, `-1` — как по плану, `-2` — отдых |
| `settings.txt`, `profile.txt` | `ключ=значение` |
| `programs.txt`, `catalog.txt` | строки `P`, `D`, `E` (ниже) |
| `library.txt`, `custom_exercises.txt` | 12 колонок (ниже) |
| `food.txt` | `date⇥id⇥HH:mm⇥название⇥белок⇥ккал⇥углеводы⇥жиры⇥клетчатка⇥сахар⇥вода` |
| `supplements.txt` | `ключ=значение` через табуляцию |
| `supp_log.txt` | `date⇥id добавки⇥номер приёма` |
| `daily.txt` | `ключ⇥метка времени (мс)⇥значение` |
| `protein.txt` | только для Windows, телефон хранит как есть |

Числа без лишних нулей, точка, до трёх знаков. Id — 12 шестнадцатеричных символов. День
недели 0 = понедельник.

### Программы

```
P⇥id⇥имя⇥описание⇥mass|tone|strength|fat⇥beginner|intermediate|advanced⇥gym|home
D⇥день⇥коротко⇥название⇥мышцы через |⇥заметки через |
E⇥день⇥exId⇥подходы⇥повторы⇥заметка
```

`D` без `E` — день отдыха. Цель и уровень могут быть пустыми: тогда для оценки берутся из профиля. Активная
программа: `activeProgram` в `profile.txt`. Названия и заметки всегда на русском, перевод лежит в
`Resources/english.txt` (`русский⇥английский`).

### Справочник упражнений

`id, имя, группа, основные (|), вспомогательные (|), свой вес 0/1, base|iso|core|cardio,
инвентарь, паттерн, уровень 1–3, зачем, советы (|)`.
Свои упражнения (`custom_exercises.txt`): id начинается с `my_`, после инвентаря идут
`зачем, советы (|), значок, уровень` — паттерна нет. Значок: `sym:<имя>:<#цвет>` или `img:<PNG в base64>`.
Компьютер может записать только первые шесть колонок.

### daily.txt

| Ключ | Значение |
|---|---|
| `T.<id>.<date>` | описание задачи с этой даты (ниже); `-` — задача прекращена |
| `D.<date>.<id>` | `1` выполнено, `0` снято |
| `M.<date>.<мс конца>` | длительность медитации, секунды |
| `J.<date>` | base64 текста дневника; `-` — пусто |

Описание задачи: `маска|до|время|значок|цвет|вид|base64(название)|важная`.
Маска: бит 0 — понедельник, 127 — каждый день. `до` и `время`: `-`, если нет. Разовая задача —
`до` равно дате начала. Значок 0–39, цвет 0–7, вид: 0 обычная, 1 дневник, 2 медитация.
При слиянии для каждого ключа побеждает строка с большей меткой времени.

### Добавки

Ключи: `id name icon color dose unit times days mask start course break loadDays loadDose
loadTimes remind active note mode remindAt nutr`. `days`: `all | training | rest | custom` (дни недели из `mask`).
`mode`: `time` (в своё время) или `day` (в любое время, напомнить в `remindAt`). Компьютер знает единицы
г, мг, мкг, МЕ, капс., таб., мл, порц. и 18 значков (`SuppIcon.map`); незнакомый значок он заменит своим.

### Ключи профиля

`activeProgram name sex age weight height goal level proteinPerKg customPerKg track goal.<n>
autoMacros dietGoal dietPace activity themeAccent themeBg remindWorkout workoutTime remindNutr
remindNutrTimes remindNutrKeys`. `track` и `remindNutrKeys` — номера показателей через запятую
в порядке: белок, ккал, углеводы, жиры, клетчатка, сахар, вода.

## Файл `.pab` и обмен с компьютером

```
PROJECTA-BACKUP 1
@@META source=iphone        (или backup для полной копии)
@@META auto=0|1             (только iphone)
@@META app=2.0.0
@@META device=iPhone
@@META created=yyyy-MM-dd HH:mm
@@META changed=файл,файл    (только iphone)
@@META profileKeys=ключ,…   (только iphone)
@@FILE visits.txt
…
```

Порядок файлов: visits, protein, strength, weight, settings, profile, programs, food,
supplements, supp_log, workouts, custom_exercises, daily. Строки `J.` уходят на компьютер,
только если включено «Отправлять дневник на ПК».

HTTP, порт **47800**, заголовки `X-ProjectA-Code` (код из шести цифр) и `X-ProjectA-Device: iPhone`. `hello`
отвечает и без кода, по нему телефон находит компьютер в сети:

| Запрос | Ответ |
|---|---|
| `GET /pa/hello` | `PROJECTA…`, дальше `name app changed push update build stamp auto` |
| `GET /pa/data` | файл в формате выше, в мета есть `stamp` |
| `POST /pa/data` | `ключ=значение`, в том числе `stamp` |
| `GET /pa/update` | 404 — нет; иначе `version build size` |
| `GET /pa/update.ipa` | сборка |
| `POST /pa/icon` | PNG |

401 — неверный код. Автообмен работает после первой ручной загрузки или отправки.

## Новые файлы версии 2

Входят в `.pab`, на компьютер не отправляются.

| Файл | Что внутри |
|---|---|
| `tasks_plus.txt` | как `daily.txt`: `X.<id>.<date>` расширение задачи (JSON), `O.<id>` место в ручном порядке, `L.<id>` список, `S.<date>.<id>` состояние за день, `R.<date>` настроение, `P.<id>` шаблон |
| `sets.txt` | подходы: `date⇥exId⇥JSON` |
| `sessions.txt` | тренировки: `date⇥JSON` |
| `measures.txt` | замеры тела: `date⇥ключ⇥значение` |
| `foods.txt` | свои продукты и избранное |
| `supp_stock.txt` | остаток добавок |
