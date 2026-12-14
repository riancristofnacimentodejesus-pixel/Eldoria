# Eldoria — desenvolvimento paralelo

Esta branch reúne os módulos de RPG em desenvolvimento, sem alterar a branch principal.

## Trilhas
- Mundo: terreno, hidrologia, biomas, vegetação, iluminação, clima e streaming de regiões.
- Personagens: rig humanoide masculino/feminino, retarget de animações, controlador e criaturas.
- Combate: armas, magia, habilidades, dano, estados, inimigos e chefes.
- RPG: inventário, equipamentos, atributos, progressão, habilidades, missões, coleta e crafting.
- Online: autoridade do servidor, contas, persistência, replicação, grupos, guildas e segurança.
- Interface/áudio: HUD, menus, acessibilidade, localização, diálogos, música e efeitos sonoros.

## Critério de integração
Cada trilha deve ter dados e lógica desacoplados, sinais explícitos e testes reproduzíveis. Recursos que dependem de servidor ficam marcados como locais/provisórios até existir backend autoritativo. Não declarar um recurso pronto sem integração na cena, validação no Godot e teste de uso.

## Estado desta branch
- Banco inicial de itens: implementado como dados locais.
- Inventário com pilhas, capacidade, peso, troca de slots, equipamento e salvamento local: base implementada; integração com HUD e teste no dispositivo pendentes.
- Atributos e progressão: base implementada; integração com combate e persistência pendentes.
- Habilidades: catálogo e desbloqueio por pontos com pré-requisitos e cooldown: base implementada; execução integrada ao combate pendente.
- Missões: objetivos de coleta/derrota, progresso e conclusão: base implementada; distribuição de recompensas e integração com eventos pendentes.
- Rig/retarget: depende de rig válido para os GLBs existentes; não marcar como pronto até confirmar deformação e playback no Godot.
- Multiplayer MMO: arquitetura e servidor dedicado ainda não implementados.
