# Créditos e plugins — Eldoria

Projeto em Godot 4.4. Plugins instalados na cópia `visual-v3/project/addons/`
e ativados em `project.godot` (`[editor_plugins]` + autoloads que cada um
registra). Publicado no repo; os addons em si ficam na cópia de trabalho
(não cabem no conector do GitHub), o Jolt embutido vai no APK.

| Plugin | Versão | Licença | Tamanho na cópia | Instalado? | Uso / impacto Android |
|---|---|---|---|---|---|
| Terrain3D (TokisanGames) | v1.0.2-stable | MIT | 31 MB (binários Linux+Android e brushes do editor) | Sim, ativado | GDExtension com binário Android arm64/arm32 no release. **Mapa NÃO migrado**: o terreno aprovado continua o atual; Terrain3D fica disponível p/ teste comparativo futuro (screenshot/FPS) antes de qualquer migração. No APK entraria só a `.so` Android release (~2,8 MB arm64). Se migrar um dia: material.max_regions ~128, texturas ETC2/ASTC, mobile é experimental. |
| Godot Jolt | embutido no Godot 4.4 | MIT (Jolt Physics) | 0 (sem download) | Sim, ativado via `physics/3d/physics_engine="Jolt Physics"` | Física toda testada com Jolt no harness (22/22). Sem custo de tamanho; em geral mais rápido/estável que o Godot Physics em cenas com muitos colisores. |
| Phantom Camera (ramokz) | v0.9.4.2 | MIT | 1,2 MB | Sim, ativado (+ autoload PhantomCameraManager) | GDScript puro. Câmera atual **não** foi trocada (a testada continua); fica disponível p/ cutscenes/câmeras dinâmicas futuras. Custo runtime: um autoload ocioso. |
| ProtonScatter (HungryProton) | 4.0 | MIT | 1,3 MB (demos removidas) | Sim, ativado | Ferramenta de **editor** p/ espalhar vegetação/props. Não roda no jogo; no export, excluir `addons/proton_scatter` do APK p/ não pesar. Runtime atual continua MultiMesh próprio. |
| Beehave (bitbrain) | v2.8.4 | MIT | 632 KB | Sim, ativado (+ 2 autoloads de métricas/debug) | Behavior trees p/ IA de NPC futura. Sem uso ainda; custo runtime mínimo (autoloads ociosos). |
| netfox (foxssake) | v1.25.3 (+ netfox.internals) | MIT | 340 KB | Sim, ativado (+ 5 autoloads Network*) | Multiplayer/rollback futuro (online Android será por aqui + servidor). Sem uso ainda; autoloads ociosos até conectar. |
| Dialogic | 2.0-alpha-16 (Godot 4.2+) | MIT | 5,8 MB (Example Assets removidos) | Sim, ativado (+ autoload Dialogic) | A versão atual do Dialogic 2 exige Godot 4.5+; a alpha-16 é a última claramente compatível com 4.4 e o projeto abre sem erros com ela. É **alpha antiga**: usar com cautela; alternativa futura é atualizar o Godot ou usar Dialogue Manager. Sem uso ainda. |
| GodotSteam | — | MIT (addon) / Steamworks (Valve) | — | **Não** | Steamworks exige conta de parceiro Valve e é p/ PC/Steam, não Android. Online do Eldoria no Android será netfox + servidor próprio, não Steam. Não entra no build Android. |

## Ajustes feitos na instalação (critério de tamanho)

- Terrain3D: removidos binários de Windows/macOS/iOS/Web (mantidos Linux
  p/ desenvolvimento e Android arm32/arm64 debug+release).
- ProtonScatter: removida a pasta `demos/` (12 MB). Phantom Camera:
  removidos `examples/`. Dialogic: removidos `Example Assets/`.
- Licenças MIT mantidas dentro de cada addon (`LICENSE`/`LICENSE.txt`).
- Recomendação de export Android: excluir do APK as pastas só de editor
  (ex.: `addons/terrain_3d/brushes`, `addons/proton_scatter`,
  `addons/dialogic/Editor`) — o preset de export ainda não existe nesta
  cópia, então o export Android em si **não foi testado localmente**
  (sem templates/SDK nesta máquina); o projeto abre no editor e roda
  local com todos os plugins ativos.

## Assets do mundo (já existentes)

Modelos e texturas CC0/MIT das fontes já usadas no projeto
(poly.pizza, Poly Haven, KayKit Dungeon Remastered — MIT). URLs e hashes
estão no manifesto de conteúdo (`content/manifest.json`).

## Personagens principais (escolha do Ryan: 1 + 5)

Amostras oficiais VRoid Studio (pixiv) em **CC0** — uso comercial,
modificação e redistribuição livres, sem crédito obrigatório:

