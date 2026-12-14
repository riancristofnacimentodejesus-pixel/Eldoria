extends Node
class_name QuestSystem

signal quest_started(quest_id: String)
signal quest_progress_changed(quest_id: String, objective_id: String, current: int, target: int)
signal quest_completed(quest_id: String)

const QUESTS := {
    "first_gathering": {
        "title":"Sinais na margem",
        "description":"Reúna recursos nas proximidades do rio.",
        "objectives":[{"id":"collect_veil_herb","type":"collect","target_id":"veil_herb","target":3}],
        "rewards":{"experience":60,"items":{"minor_potion":1}}
    },
    "guardian_hunt": {
        "title":"O guardião desperto",
        "description":"Derrote o guardião que protege as ruínas.",
        "objectives":[{"id":"defeat_veil_dragon","type":"defeat","target_id":"veil_dragon","target":1}],
        "rewards":{"experience":180,"items":{"veil_shard":2}}
    }
}

var active: Dictionary = {}
var completed: Dictionary = {}

func _ready() -> void:
    load_quests()

func save_quests() -> void:
    var file := ConfigFile.new()
    file.set_value("quests", "active", active)
    file.set_value("quests", "completed", completed)
    file.save("user://eldoria_quests.cfg")

func load_quests() -> void:
    var file := ConfigFile.new()
    if file.load("user://eldoria_quests.cfg") != OK:
        return
    var saved_active: Dictionary = file.get_value("quests", "active", {})
    active.clear()
    for quest_id in saved_active.keys():
        if QUESTS.has(quest_id) and saved_active[quest_id] is Dictionary:
            var entry: Dictionary = saved_active[quest_id]
            var progress: Dictionary = entry.get("progress", {})
            var valid_progress := {}
            for objective in QUESTS[quest_id].objectives:
                valid_progress[objective.id] = clampi(int(progress.get(objective.id, 0)), 0, int(objective.target))
            active[quest_id] = {"data": QUESTS[quest_id].duplicate(true), "progress": valid_progress}
    var saved_completed: Dictionary = file.get_value("quests", "completed", {})
    completed.clear()
    for quest_id in saved_completed.keys():
        if QUESTS.has(quest_id) and bool(saved_completed[quest_id]):
            completed[quest_id] = true

func start_quest(quest_id: String) -> bool:
    if not QUESTS.has(quest_id) or active.has(quest_id) or completed.has(quest_id):
        return false
    var quest: Dictionary = QUESTS[quest_id].duplicate(true)
    var progress := {}
    for objective in quest.objectives:
        progress[objective.id] = 0
    active[quest_id] = {"data":quest,"progress":progress}
    quest_started.emit(quest_id)
    save_quests()
    return true

func report_progress(event_type: String, target_id: String, amount: int = 1) -> void:
    if amount <= 0:
        return
    for quest_id in active.keys():
        var entry: Dictionary = active[quest_id]
        for objective in entry.data.objectives:
            if objective.type != event_type or objective.target_id != target_id:
                continue
            var current: int = int(entry.progress[objective.id])
            var target: int = int(objective.target)
            current = mini(target, current + amount)
            entry.progress[objective.id] = current
            quest_progress_changed.emit(quest_id, objective.id, current, target)
        if _is_complete(entry):
            completed[quest_id] = true
            active.erase(quest_id)
            quest_completed.emit(quest_id)
    save_quests()

func _is_complete(entry: Dictionary) -> bool:
    for objective in entry.data.objectives:
        if int(entry.progress[objective.id]) < int(objective.target):
            return false
    return true

func get_quest_state(quest_id: String) -> Dictionary:
    if active.has(quest_id):
        return active[quest_id].duplicate(true)
    if completed.has(quest_id):
        return {"completed":true,"data":QUESTS[quest_id].duplicate(true)}
    return {}
