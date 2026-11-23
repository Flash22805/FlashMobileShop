extends Control
## FlashMobile Shop — first playable economy slice.
## Touch targets are drawn in a scaled 1170x2532 logical canvas.
const SAVE_PATH := "user://flash_mobile_save.json"
const BG := Color("#101827")
const PANEL := Color("#202e45")
const GOLD := Color("#f7c75b")
const WHITE := Color("#edf3ff")
const BLUE := Color("#59baff")
var locale := "ru"
var money := 150000
var day := 1
var hour := 9.0
var speed := 1.0
var open := true
var reputation := 2.0
var stock := {"charger": 4, "case": 3, "battery": 1, "screen": 0}
var inventory: Array = []
var orders: Array = []
var customer: Dictionary = {}
var next_customer := 12.0
var message := ""
var view := "shop"
var offer := 15000
var patience := 100
var inspected: Array = []
var next_id := 1
var repair_stage := 0
var tap_zones: Array = []
var player := Vector2(580, 1350)
var target := Vector2(580, 1350)
var font: Font

func _ready() -> void:
    font = ThemeDB.fallback_font
    _load_game()
    if customer.is_empty() and open:
        next_customer = randf_range(7, 18)
    queue_redraw()

func _process(delta: float) -> void:
    if open:
        hour += delta * speed / 120.0
        next_customer -= delta * speed
        if next_customer <= 0.0 and customer.is_empty():
            _spawn_customer()
        if hour >= 21.0:
            _close_shop()
    var step := delta * 420.0
    player = player.move_toward(target, step)
    queue_redraw()

func _spawn_customer() -> void:
    var kinds := ["sell", "repair", "buy_phone", "accessory"]
    var kind: String = kinds.pick_random()
    var model: String = ["iFruit 13", "Galaxyra S22", "RedStorm Note 12", "NovaTech Pro"].pick_random()
    var defects := []
    for d in ["screen", "battery", "camera", "charging"]:
        if randf() < 0.25:
            defects.append(d)
    customer = {"kind": kind, "model": model, "defects": defects, "ask": randi_range(15000, 32000), "hidden": randf() < 0.2}
    speed = 1.0
    patience = randi_range(65, 100)
    inspected.clear()
    offer = 15000
    view = "customer"
    message = tr_game("Клиент пришёл!", "A customer arrived!")
    _save_game()

func _close_shop() -> void:
    open = false
    speed = 1.0
    customer.clear()
    view = "report"
    money -= 1000
    message = tr_game("Смена окончена. Аренда: 1 000 ₽", "Day ended. Rent: 1,000 RUB")
    _save_game()

func _new_day() -> void:
    day += 1
    hour = 9.0
    open = true
    speed = 1.0
    view = "shop"
    next_customer = randf_range(8, 20)
    for o in orders:
        o["days"] = int(o["days"]) - 1
    for o in orders.duplicate():
        if int(o["days"]) <= 0:
            stock[o["item"]] = stock.get(o["item"], 0) + int(o["count"])
            orders.erase(o)
    message = tr_game("Магазин открыт!", "Shop is open!")
    _save_game()

func tr_game(ru: String, en: String) -> String:
    return ru if locale == "ru" else en

