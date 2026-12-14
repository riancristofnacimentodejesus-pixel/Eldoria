extends Node
class_name CharacterProgression

signal stats_changed
signal level_up(new_level: int)

var level := 1
var experience := 0
var unspent_attribute_points := 0
var attributes := {"strength": 5, "agility": 5, "intelligence": 5, "vitality": 5}
var base_health := 100.0
var base_mana := 100.0

func _ready() -> void:
    load_progression()

func save_progression() -> void:
    var file := ConfigFile.new()
    file.set_value("character", "level", level)
    file.set_value("character", "experience", experience)
    file.set_value("character", "unspent_attribute_points", unspent_attribute_points)
    file.set_value("character", "attributes", attributes)
    file.save("user://eldoria_progression.cfg")

func load_progression() -> void:
    var file := ConfigFile.new()
    if file.load("user://eldoria_progression.cfg") != OK:
        return
    level = maxi(1, int(file.get_value("character", "level", 1)))
    experience = maxi(0, int(file.get_value("character", "experience", 0)))
    unspent_attribute_points = maxi(0, int(file.get_value("character", "unspent_attribute_points", 0)))
    var saved_attributes: Dictionary = file.get_value("character", "attributes", {})
    for attribute in attributes.keys():
        attributes[attribute] = maxi(1, int(saved_attributes.get(attribute, attributes[attribute])))
    stats_changed.emit()

func experience_to_next_level() -> int:
    return 100 + (level - 1) * 65 + int(pow(maxi(0, level - 1), 1.35) * 18.0)

func add_experience(amount: int) -> void:
    if amount <= 0:
        return
    experience += amount
    while experience >= experience_to_next_level():
        experience -= experience_to_next_level()
        level += 1
        unspent_attribute_points += 3
        level_up.emit(level)
    stats_changed.emit()

func spend_attribute_point(attribute: String) -> bool:
    if unspent_attribute_points <= 0 or not attributes.has(attribute):
        return false
    attributes[attribute] = int(attributes[attribute]) + 1
    unspent_attribute_points -= 1
    stats_changed.emit()
    return true

func get_max_health() -> float:
    return base_health + float(attributes.vitality) * 12.0 + float(level - 1) * 8.0

func get_max_mana() -> float:
    return base_mana + float(attributes.intelligence) * 10.0 + float(level - 1) * 5.0

func get_attack_power() -> float:
    return 6.0 + float(attributes.strength) * 2.0 + float(level - 1) * 1.5

func get_critical_chance() -> float:
    return clampf(0.05 + float(attributes.agility) * 0.004, 0.05, 0.45)
