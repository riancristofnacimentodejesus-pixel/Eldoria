# Eldoria — Vale do Véu

Projeto original de RPG de fantasia medieval 3D para Android, desenvolvido em Godot 4.4.

## Etapa gráfica 01

A cena inicial constrói uma região de exploração livre chamada **Vale do Véu**, com:

- terreno contínuo em malha de alta resolução, com relevo e variação de materiais por altura e inclinação;
- floresta com troncos, ramificações e copas em camadas, além de raízes expostas, arbustos, samambaias, gramíneas e flores silvestres;
- rio sinuoso com material animado, queda d'água, poço de água e partículas de névoa;
- afloramentos rochosos, pedras cobertas de musgo, trilha antiga, ponte e ruínas arcanas;
- céu procedural, luz de fim de tarde, sombras, névoa atmosférica e pontos de luz ambiental;
- câmera livre com arraste e zoom por gesto de pinça, em orientação horizontal.

Os elementos ambientais desta primeira versão são malhas procedurais originais geradas pelo projeto. Não são personagens finais nem substituem os modelos de personagens e criaturas que serão produzidos em etapas próprias. A região é uma área de validação visual e de navegação, não a totalidade dos continentes do MMO.

## Direção técnica

- Godot 4.4.1, renderizador Compatibility para Android.
- Orientação horizontal (landscape).
- Alvo Android ARM64.
- Pipeline de exportação APK pelo GitHub Actions.
- MultiMesh para instâncias repetidas de vegetação e rochas.

## Abrir e testar

Abra o projeto no Godot 4.4.x e execute `scenes/main.tscn`. Arraste na tela para girar a câmera; use dois dedos para aproximar ou afastar. No desktop, arraste com o botão esquerdo e use a roda do mouse para zoom.

## APK

O workflow `.github/workflows/android-build.yml` compila um APK de depuração e publica o artefato `Eldoria-Android-APK` por 14 dias quando a execução termina com sucesso. A compilação anterior falhou antes da importação do projeto porque o container não tinha `curl`; o workflow agora instala `curl`, `unzip` e certificados antes de baixar os templates. A nova execução ainda precisa confirmar que o APK exporta corretamente.