func _draw() -> void:
    var sz := size
    var scale_factor: float = min(sz.x / 1170.0, sz.y / 2532.0)
    var origin := (sz - Vector2(1170, 2532) * scale_factor) / 2.0
    draw_rect(Rect2(Vector2.ZERO, sz), BG)
    draw_set_transform(origin, 0.0, Vector2.ONE * scale_factor)
    tap_zones.clear()
    _panel(Rect2(28, 40, 1114, 155), PANEL)
    _txt("FLASH MOBILE SHOP ⚡", Vector2(62, 112), 43, GOLD)
    _txt("%s %d  •  %02d:%02d  •  %s" % [tr_game("День", "Day"), day, int(hour), int((hour - floor(hour))*60), tr_game("ОТКРЫТО", "OPEN") if open else tr_game("ЗАКРЫТО", "CLOSED")], Vector2(62, 166), 30, WHITE)
    _panel(Rect2(28, 215, 1114, 126), PANEL)
    _txt("%s: %s ₽" % [tr_game("Баланс", "Balance"), _money(money)], Vector2(60, 295), 40, WHITE)
    _button(Rect2(880, 235, 235, 82), "EN / RU", "language")
    if view == "shop":
        _draw_shop()
    elif view == "customer":
        _draw_customer()
    elif view == "inventory":
        _draw_inventory()
    elif view == "supplier":
        _draw_supplier()
    elif view == "repair":
        _draw_repair()
    elif view == "report":
        _draw_report()
    _panel(Rect2(28, 2220, 1114, 170), PANEL)
    _txt(message.substr(0, 58), Vector2(54, 2284), 27, GOLD)
    _button(Rect2(45, 2305, 340, 70), tr_game("Лавка", "Shop"), "shop")
    _button(Rect2(410, 2305, 340, 70), tr_game("Склад", "Stock"), "inventory")
    _button(Rect2(775, 2305, 340, 70), tr_game("Заказы", "Orders"), "supplier")
    draw_set_transform(Vector2.ZERO)

func _draw_shop() -> void:
    _txt(tr_game("ТВОЯ ТЕЛЕФОННАЯ ЛАВКА", "YOUR PHONE KIOSK"), Vector2(65, 420), 40, WHITE)
    # Isometric diamond floor, counters, showcases and player.
    var floor_points := PackedVector2Array([Vector2(580, 490), Vector2(1080, 840), Vector2(580, 1190), Vector2(80, 840)])
    draw_colored_polygon(floor_points, Color("#354963"))
    for x in range(4):
        var a := Vector2(170 + x * 145, 840 - x * 100)
        draw_line(a, a + Vector2(430, 300), Color("#60738b"), 2.0)
    _iso_box(Vector2(300, 780), 190, 95, Color("#477b99"))
    _iso_box(Vector2(830, 850), 210, 110, Color("#477b99"))
    _iso_box(Vector2(550, 1050), 245, 110, Color("#996a45"))
    _txt("📱", Vector2(265, 755), 60, WHITE)
    _txt("🔧", Vector2(520, 1035), 58, WHITE)
    draw_circle(player, 32, GOLD)
    draw_circle(player + Vector2(0, -34), 22, Color("#ffd5b3"))
    _txt(tr_game("Нажми на витрину, кассу или верстак", "Tap showcase, counter or workbench"), Vector2(65, 1320), 31, WHITE)
    _button(Rect2(65, 1380, 490, 125), tr_game("КАССА / КЛИЕНТ", "COUNTER / CUSTOMER"), "counter")
    _button(Rect2(615, 1380, 490, 125), tr_game("ВЕРСТАК", "WORKBENCH"), "repair")
    _button(Rect2(65, 1530, 490, 125), tr_game("ВИТРИНА", "SHOWCASE"), "inventory")
    _button(Rect2(615, 1530, 490, 125), tr_game("ПОСТАВЩИКИ", "SUPPLIERS"), "supplier")
    _panel(Rect2(65, 1730, 1040, 275), PANEL)
    _txt(tr_game("Скорость игрового времени", "Game time speed"), Vector2(95, 1805), 33, WHITE)
    _button(Rect2(95, 1830, 445, 110), "×1", "speed1")
    _button(Rect2(560, 1830, 445, 110), "×2" + (" ✓" if speed > 1 else ""), "speed2")
    _txt(tr_game("При входе клиента ×2 отключится автоматически", "Auto-reset to ×1 when customer arrives"), Vector2(95, 1995), 27, BLUE)
    if not customer.is_empty():
        _button(Rect2(65, 2060, 1040, 110), tr_game("ОБСЛУЖИТЬ КЛИЕНТА", "SERVE CUSTOMER"), "counter")

