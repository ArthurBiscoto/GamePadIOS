# FC Gamepad

App iOS (Flutter) que lê **DualShock 4 / DualSense** e traduz botões + analógicos em **toques na tela** para jogos que não aceitam controle nativamente (ex.: FC Mobile).

> Sideload apenas (AltStore / SideStore / Sideloadly). Não vai para a App Store: usa API privada de injeção de toque.

## Fluxo (igual GestDiesel)

1. Push deste repo no GitHub  
2. Codemagic roda `ios-unsigned` → gera `FCGamepad-*-unsigned.ipa`  
3. Assina/instala no iPhone com AltStore, SideStore ou Sideloadly  
4. Pareia o DualShock no iPhone (Bluetooth)  
5. Abra o **FC Gamepad** → **Calibrar** (landscape) → posicione sticks/botões  
6. Ative **Mapeamento ativo** e abra o FC Mobile  

## Como usar no jogo

1. Conecte o PS4/PS5 no iPhone  
2. No app, confira “Controle conectado” e “Injetor OK”  
3. Calibre em landscape alinhando os pontos aos botões virtuais do FC Mobile  
4. Ligue o mapeamento e troque para o FC Mobile (app fica em background com áudio silencioso)

## Estrutura

```
frontend/          Flutter app
  ios/Runner/      Swift: GameController + IOHID touch inject
codemagic.yaml     Build iOS unsigned
```

## Limitações

- Injeção de toque depende de API privada — pode falhar após update do iOS  
- O iPhone precisa manter o app vivo em background (modo áudio)  
- Calibração é manual por resolução/orientação  
- Uso por sua conta e risco (sideload / ToS dos jogos)

## Bundle

`com.ciaverde.fcGamepad`
