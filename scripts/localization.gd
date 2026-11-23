class_name ShopLocale
extends RefCounted
static var language: String = "ru"
const TEXT: Dictionary = {
 "shop": ["FLASHMOBILE / МАГАЗИН", "FLASHMOBILE / SHOP"],
 "time": ["День 1   ·   09:00", "Day 1   ·   09:00"],
 "hint": ["Касание пола — идти · Потяните — камера\nДва пальца / колесо — масштаб", "Tap floor to walk · Drag to orbit\nPinch / wheel to zoom"],
 "bench": ["К ремонтному столу", "Walk to workbench"],
 "inspect": ["Осмотреть телефон", "Inspect phone"],
 "back": ["Вернуться в магазин", "Back to shop"],
 "phone": ["ASTRA ONE / ОСМОТР", "ASTRA ONE / INSPECTION"],
 "phone_hint": ["Потяните — вращать · Сведите пальцы — масштаб\nОсмотрите устройство · Поверните, чтобы увидеть корпус", "Drag to orbit · Pinch to zoom\nInspect the device · Rotate to see the body"],
 "pause": ["Пауза и настройки", "Pause & settings"],
 "resume": ["Продолжить", "Resume"],
 "motion": ["Уменьшение движения", "Reduced motion"],
 "waiting": ["Клиент направляется к стойке", "Customer is walking to the counter"],
 "talk": ["Алексей · Нужна диагностика телефона", "Alex · My phone needs a diagnosis"],
 "blocked": ["Здесь нет свободного прохода", "No reachable floor here"],
 "approach": ["Подойдите к рабочему столу", "Approach the workbench"],
 "loading": ["Подготовка магазина…", "Preparing shop…"]
}
static func text(key: String) -> String:
 var values: Array = TEXT.get(key, [key, key])
 return str(values[0 if language == "ru" else 1])