func _draw_customer() -> void:
    _txt(tr_game("КЛИЕНТ У ПРИЛАВКА", "CUSTOMER AT COUNTER"), Vector2(65, 425), 41, WHITE)
    _panel(Rect2(60, 485, 1050, 370), PANEL)
    _txt(str(customer.get("model", "")), Vector2(90, 555), 45, GOLD)
    var kind: String = str(customer.get("kind", ""))
    var labels := {"sell": tr_game("Хочу продать телефон", "I want to sell my phone"), "repair": tr_game("Телефон сломался, помогите", "Please repair my phone"), "buy_phone": tr_game("Хочу купить телефон", "I want to buy a phone"), "accessory": tr_game("Нужна зарядка или чехол", "I need a charger or case")}
    _txt(labels.get(kind, ""), Vector2(90, 625), 33, WHITE)
    _txt(tr_game("Терпение", "Patience") + ": " + str(patience) + "%", Vector2(90, 695), 32, BLUE)
    draw_rect(Rect2(90, 735, 900 * patience / 100.0, 18), GOLD)
    if kind == "sell":
        _draw_trade()
    elif kind == "repair":
        _txt(tr_game("Сначала диагностика, затем согласование цены", "Inspect first, then quote the repair"), Vector2(65, 955), 29, WHITE)
        _button(Rect2(70, 1040, 1020, 130), tr_game("ДИАГНОСТИКА", "DIAGNOSE"), "diagnose_repair")
    elif kind == "buy_phone":
        _txt(tr_game("Покупатель ищет б/у телефон", "Customer wants a used phone"), Vector2(65, 970), 32, WHITE)
        _button(Rect2(70, 1050, 1020, 130), tr_game("ПРЕДЛОЖИТЬ ТЕЛЕФОН", "OFFER A PHONE"), "sell_phone")
    else:
        _txt(tr_game("Покупатель выбирает аксессуары", "Customer is shopping for accessories"), Vector2(65, 970), 32, WHITE)
        _button(Rect2(70, 1050, 1020, 130), tr_game("ПРОДАТЬ ЗАРЯДКУ (1 200 ₽)", "SELL CHARGER (1,200 RUB)"), "sell_charger")
        _button(Rect2(70, 1200, 1020, 130), tr_game("ПРОДАТЬ ЧЕХОЛ (900 ₽)", "SELL CASE (900 RUB)"), "sell_case")
    _button(Rect2(70, 2020, 1020, 130), tr_game("ОТКАЗАТЬ / ОТПУСТИТЬ", "DECLINE / LET GO"), "decline")

func _draw_trade() -> void:
    _txt(tr_game("Запрос клиента", "Customer asks") + ": " + _money(int(customer.get("ask", 0))) + " ₽", Vector2(65, 935), 35, GOLD)
    _txt(tr_game("Проверено узлов", "Components checked") + ": " + str(inspected.size()) + "/4", Vector2(65, 1000), 30, WHITE)
    var labels := ["screen", "battery", "camera", "charging"]
    var names_ru := ["Экран", "Батарея", "Камера", "Зарядка"]
    var names_en := ["Screen", "Battery", "Camera", "Charging"]
    for i in range(4):
        var rect := Rect2(65 + (i % 2) * 535, 1040 + int(i / 2) * 145, 510, 125)
        var found := inspected.has(labels[i])
        var defect: bool = customer.get("defects", []).has(labels[i])
        _button(rect, (names_ru[i] if locale == "ru" else names_en[i]) + (("  ✗" if defect else "  ✓") if found else "  ?"), "inspect_" + labels[i])
    _txt(tr_game("Ваша цена", "Your offer") + ": " + _money(offer) + " ₽", Vector2(65, 1440), 36, GOLD)
    _button(Rect2(65, 1490, 330, 110), "−1 000", "offer_down")
    _button(Rect2(425, 1490, 330, 110), "+1 000", "offer_up")
    _button(Rect2(785, 1490, 320, 110), tr_game("ТОРГ", "OFFER"), "offer")
    _txt(tr_game("Скрытые дефекты возможны — проверяй тщательно!", "Hidden defects are possible — inspect carefully!"), Vector2(65, 1700), 28, BLUE)

