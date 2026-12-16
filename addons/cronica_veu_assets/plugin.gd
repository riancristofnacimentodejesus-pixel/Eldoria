@tool
extends EditorPlugin

## O repositório só aceita arquivos de texto pelo conector, então o
## ícone e a splash PNG viajam em base64 e são decodificados aqui,
## no import do CI, antes da exportação Android. Sem isto o Godot
## mostrava o robô dele como ícone e splash (relato do Ryan).

func _enter_tree() -> void:
	_decode("res://icon.png.b64", "res://icon.png")
	_decode("res://splash.png.b64", "res://splash.png")

func _decode(b64_path: String, out_path: String) -> void:
	if not FileAccess.file_exists(b64_path):
		return
	var raw := Marshalls.base64_to_raw(FileAccess.get_file_as_string(b64_path).strip_edges())
	if raw.size() < 1024:
		return
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_buffer(raw)
		f.close()
		print("CRONICA_VEU_ASSET decoded ", out_path, " bytes=", raw.size())
