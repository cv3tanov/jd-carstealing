# jd-carstealing

Server-side защитена FiveM мисия за кражба и доставка на автомобили за `jd-core`.

Версия: `3.0.0` — финална оптимизирана версия.

## Основни възможности

- Server-side създаване и контрол на автомобилите.
- Случаен модел, spawn точка и място за доставка.
- Уникален token и state machine за всяка мисия.
- Server-side проверка на автомобил, модел, network ID, шофьор и координати.
- Защита срещу двойна награда, event spam и фалшива доставка.
- Постоянни cooldown-и и mission recovery чрез MySQL.
- Автоматично възстановяване на изчезнал mission автомобил.
- Routing bucket защита.
- Прекратяване при смърт, белезници, timeout или прекомерно отдалечаване.
- Audit логове и администраторски команди.
- Dispatch адаптери.
- Вграден scanner и избор от три миниигри.
- Защитена server-side сесия за минииграта с отделен еднократен token.
- Spawn health check с до три автоматични опита.
- NUI watchdog, timeout и cache busting срещу черен екран.
- Български locale файл, Discord webhook, debug режим и keys adapter.

## Зависимости

Задължителни:

- `jd-core`
- `oxmysql`
- `ox_inventory`
- `ox_target`
- включен OneSync

Опционални:

- `jd-task` — показва текущата задача;
- поддържана vehicle keys система — дава ключ за автомобила;
- `jd-reputationsystem` — добавя криминална репутация;
- dispatch ресурс според избраната конфигурация.

## Инсталация

1. Разархивирайте папката `jd-carstealing` в resources директорията.
2. Не преименувайте папката.
3. Уверете се, че предметите `weapon_digiscanner` и `markedmoney` съществуват в `ox_inventory`.
4. Добавете ресурсите в правилния ред:

```cfg
set onesync on

ensure jd-core
ensure oxmysql
ensure ox_inventory
ensure ox_target
ensure jd-task
ensure jd-carstealing
```

5. Рестартирайте сървъра или изпълнете:

```text
restart jd-carstealing
```

SQL таблиците се създават автоматично при първото стартиране.

## Настройка на скенера

```lua
Config.Item = {
    UseItem = false,
    DeleteItem = false,
    Name = 'weapon_digiscanner'
}
```

### `UseItem = false`

- Играчът не е длъжен предварително да има скенер.
- При започване на мисията получава временен скенер.
- Временният предмет е маркиран с metadata за конкретната мисия.
- При край, отказ, timeout или disconnect временният скенер се премахва.

### `UseItem = true`

- Сървърът първо проверява предмета от `Config.Item.Name`.
- При липса се показва нотификация и мисията не започва.
- Не се създават автомобил, token или SQL mission запис.
- `DeleteItem = true` премахва точния използван скенер по inventory slot след успешна доставка.
- `DeleteItem = false` запазва скенера, но durability може да бъде намалена.

При грешка в плащането вече премахнатият скенер се възстановява автоматично. Ако `ox_inventory` откаже премахването, награда не се дава и опитът се записва в audit log.

Препоръчително е `Name` да остане `weapon_digiscanner`, защото scanner scaleform-ът използва модела на това GTA оръжие.

## Миниигри

```lua
Config.Bridge = {
    Notification = 'OX',
    MiniGame = 'path'
}
```

Налични стойности за `MiniGame`:

- `path`
- `spot`
- `math`

NUI интерфейсът е самостоятелен и не използва jQuery, Google Fonts, Font Awesome или други външни CDN услуги. Callback адресът се определя динамично чрез `GetParentResourceName()`.

`Config.NUI.TimeoutBuffer` задава допълнителното време преди автоматично затваряне. При старт и stop ресурсът принудително освобождава NUI focus. Версията в HTML адресите предотвратява използване на стар кеш.

## Полиция

```lua
Config.PoliceJob = 'police'
Config.PoliceJobs = 0
```

`PoliceJobs` е минималният брой полицаи, необходим за започване на мисия.

## Времена

```lua
Config.Wait = {
    Found = 10000,
    CooldownMin = 900000,
    CooldownMax = 1500000,
    WhenPlayerCanGoSell = 60000
}
```

Всички стойности са в милисекунди.

- `Found` — първо изчакване след успешно хакване.
- `WhenPlayerCanGoSell` — допълнително време преди разкриване на доставката.
- `CooldownMin` и `CooldownMax` — случаен cooldown след успешна мисия.

## Награди

```lua
Config.Payment = {
    type = 'cash',
    min = 850,
    max = 4750
}
```

Разделянето между чисти и маркирани пари се задава чрез:

```lua
Config.Security.MarkedMoneyPercent = 40
```

При `40` играчът получава 60% в посочения money account и 40% като `markedmoney`.

