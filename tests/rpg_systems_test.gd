extends SceneTree

const Inventory = preload("res://scripts/inventory_system.gd")
const Progression = preload("res://scripts/character_progression.gd")
const Skills = preload("res://scripts/skill_system.gd")
const Quests = preload("res://scripts/quest_system.gd")
const Items = preload("res://scripts/item_database.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var inventory = Inventory.new()
    root.add_child(inventory)
    assert(inventory.add_item("veil_herb", 4) == 0)
    assert(inventory.count_item("veil_herb") == 4)
    assert(inventory.remove_item("veil_herb", 2))
    assert(inventory.count_item("veil_herb") == 2)
    assert(inventory.add_item("iron_sword", 1) == 0)
    var sword_slot := -1
    for i in range(inventory.slots.size()):
        if inventory.slots[i].item_id == "iron_sword":
            sword_slot = i
            break
    assert(sword_slot >= 0)
    assert(inventory.equip_from_inventory(sword_slot))
    assert(inventory.equipment.main_hand == "iron_sword")
    assert(inventory.get_total_weight() >= 0.0)

    var progression = Progression.new()
    root.add_child(progression)
    progression.add_experience(100)
    assert(progression.level == 2)
    assert(progression.unspent_attribute_points == 3)
    assert(progression.spend_attribute_point("vitality"))
    assert(progression.get_max_health() > 100.0)
    progression.save_progression()
    var loaded_progression = Progression.new()
    root.add_child(loaded_progression)
    assert(loaded_progression.level == progression.level)
    assert(loaded_progression.attributes.vitality == progression.attributes.vitality)

    var skills = Skills.new()
    root.add_child(skills)
    assert(skills.can_use("arcane_bolt"))
    var arcane_bolt: Dictionary = skills.use_skill("arcane_bolt")
    assert(not arcane_bolt.is_empty())
    assert(float(arcane_bolt.get("cooldown", 0.0)) == 0.48)
    assert(float(arcane_bolt.get("damage", 0.0)) == 18.0)
    assert(not skills.can_use("arcane_bolt"))
    skills.grant_skill_point()
    assert(skills.unlock_skill("veil_burst"))
    skills.save_skills()
    var loaded_skills = Skills.new()
    root.add_child(loaded_skills)
    assert(loaded_skills.unlocked.has("veil_burst"))
    assert(loaded_skills.available_points == skills.available_points)

    var quests = Quests.new()
    root.add_child(quests)
    assert(quests.start_quest("first_gathering"))
    quests.report_progress("collect", "veil_herb", 3)
    assert(quests.get_quest_state("first_gathering").get("completed", false))
    assert(Items.has_item("minor_potion"))
    quests.save_quests()
    var loaded_quests = Quests.new()
    root.add_child(loaded_quests)
    assert(loaded_quests.get_quest_state("first_gathering").get("completed", false))

    print("RPG SYSTEMS TEST PASSED")
    quit(0)
