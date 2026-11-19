# Arquitetura

## Camadas

```
UI (lib/ui)  ──►  AppController (lib/state)  ──►  ResonanceHandler (lib/player)  ──►  PlayerEngine
                         │                                                              └─ JustAudioEngine
                         ├─ LibraryRepository ─► LibrarySource ─► MainActivity.kt (MediaStore)
                         └─ PreferencesStore (shared_preferences, JSON)
```

- **UI** só conversa com o `AppController` (via `AppScope`) e com o `handler` para streams de reprodução.
- **AppController** concentra o estado: biblioteca, favoritos, playlists, edições, estatísticas, letras e ajustes. Notifica a UI com `ChangeNotifier`.
- **ResonanceHandler** é o único serviço de reprodução (`audio_service`). Controla fila, timer de sono, velocidade, contagem de plays e a árvore de navegação do Android Auto.
- **PlayerEngine** é a fronteira com o decodificador. `JustAudioEngine` é a implementação real e `FakeEngine` (em `test/`) permite testar o handler sem plugin nativo.

## Escopo da biblioteca

1. `MainActivity.queryMusic` consulta o MediaStore só em `external_primary` com `RELATIVE_PATH LIKE 'Music/%'`.
2. `LibraryRepository.load` revalida cada item (`isInsideMusicFolder`) e descarta o que fugir do escopo ou vier incompleto.
3. `Track.key` (`relativePath + displayName`) identifica a música em favoritos, playlists, edições, letras e estatísticas. Não depende do id do MediaStore.

## Reprodução sem pausa

`ResonanceHandler._scheduleNext` informa ao motor qual é a próxima faixa sempre que a fila, o repetir ou os ajustes mudam.

- **Gapless:** o motor mantém uma playlist interna `[atual, próxima]`. Quando o player passa para o índice 1, remove o índice 0 e avisa o handler (`advanced`), que avança a fila e prepara a seguinte.
- **Crossfade:** com duração maior que zero, perto do fim da faixa o motor abre um segundo player (com seus próprios efeitos), faz a rampa de volume e troca de player ao terminar.
- Sem próxima, repetir uma ou timer "ao fim da faixa": nada é preparado e o fim da faixa segue o fluxo normal (`_onCompleted`).

## Dados locais

Tudo fica no armazenamento privado do app, em `shared_preferences` (JSON): favoritos, playlists (`playlists`), edições (`trackEdits`), contadores (`playStats`), letras (`lyrics`), equalizador (`audioFx`) e ajustes. Capas personalizadas ficam em `filesDir/covers`.

JSON pequeno atende bem bibliotecas de milhares de músicas. Se crescer muito, o caminho é trocar o `PreferencesStore` por SQLite mantendo a mesma interface.

## Android

| Peça | Arquivo |
|---|---|
| Ponte nativa, atalhos, observador de mídia, seletores | `MainActivity.kt` |
| Widget da tela inicial | `PlayerWidget.kt`, `res/layout/widget_player.xml`, `res/xml/player_widget_info.xml` |
| Atalhos do ícone | `res/xml/shortcuts.xml` |
| Android Auto | `res/xml/automotive_app_desc.xml` + `BrowseTree` (Dart) |

O canal `br.resonance/library` leva chamadas do Dart ao Android (consulta, capa, letra, widget) e eventos do Android ao Dart (`libraryChanged`, `launchAction`).

## Testes

- `queue_model_test`, `player_test`, `features_test`: lógica pura e handler com motor falso.
- `library_test`, `playlists_edits_test`: biblioteca, escopo, playlists e edições.
- `ui_smoke_test`, `ui_features_test`: telas em tema escuro e claro, seleção em lote, Tocando agora, paisagem e edição de faixa.
