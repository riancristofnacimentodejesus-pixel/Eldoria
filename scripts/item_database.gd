extends RefCounted
class_name ItemDatabase

# Dados-base locais; itens novos devem receber IDs estáveis e raridade explícita.
const ITEMS := {
    "veil_herb": {"name":"Erva do Véu","type":"material","rarity":"common","max_stack":99,"weight":0.1,"description":"Folhas luminosas usadas em poções."},
    "river_stone": {"name":"Pedra de Rio","type":"material","rarity":"common","max_stack":99,"weight":0.4,"description":"Pedra lisa encontrada nas margens."},
    "ancient_ore": {"name":"Minério Antigo","type":"material","rarity":"uncommon","max_stack":50,"weight":1.2,"description":"Minério marcado por energia arcana."},
    "minor_potion": {"name":"Poção de Vitalidade","type":"consumable","rarity":"common","max_stack":20,"weight":0.3,"description":"Recupera 35 pontos de vitalidade.","heal":35},
    "veil_shard": {"name":"Fragmento do Véu","type":"quest","rarity":"rare","max_stack":20,"weight":0.05,"description":"Fragmento instável de energia mágica."},
    "iron_sword": {"name":"Espada de Ferro","type":"weapon","rarity":"common","max_stack":1,"weight":3.5,"description":"Uma espada confiável para iniciantes.","slot":"main_hand","attack":8}
}

static func get_item(item_id: String) -> Dictionary:
    return ITEMS.get(item_id, {}).duplicate(true)

static func has_item(item_id: String) -> bool:
    return ITEMS.has(item_id)