func _draw_inventory() -> void:
    _txt(tr_game("СКЛАД И ВИТРИНЫ", "INVENTORY & DISPLAYS"), Vector2(65, 440), 42, WHITE)
    var y := 540
    for item in stock.keys():
        _panel(Rect2(65, y, 1040, 130), PANEL)
        _txt(str(item) + "   ×" + str(stock[item]), Vector2(100, y + 85), 38, WHITE)
        y += 155
    _txt(tr_game("Купленные телефоны", "Owned phones") + ": " + str(inventory.size()), Vector2(65, y + 90), 37, GOLD)
    y += 130
    for phone in inventory.slice(0, 4):
        _txt(str(phone.get("model", "")) + "  •  " + str(phone.get("condition", "")), Vector2(65, y + 85), 30, WHITE)
        y += 100

func _draw_supplier() -> void:
    _txt(tr_game("ПОСТАВЩИКИ", "SUPPLIERS"), Vector2(65, 430), 42, WHITE)
    _txt(tr_game("Запчасти и аксессуары", "Parts and accessories"), Vector2(65, 505), 30, BLUE)
    var items := [{"id":"screen","name":"Экран / Screen","cost":4200},{"id":"battery","name":"Батарея / Battery","cost":2300},{"id":"charger","name":"Зарядка / Charger","cost":550},{"id":"case","name":"Чехол / Case","cost":350}]
    for i in range(items.size()):
        var item: Dictionary = items[i]
        var y := 560 + i * 260
        _panel(Rect2(65, y, 1040, 230), PANEL)
        _txt(str(item["name"]), Vector2(95, y + 75), 37, WHITE)
        _txt(_money(int(item["cost"])) + " ₽", Vector2(95, y + 135), 33, GOLD)
        _button(Rect2(650, y + 55, 425, 120), tr_game("ЗАКАЗАТЬ", "ORDER"), "order_" + str(item["id"]))
    _txt(tr_game("Заказы в пути", "Pending deliveries") + ": " + str(orders.size()), Vector2(65, 1720), 33, WHITE)
    _txt(tr_game("Доставка: сегодня или завтра (по заказу)", "Delivery: today or tomorrow"), Vector2(65, 1790), 28, BLUE)

func _draw_repair() -> void:
    _txt(tr_game("РЕМОНТНАЯ МАСТЕРСКАЯ", "REPAIR WORKBENCH"), Vector2(65, 435), 40, WHITE)
    _panel(Rect2(65, 520, 1040, 600), PANEL)
    _txt("📱", Vector2(410, 850), 230, WHITE)
    _txt(tr_game("Этап ремонта", "Repair stage") + ": " + str(repair_stage + 1) + "/4", Vector2(100, 1050), 35, GOLD)
    var stages_ru := ["Осмотреть устройство", "Снять заднюю крышку", "Отсоединить шлейф", "Заменить деталь и проверить"]
    var stages_en := ["Inspect device", "Remove back cover", "Disconnect flex cable", "Replace part and test"]
    _txt(stages_ru[repair_stage] if locale == "ru" else stages_en[repair_stage], Vector2(65, 1240), 36, WHITE)
    _button(Rect2(65, 1340, 1040, 145), tr_game("ВЫПОЛНИТЬ ДЕЙСТВИЕ", "PERFORM ACTION"), "repair_step")
    _txt(tr_game("Ошибки могут повредить дополнительные детали", "Mistakes may damage other components"), Vector2(65, 1560), 28, BLUE)

func _draw_report() -> void:
    _txt(tr_game("СМЕНА ЗАВЕРШЕНА", "DAY COMPLETE"), Vector2(65, 460), 46, GOLD)
    _panel(Rect2(65, 580, 1040, 350), PANEL)
    _txt(tr_game("День", "Day") + ": " + str(day), Vector2(105, 665), 42, WHITE)
    _txt(tr_game("Баланс", "Balance") + ": " + _money(money) + " ₽", Vector2(105, 740), 42, WHITE)
    _txt(tr_game("Аренда списана: 1 000 ₽", "Rent charged: 1,000 RUB"), Vector2(105, 820), 32, BLUE)
    _button(Rect2(65, 1040, 1040, 150), tr_game("ОТКРЫТЬ НОВЫЙ ДЕНЬ", "START NEXT DAY"), "new_day")