- **Herói de moletom** — VRoid Hair Sample Male
  (https://opengameart.org/content/vroid-studio-cc0-models,
  arquivo `hairsample_male.zip`), otimizado p/ Redmi (texturas 512,
  sem morphs): `hero_male.glb` 4,9 MB.
- **Heroína de vestido verde (Vivi)** — AvatarSample_E / Vivi, mesmo
  pacote CC0 (`avatarsample_e.zip`), otimizada igual: `hero_vivi.glb`
  4,6 MB.

Hospedados em `content/files/*.glb.b64` (base64, pois o conector do
GitHub só publica texto) e baixados pelo manifesto de conteúdo na
primeira abertura; o jogo decodifica e valida o sha256 do GLB.
Animações (parado/andar/correr/pular/atacar) são procedurais por código
sobre o rig humanoide VRoid (`J_Bip_*`).

## Vida do vale (correnteza, clima, fauna e sons — manifesto v4)

Todos os modelos e sons abaixo são **CC0 1.0** (domínio público, uso
comercial e redistribuição livres), baixados prontos da internet —
nada de placeholder. Os modelos 3D vieram com `KHR_mesh_quantization`
obrigatório, que o Godot não importa em runtime; foram convertidos
localmente com `@gltf-transform/cli dequantize` (mesma geometria/textura,
sem quantização) e hospedados em `content/files/*.glb.b64`.

| Asset no jogo | Fonte (página) | Licença |
|---|---|---|
| `bird_hummingbird.glb` (beija-flor) | 3DAssets.dev — https://3dassets.dev/assets/birds-and-flying-creatures-hummingbird-d1e7a4e3 | CC0 1.0 |
| `bird_goldfinch.glb` (pintassilgo) | 3DAssets.dev — https://3dassets.dev/assets/birds-and-flying-creatures-goldfinch-41eb8dae | CC0 1.0 |
| `butterfly_monarch.glb` (borboleta monarca) | 3DAssets.dev — https://3dassets.dev/assets/birds-and-flying-creatures-monarch-butterfly-afa9b12d | CC0 1.0 |
| `flower_red.glb` (flores vermelhas) | 3DAssets.dev — https://3dassets.dev/assets/stylized-trees-and-rocks-kit-flower-red-07e8b96f | CC0 1.0 |
| `ambience_birds.ogg` (pássaros) | OpenGameArt, "Ambient Bird Sounds" de isaiah658 — https://opengameart.org/content/ambient-bird-sounds | CC0 |
| `ambience_rain.mp3` (chuva) | OpenGameArt, "Rain (loopable)" de Ylmir — https://opengameart.org/content/rain-loopable | CC0 |
| `ambience_river.ogg` (rio) | OpenGameArt, "40 CC0 water / splash / slime SFX" (`loop_water_02.ogg`) — https://opengameart.org/content/40-cc0-water-splash-slime-sfx | CC0 |
| `footstep_grass_1/2.ogg` (passos) | OpenGameArt, "Fantozzi's Footsteps (Grass/Sand & Stone)" — https://opengameart.org/content/fantozzis-footsteps-grasssand-stone | CC0 |

Sem música de fundo (escolha do Ryan): só sons da natureza.
Correnteza, ciclo dia/noite, chuva, vento na vegetação, reflexo de céu
na água, poeira e números de dano são efeitos por código/shader do
próprio projeto sobre esses assets. A fauna usa modelos estáticos CC0
com voo procedural (círculos, balanço e batida do corpo inteiro) — não
é animação esquelética.

## Expansão (build 169)
- Animais animados (cavalo, cervo/veado, raposa, lobo, ovelha, galinha) e veleiro: Quaternius via Poly Pizza — CC0 1.0. URLs em EXPANSION_ASSET_URLS no código e no manifesto v5.
- Coelho: madtrollstudio via Poly Pizza — CC-BY 3.0 (atribuição aqui registrada).
- Cidade Lume do Porto, NPCs únicos, chunks, itens e locomoção: código procedural do projeto (sem asset externo). NPCs são gerados com nome/função/roupa/falas próprios; modelos KayKit Adventurers (CC0) avaliados e não adotados nesta fase pelo tamanho/estilo chibi.
- Animações do herói/Vivi: biblioteca KayKit Adventurers (CC0, KayKit-Game-Assets) retargetada offline para os rigs VRoid (Idle/Walk/Run/Jump/Attack/Magic/Bow/Swim), substituindo a animação procedural.

## NPCs anime e animações refeitas (manifesto v7)