## Server-side защита

Основните настройки са в `Config.Security`:

```lua
Config.Security = {
    MissionTimeout = 30 * 60 * 1000,
    MinimumHackTime = 1000,
    HackSessionTimeout = 5 * 60 * 1000,
    SpawnClearRadius = 4.0,
    ScannerDistance = 12.0,
    DeliveryDistance = 10.0,
    DurabilityLoss = 7,
    MarkedMoneyPercent = 40,
    MonitorInterval = 5000,
    MaximumRespawns = 2,
    MaximumSearchDistance = 6000.0,
    MaximumDeliveryDistance = 2500.0,
    CancelOnDeath = true,
    CancelOnCuffed = true,
    PersistMissions = true,
    PersistCooldowns = true,
    AuditLogs = true
}
```

Не намалявайте прекалено `MissionTimeout` или дистанциите, защото това може да прекратява легитимни мисии.

## Допълнителни адаптери

```lua
Config.Debug = false
Config.CuffStates = { 'isCuffed', 'cuffed', 'handcuffed', 'isHandcuffed' }

Config.VehicleKeys = {
    System = 'auto',
    CustomEvent = '',
    CustomExport = ''
}

Config.Logs = {
    Webhook = '',
    Username = 'JD Car Stealing',
    Color = 15158332
}
```

`VehicleKeys.System` приема `auto`, `vehiclekeys`, `qb-vehiclekeys`, `qbx_vehiclekeys`, `renewed`, `jd-vehiclekeys`, `custom` или `none`. При custom export използвайте формат `resource:exportName`.

`Config.CuffStates` позволява имената на state bag полетата за белезници да се пригодят към сървъра. `Config.Debug = true` включва диагностични съобщения и визуализира delivery зоната. Оставете `Config.Logs.Webhook` празно, ако не желаете Discord audit логове.

Преводите са в `locales/bg.json`. Нов език се добавя като отделен JSON файл и чрез промяна на `Config.Lang`.

## Dispatch

```lua
Config.Dispatch = {
    Type = 'custom',
    Event = 'SendAlert:police'
}
```

Поддържани стойности за `Type`:

- `custom`
- `ps-dispatch`
- `cd_dispatch`
- `qs-dispatch`
- `none`

При `custom` задайте името на server event в `Event`.

## Локации и автомобили

Моделите са в:

```lua
Config.Stealing_Cars.VehList
```

Spawn и scanner координатите са в:

```lua
Config.Stealing_Cars.CarLocalisations
```

Местата за доставка са в:

```lua
Config.Stealing_Cars.CarDeposit
```

Сървърът избира всички стойности. Клиентът не може сам да избира по-близка доставка.

## Администраторски команди

```text
/carstealingstatus
/carstealingreset [server_id]
/carstealingreset [server_id] cooldown
/carstealingreset all
/carstealingreset all cooldown
```

Разрешение чрез QBCore `admin` или ACE:

```cfg
add_ace group.admin jd.carstealing.admin allow
```

Имената на командите и ACE permission могат да се променят в `Config.Admin`.

## MySQL таблици

Ресурсът създава автоматично:

- `jd_carstealing_missions` — активни мисии и recovery;
- `jd_carstealing_cooldowns` — постоянни cooldown-и;
- `jd_carstealing_audit` — security и gameplay audit история.

Не е необходимо ръчно импортиране на SQL файл.

## Отстраняване на проблеми

### Автомобилът не се вижда веднага

Това е нормално, ако е извън OneSync streaming обхвата. Зоната трябва да се покаже веднага, а автомобилът се прихваща автоматично при приближаване.

Проверете:

- `set onesync on`;
- дали моделът съществува;
- дали spawn точката не е блокирана;
- server конзолата за `[jd-carstealing]` съобщения.

### Мисията не започва

Проверете:

- необходимия скенер при `UseItem = true`;
- броя полицаи;
- активния cooldown;
- дали вече има активна мисия;
- дали `oxmysql`, `ox_inventory` и `ox_target` са стартирани преди ресурса.

### Автомобилът не може да бъде доставен

Играчът трябва:

- да е на шофьорското място;
- да използва точния mission автомобил;
- да е в правилния routing bucket;
- да е в зададената delivery зона;
- да има място за `markedmoney`.

Използвайте `/carstealingstatus`, за да видите network ID, state и bucket.

### След промяна в конфигурацията

Прекратете активните мисии и рестартирайте ресурса:

```text
/carstealingreset all
restart jd-carstealing
```

## Версия

`3.0.0` — финална версия със server-side hack сесия, надеждно изтриване на скенера, spawn health check, NUI watchdog/timeout/cache busting, configurable cuff states, keys adapter, debug режим, locale JSON и Discord webhook.
