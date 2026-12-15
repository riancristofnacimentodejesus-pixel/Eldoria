# Eldoria — assets prontos e mapa gigante (plano em fases)

Direção do Ryan: aproveitar modelos prontos da internet (criaturas, natureza,
construções) em vez de geometria procedural, e crescer para um mapa gigante
com oceano. Limite total do jogo: 15 GB no máximo — na prática, miramos
muito abaixo: APK inicial enxuto (meta < 300 MB) e assets otimizados para
Android fraco (4 GB RAM). Catálogo completo pesquisado fica no workspace do
projeto (`catalogo-modelos-3d.md`).

## Assets prontos escolhidos (licença livre)

| Uso | Asset | Fonte | Licença | Tamanho/tris estimado |
|---|---|---|---|---|
| Floresta (preenchimento) | Stylized Nature MegaKit (40 árvores + plantas/rochas) | Quaternius (itch.io) | CC0 (parte grátis) | ~3,6k tris/árvore, glTF |
| Árvore ancestral (herói) | Knotted Oak Tree | Sketchfab | CC0 | 19k tris → decimar p/ 6–8k, textura 1K |
| Heróis + animações | KayKit Adventurers + Character Animations (161) | KayKit (itch.io) | CC0 | ~6,5k tris/herói, glTF |
| Dragão-chefe | Ashwing Drake Lite | Literock (itch.io) | Grátis comercial, sem redistribuir | 12k tris, 61 ossos, 6 animações |
| Vila/castelo/ruínas/props | Medieval Collection (203 modelos) | Avramania (itch.io) | CC0 | 1 material, levíssimo |
| Texturas do chão/pedra/madeira | Poly Haven + ambientCG (1K JPG) | polyhaven.com / ambientcg.com | CC0 | 1K por textura |
| Criaturas variadas | Ultimate Monsters / animais animados | Quaternius | CC0 (conferir pack) | baixo, glTF/FBX |

Regras: guardar print da licença de cada asset ao baixar; textura 512 padrão
(1K só herói/chão); árvore comum 1,5–3,5k tris; MultiMesh + LOD para
preenchimento. Evitar TurboSquid/Free3D/CGTrader free (licenças restritivas).

## Como entram no build

Mesmo caminho já usado para `male/female/dragon.glb`: o workflow de build
baixa os arquivos para `assets/models/` (ou `assets/natureza/`, etc.) antes
do import do Godot, com verificação de tamanho/formato. Assets grandes ou de
fonte sem link direto estável entram versionados no repositório em pasta
própria, com a fonte registrada aqui. Nada de download em runtime para o
conteúdo principal.

## Mapa gigante com oceano — em fases (honesto: não é uma rodada só)

1. **Base jogável (agora):** vale atual claro, loading que nunca trava,
   câmera/spawn/HUD funcionais, árvores prontas substituindo as procedurais.
2. **Costa e oceano:** expandir o terreno para o sul/leste com praia e um
   plano de oceano grande com shader leve; porto simples com assets
   Avramania/KayKit; barco como prop. Terreno em chunks (ex.: células de
   130 m) carregados ao redor do jogador, LOD e névoa controlando a vista.
3. **Regiões:** novas áreas (floresta densa, montanha, deserto, cidade) como
   chunks próprios com seus packs de assets; streaming por distância e
   orçamento fixo de tris/texturas por chunk para não quebrar o Android.
4. **Conteúdo:** criaturas prontas por região, NPCs, missões simples.

Orçamento de tamanho: APK inicial < 300 MB; cada região nova < 100 MB de
assets otimizados; teto absoluto do projeto bem abaixo dos 15 GB.
