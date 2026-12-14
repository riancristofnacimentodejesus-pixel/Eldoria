extends Node
class_name InventorySystem

signal inventory_changed
signal equipment_changed(slot: String, item_id: String)
signal item_added(item_id: String, amount: int)
signal item_removed(item_id: String, amount: int)

const ItemData = preload("res://scripts/item_database.gd")
const DEFAULT_CAPACITY := 30
const EQUIPMENT_SLOTS := ["main_hand", "off_hand", "head", "chest", "legs", "hands", "feet", "neck", "ring", "wings", "mount"]

var capacity := DEFAULT_CAPACITY
var slots: Array[Dictionary] = []
var equipment: Dictionary = {}

func _ready() -> void:
    _ensure_capacity()
    for slot_name in EQUIPMENT_SLOTS:
        equipment[slot_name] = ""

func _ensure_capacity() -> void:
    while slots.size() < capacity:
        slots.append({"item_id": "", "amount": 0})

func add_item(item_id: String, amount: int = 1) -> int:
    if amount <= 0 or not ItemData.has_item(item_id):
        return amount
    var definition := ItemData.get_item(item_id)
    var remaining := amount
    var stack_limit: int = int(definition.get("max_stack", 1))
    for index in range(slots.size()):
        if slots[index].item_id == item_id and int(slots[index].amount) < stack_limit:
            var moved: int = mini(remaining, stack_limit - int(slots[index].amount))
            slots[index].amount = int(slots[index].amount) + moved
            remaining -= moved
            if remaining == 0:
                break
    if remaining > 0:
        for index in range(slots.size()):
            if slots[index].item_id == "":
                var moved: int = mini(remaining, stack_limit)
                slots[index] = {"item_id": item_id, "amount": moved}
                remaining -= moved
                if remaining == 0:
                    break
    var accepted := amount - remaining
    if accepted > 0:
        item_added.emit(item_id, accepted)
        inventory_changed.emit()
    return remaining

func remove_item(item_id: String, amount: int = 1) -> bool:
    if amount <= 0 or count_item(item_id) < amount:
        return false
    var remaining := amount
    for index in range(slots.size() - 1, -1, -1):
        if slots[index].item_id != item_id:
            continue
        var removed: int = mini(remaining, int(slots[index].amount))
        slots[index].amount = int(slots[index].amount) - removed
        remaining -= removed
        if int(slots[index].amount) <= 0:
            slots[index] = {"item_id": "", "amount": 0}
        if remaining == 0:
            break
    item_removed.emit(item_id, amount)
    inventory_changed.emit()
    return true

func count_item(item_id: String) -> int:
    var total := 0
    for slot in slots:
        if slot.item_id == item_id:
            total += int(slot.amount)
    return total

func move_slot(from_index: int, to_index: int) -> bool:
    if from_index < 0 or to_index < 0 or from_index >= slots.size() or to_index >= slots.size() or from_index == to_index:
        return false
    var temp: Dictionary = slots[from_index].duplicate(true)
    slots[from_index] = slots[to_index].duplicate(true)
    slots[to_index] = temp
    inventory_changed.emit()
    return true

func equip_from_inventory(index: int) -> bool:
    if index < 0 or index >= slots.size():
        return false
    var item_id: String = str(slots[index].item_id)
    if item_id.is_empty():
        return false
    var definition := ItemData.get_item(item_id)
    var target_slot: String = str(definition.get("slot", ""))
    if target_slot.is_empty() or not EQUIPMENT_SLOTS.has(target_slot):
        return false
    var old_item: String = str(equipment.get(target_slot, ""))
    equipment[target_slot] = item_id
    slots[index] = {"item_id": old_item, "amount": 1 if not old_item.is_empty() else 0}
    equipment_changed.emit(target_slot, item_id)
    inventory_changed.emit()
    return true

func get_total_weight() -> float:
    var total := 0.0
    for slot in slots:
        if slot.item_id.is_empty():
            continue
        var definition := ItemData.get_item(slot.item_id)
        total += float(definition.get("weight", 0.0)) * int(slot.amount)
    return total

func save_inventory() -> void:
    var file := ConfigFile.new()
    file.set_value("inventory", "capacity", capacity)
    file.set_value("inventory", "slots", slots)
    file.set_value("inventory", "equipment", equipment)
    file.save("user://eldoria_inventory.cfg")

func load_inventory() -> void:
    var file := ConfigFile.new()
    if file.load("user://eldoria_inventory.cfg") != OK:
        _ensure_capacity()
        return
    capacity = clampi(int(file.get_value("inventory", "capacity", DEFAULT_CAPACITY)), DEFAULT_CAPACITY, 120)
    slots.clear()
    var saved_slots: Array = file.get_value("inventory", "slots", [])
    for saved_slot in saved_slots:
        if saved_slot is Dictionary:
            slots.append({"item_id": str(saved_slot.get("item_id", "")), "amount": maxi(0, int(saved_slot.get("amount", 0)))})
    equipment = file.get_value("inventory", "equipment", {})
    _ensure_capacity()
    for slot_name in EQUIPMENT_SLOTS:
        if not equipment.has(slot_name):
            equipment[slot_name] = ""
    inventory_changed.emit()
    equipment_changed.emit("", "")