func _iso_box(center: Vector2, width: float, height: float, color: Color) -> void:
    var top := PackedVector2Array([center + Vector2(0, -height), center + Vector2(width/2, -height/2), center, center + Vector2(-width/2, -height/2)])
    draw_colored_polygon(top, color.lightened(0.23))
    draw_colored_polygon(PackedVector2Array([center, center + Vector2(width/2,-height/2), center + Vector2(width/2,height/2), center + Vector2(0,height)]), color)
    draw_colored_polygon(PackedVector2Array([center, center + Vector2(-width/2,-height/2), center + Vector2(-width/2,height/2), center + Vector2(0,height)]), color.darkened(0.25))

func _panel(rect: Rect2, color: Color) -> void:
    draw_rect(rect, color)

func _txt(value: String, pos: Vector2, font_size: int, color: Color) -> void:
    draw_string(font, pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _button(rect: Rect2, label: String, action: String) -> void:
    draw_rect(rect, Color("#31577c"))
    draw_string(font, rect.position + Vector2(18, rect.size.y / 2 + 12), label, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 30, 31, WHITE)
    tap_zones.append({"rect":rect,"action":action})

func _money(value: int) -> String:
    var s := str(value)
    var result := ""
    while s.length() > 3:
        result = " " + s.substr(s.length() - 3) + result
        s = s.substr(0, s.length() - 3)
    return s + result

func _gui_input(event: InputEvent) -> void:
    if event is InputEventScreenTouch and event.pressed:
        _handle_tap(event.position)
    elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        _handle_tap(event.position)

func _handle_tap(pos: Vector2) -> void:
    var scale_factor: float = min(size.x / 1170.0, size.y / 2532.0)
    var origin := (size - Vector2(1170, 2532) * scale_factor) / 2.0
    var local := (pos - origin) / scale_factor
    for zone in tap_zones:
        if zone["rect"].has_point(local):
            _act(str(zone["action"]))
            queue_redraw()
            accept_event()
            return
    if view == "shop" and local.y > 490 and local.y < 1200:
        target = local
    queue_redraw()

func _act(action: String) -> void:
    if action == "language":
        locale = "en" if locale == "ru" else "ru"
    elif action in ["shop", "inventory", "supplier"]:
        view = action
    elif action == "counter":
        target = Vector2(550, 1080)
        if not customer.is_empty():
            view = "customer"
        else:
            message = tr_game("Ждём покупателя", "Waiting for a customer")
    elif action == "repair":
        target = Vector2(550, 1020)
        repair_stage = 0
        view = "repair"
    elif action == "speed1":
        speed = 1.0
    elif action == "speed2":
        if customer.is_empty() and open:
            speed = 2.0
    elif action == "new_day":
        _new_day()
    elif action == "decline":
        _finish_customer()
    elif action.begins_with("inspect_"):
        var part := action.trim_prefix("inspect_")
        if not inspected.has(part):
            inspected.append(part)
            patience = maxi(0, patience - 3)
    elif action == "offer_down":
        offer = maxi(1000, offer - 1000)
    elif action == "offer_up":
        offer += 1000
    elif action == "offer":
        _negotiate()
    elif action == "diagnose_repair":
        view = "repair"
        repair_stage = 0
        message = tr_game("Диагностируйте и замените деталь", "Diagnose and replace the part")
    elif action == "repair_step":
        _repair_step()
    elif action == "sell_phone":
        if inventory.is_empty():
            message = tr_game("Нет телефонов для продажи", "No phones in stock")
        else:
            var phone: Dictionary = inventory.pop_front()
            money += int(phone.get("price", 20000))
            reputation = minf(5.0, reputation + 0.05)
            message = tr_game("Телефон продан!", "Phone sold!")
            _finish_customer()
    elif action in ["sell_charger", "sell_case"]:
        var item := "charger" if action == "sell_charger" else "case"
        if stock.get(item, 0) > 0:
            stock[item] -= 1
            money += 1200 if item == "charger" else 900
            _finish_customer()
            message = tr_game("Товар продан!", "Item sold!")
        else:
            message = tr_game("Нет на складе", "Out of stock")
    elif action.begins_with("order_"):
        _order(action.trim_prefix("order_"))
    _save_game()

func _negotiate() -> void:
    var ask := int(customer.get("ask", 25000))
    var faults := int(customer.get("defects", []).size())
    var minimum := maxi(2000, ask - faults * 1900 - randi_range(500, 2800))
    if offer >= minimum and money >= offer:
        money -= offer
        inventory.append({"id":next_id,"model":customer.get("model", "Phone"),"condition":"used","price":ask + 4000,"defects":customer.get("defects", [])})
        next_id += 1
        message = tr_game("Телефон куплен за ", "Phone bought for ") + _money(offer) + " ₽"
        _finish_customer()
    else:
        patience = maxi(0, patience - randi_range(12, 30))
        message = tr_game("Клиент не согласен. Попробуйте ещё.", "Customer refused. Try again.")
        if patience == 0:
            message = tr_game("Клиент ушёл после торга", "Customer left after bargaining")
            _finish_customer()

func _repair_step() -> void:
    if repair_stage < 3:
        repair_stage += 1
        if randf() < 0.08:
            var cost := 700
            money -= cost
            message = tr_game("Повреждён шлейф! Деталь куплена: 700 ₽", "Flex damaged! Replacement: 700 RUB")
    else:
        if stock.get("battery", 0) > 0:
            stock["battery"] -= 1
        elif money >= 2300:
            money -= 2300
        else:
            message = tr_game("Недостаточно денег на запчасть", "Not enough money for part")
            return
        money += 4300
        reputation = minf(5.0, reputation + 0.1)
        message = tr_game("Ремонт выполнен! +4 300 ₽", "Repair complete! +4,300 RUB")
        repair_stage = 0
        _finish_customer()

func _order(item: String) -> void:
    var prices := {"screen":4200,"battery":2300,"charger":550,"case":350}
    var price: int = int(prices.get(item, 0))
    if money < price:
        message = tr_game("Недостаточно средств", "Insufficient funds")
        return
    money -= price
    var days := 0 if randf() < 0.35 else 1
    if days == 0:
        stock[item] = stock.get(item, 0) + 1
        message = tr_game("Доставка сегодня: товар получен", "Same-day delivery received")
    else:
        orders.append({"item":item,"count":1,"days":days})
        message = tr_game("Заказ оформлен: доставка завтра", "Order placed: arrives tomorrow")

func _finish_customer() -> void:
    customer.clear()
    next_customer = randf_range(10, 28)
    view = "shop"

func _save_game() -> void:
    var data := {"locale":locale,"money":money,"day":day,"hour":hour,"open":open,"reputation":reputation,"stock":stock,"inventory":inventory,"orders":orders,"next_id":next_id}
    var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
    if file:
        file.store_string(JSON.stringify(data))

func _load_game() -> void:
    if not FileAccess.file_exists(SAVE_PATH):
        return
    var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
    if not file:
        return
    var data = JSON.parse_string(file.get_as_text())
    if not data is Dictionary:
        return
    locale = str(data.get("locale", "ru"))
    money = int(data.get("money", 150000))
    day = int(data.get("day", 1))
    hour = float(data.get("hour", 9.0))
    open = bool(data.get("open", true))
    reputation = float(data.get("reputation", 2.0))
    stock = data.get("stock", stock)
    inventory = data.get("inventory", [])
    orders = data.get("orders", [])
    next_id = int(data.get("next_id", 1))
    if not open:
        view = "report"
