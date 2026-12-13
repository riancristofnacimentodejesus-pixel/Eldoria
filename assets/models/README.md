# Modelos 3D

Os arquivos GLB deste diretório são baixados pelo workflow Android durante a compilação, a partir dos artefatos 3D já usados nas versões anteriores de Crônicas do Véu.

Arquivos preparados pelo build:
- `male.glb`: personagem masculino.
- `female.glb`: personagem feminino.
- `dragon.glb`: dragão guardião.

O workflow valida o cabeçalho GLB e rejeita arquivos que dependam de compressões de malha não suportadas pelo importador Godot 4.4. Os modelos são incluídos no APK; não são substituídos por bonecos geométricos.
