# Eldoria — Crônicas do Véu

Projeto de RPG 3D em Godot 4.4, com orientação horizontal para Android.

## Etapa atual

A primeira área jogável é o **Vale do Véu**. Ela reúne terreno esculpido, rio e queda d'água, ponte antiga, ruínas, floresta, raízes expostas, samambaias, grama, flores, rochas, musgo e partículas atmosféricas.

A etapa de exploração agora inclui:
- personagem 3D masculino e feminino selecionáveis;
- câmera em terceira pessoa com rotação por toque;
- joystick virtual, corrida, pulo e esquiva;
- ataque mágico com projéteis;
- dragão guardião com perseguição, ataque e barra de vida;
- colisão do terreno e HUD de vitalidade.

## Controles

**Android:** joystick à esquerda; arraste o lado direito da tela para girar a câmera; botões de correr, pular, esquivar e magia.

**Teclado:** WASD/setas para mover, Shift para correr, Espaço para pular, Q para esquivar e F para magia. Botão direito do mouse para girar a câmera.

## APK Android

O workflow **Android Build** instala as ferramentas exigidas pelo Godot 4.4, baixa os modelos 3D existentes, valida o projeto e exporta `build/Eldoria-debug.apk`.

Quando uma execução terminar com sucesso, o arquivo aparece em **Actions → execução → Artifacts → Eldoria-Android-APK**.

## Modelos e recursos

Os personagens e o dragão são modelos GLB usados nas versões anteriores do projeto. O workflow verifica os arquivos e os inclui no APK. A vegetação e o relevo atuais são malhas procedurais próprias do cenário; esta etapa ainda precisa de revisão visual no aparelho e de substituição gradual de elementos procedurais por assets PBR de maior fidelidade.

## Limites da etapa

Esta é uma primeira área jogável local, não o MMO completo. Servidor dedicado, sincronização multiplayer, criação completa de personagem, inventário, crafting, quests avançadas, áudio dublado e mundo contínuo entre continentes ainda não estão implementados.