NPCs da cidade usam amostras oficiais VRoid Studio (pixiv) em **CC0**
(https://opengameart.org/content/vroid-studio-cc0-models):
Sakurada Fumiriya, Sendagaya Shino, AvatarSample_D (Shibu),
AvatarSample_F (Vita), AvatarSample_G (Victoria Rubin) e
HairSample_Female, otimizadas (texturas 384, sem morphs) e com tintura
única de roupa/cabelo/pele/olhos por NPC. Animações dos heróis e NPCs
(Idle/Walk/Run/Jump/Attack/Magic/Bow/Swim) foram refeitas direto no
esqueleto VRoid com biomecânica conferida frame a frame, substituindo
o retarget KayKit que deixava braços abertos e joelhos exagerados.

## Ícones dos botões (build 173)
Ícones de game-icons.net, licença CC BY 3.0 (https://creativecommons.org/licenses/by/3.0/):
Lorc (espada, magia, impulso/asas, falar, engrenagem) e Delapouite
(atacar, arco, pular, correr, mochila, chat, montar) — arquivos em
prototipo/icons/, recolhidos em branco sobre transparente.

## Músicas (build 172/173)
Temas vale/cidade/batalha/abertura: composições originais sintetizadas
para o projeto (livres, sem terceiros). Comando de amor usa, a pedido do
Ryan e só para uso privado, o áudio do vídeo que ele enviou; a substituta
livre pronta para publicação é `musica_amor_livre` (tema romântico
original do projeto, mesma licença livre dos outros temas).

- Cavalos: "War Horse" (montaria, pelagem escurecida) e "Draft Horse"
  (castanho solto na vila) por vinish.dev
  (https://vinish.dev/free-3d-models/horses), CC BY 4.0, simplificados
  para o Redmi A5. O cavalo de guerra original escolhido (Warhorse Lite,
  Literock Studios) não baixou pelo itch.io nesta máquina; foi usado o
  cavalo de guerra com armadura e sela equivalente, marrom escuro.

## Build 175 — modelos dignos embutidos (CC0, verificados 2026-12-16)
- Guardião do Véu: "Red Winged Dragon" (Mint, https://mint.gg/free-3d-models/red-winged-dragon), CC0 1.0, texturas reduzidas p/ 1024. Estático; flutuação/investida procedurais no jogo.
- Cervo: "Stag" (Quaternius via Poly Pizza https://poly.pizza/m/tQdzbZ1Cmw), CC0, normais suaves recalculadas, animações originais.
- Barco: "Medieval Cog Ship" (Mint, https://mint.gg/free-3d-models/medieval-cog-ship), CC0 1.0, texturas reduzidas.
- Fonte da praça: "Stone Garden Fountain" (Mint, https://mint.gg/free-3d-models/stone-garden-fountain), CC0 1.0, texturas reduzidas.

## Build 177 — pacote medieval enviado pelo Ryan (licença a confirmar)
- `MedievalPackSTY.rar` (333 MB) enviado pelo Ryan pelo Google Drive em
  2026-12-16: kit medieval em Blender (carroça, baú, poço, barril,
  bigorna e ferramentas, mesa/cadeiras/bancos, cerca, escada, fogueira,
  caldeirão, vasos, baldes, lanterna/tocha, porta, garrafas, livros,
  guitarra medieval etc.) com texturas majoritariamente 4K.
- **Não há arquivo de licença/README no pacote e a origem ainda não foi
  confirmada.** Não afirmar licença livre. Uso atual: privado, em
  desenvolvimento, a pedido do Ryan. Antes de qualquer publicação
  pública/postagem, confirmar a origem/licença com o Ryan ou trocar os
  modelos por equivalentes com licença livre verificada.
- Otimização feita: objetos convertidos para um GLB único embutido
  (`medieval_pack.glb`, ~3,9 MB; ~2,7 MB gzip), malhas decimadas
  preservando silhueta (de ~1,36 milhão para ~100 mil triângulos no
  pacote), texturas difusas reduzidas para até 768, normais para 384 e
  texturas de rugosidade removidas (fator basta no celular). Pá e garfo
  de fazenda ficaram fora: geometria quebrada no pacote (vértices
  extraviados longe do objeto). Óculos misteriosos e pedras soltas
  também fora (fora do tema / já há pedras no mapa).

## Vídeos de abertura e carregamento (build 190)

Vídeo anime enviado pelo Ryan (edit de terceiros, origem TikTok @yuu_izumi017), cortado antes da tela final e reenquadrado sem marca/@, em `content/files/carregamento_v3_part*.b64`; abertura reenquadrada fechada em `content/files/abertura_v5_part*.b64`, ambos sem marca/@/logo/tela final do TikTok. Uso privado em desenvolvimento; **trocar por vídeo próprio antes de qualquer publicação pública**. O mesmo vale para o vídeo de abertura e a música do comando da Barbara.
