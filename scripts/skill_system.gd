extends Node
class_name SkillSystem

signal skills_changed
signal skill_unlocked(skill_id: String)

const SKILLS := {
    "arcane_bolt": {"name":"Projétil Arcano","description":"Dispara energia concentrada.","tree":"arcane","cost":0,"mana":8,"cooldown":0.48,"damage":18,"requires":[]},
    "veil_burst": {"name":"Explosão do Véu","description":"Libera uma onda de energia ao redor.","tree":"arcane","cost":1,"mana":24,"cooldown":6.0,"damage":42,"requires":["arcane_bolt"]},
    "ember_edge": {"name":"Lâmina Ígnea","description":"Reveste a arma com energia flamejante.","tree":"weapon","cost":1,"mana":16,"cooldown":8.0,"damage":28,"requires":[]},
    "wind_step": {"name":"Passo do Vento","description":"Amplia a distância da esquiva.","tree":"mobility","cost":1,"mana":12,"cooldown":5.0,"damage":0,"requires":[]}
}

var unlocked: Dictionary = {"arcane_bolt": true}
var available_points := 0
var cooldowns: Dictionary = {}

func _ready() -> void:
    load_skills()

func save_skills() -> void:
    var file := ConfigFile.new()
    file.set_value("skills", "unlocked", unlocked)
    file.set_value("skills", "available_points", available_points)
    file.save("user://eldoria_skills.cfg")

func load_skills() -> void:
    var file := ConfigFile.new()
    if file.load("user://eldoria_skills.cfg") != OK:
        return
    var saved_unlocked: Dictionary = file.get_value("skills", "unlocked", {"arcane_bolt": true})
    unlocked = {"arcane_bolt": true}
    for skill_id in saved_unlocked.keys():
        if SKILLS.has(skill_id) and bool(saved_unlocked[skill_id]):
            unlocked[skill_id] = true
    available_points = maxi(0, int(file.get_value("skills", "available_points", 0)))
    skills_changed.emit()

func _process(delta: float) -> void:
    for skill_id in cooldowns.keys():
        cooldowns[skill_id] = maxf(0.0, float(cooldowns[skill_id]) - delta)

func unlock_skill(skill_id: String) -> bool:
    if not SKILLS.has(skill_id) or unlocked.has(skill_id):
        return false
    var skill: Dictionary = SKILLS[skill_id]
    if available_points < int(skill.cost):
        return false
    for prerequisite in skill.requires:
        if not unlocked.has(prerequisite):
            return false
    available_points -= int(skill.cost)
    unlocked[skill_id] = true
    skill_unlocked.emit(skill_id)
    skills_changed.emit()
    return true

func can_use(skill_id: String) -> bool:
    return unlocked.has(skill_id) and float(cooldowns.get(skill_id, 0.0)) <= 0.0

func use_skill(skill_id: String) -> Dictionary:
    if not can_use(skill_id):
        return {}
    var skill: Dictionary = SKILLS.get(skill_id, {})
    if skill.is_empty():
        return {}
    cooldowns[skill_id] = float(skill.cooldown)
    return skill.duplicate(true)

func grant_skill_point(amount: int = 1) -> void:
    if amount > 0:
        available_points += amount
        skills_changed.emit()
