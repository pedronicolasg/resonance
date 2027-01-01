# Arquitetura

## Camadas

```
UI (lib/ui)  ──►  AppController (lib/state)  ──►  ResonanceHandler (lib/player)  ──►  PlayerEngine
                         │                                                              └─ JustAudioEngine
                         ├─ LibraryRepository ─► LibrarySource ─► MainActivity.kt (MediaStore)
                         ├─ UserStore ─► AppDatabase (SQLite)
                         └─ PreferencesStore (shared_preferences)
```

- **UI** só conversa com o `AppController` (via `AppScope`) e com o `handler` para streams de reprodução.
- **AppController** concentra o estado: biblioteca, favoritos, playlists, edições, estatísticas, letras e ajustes. Notifica a UI com `ChangeNotifier`.
- **ResonanceHandler** é o único serviço de reprodução (`audio_service`). Controla fila, timer de sono, velocidade, contagem de plays e a árvore de navegação do Android Auto.
- **PlayerEngine** é a fronteira com o decodificador. `JustAudioEngine` é a implementação real e `FakeEngine` (em `test/`) permite testar o handler sem plugin nativo.

## Desktop (Windows, Linux e macOS)

O mesmo `AppController`, `ResonanceHandler` e modelos servem às duas famílias de plataforma; só mudam as pontas:

```
UI desktop (lib/desktop)  ──►  AppController  ──►  ResonanceHandler  ──►  PlayerEngine
                                    │                                       └─ MediaKitEngine (mpv)
                                    ├─ LibraryRepository ─► DesktopLibrarySource (dart:io + audio_metadata_reader)
                                    ├─ UserStore ─► AppDatabase (SQLite)
                                    └─ PreferencesStore
```

- `main.dart` escolhe o caminho por `isDesktopPlatform`. O desktop registra o handler no `audio_service` (SMTC no Windows via `audio_service_win`, MPRIS no Linux via `audio_service_mpris`, Now Playing no macOS). Se o registro falhar, o handler funciona sem ele.
- `DesktopLibrarySource` implementa `LibrarySource` varrendo a pasta Music do usuário num isolate, com cache em JSON no diretório de suporte do app e observador de pasta. Ela gera os mesmos mapas do MediaStore (`relativePath` = `Music/<subpasta>/`), então `Track.key`, favoritos, playlists e edições valem nos dois mundos. `LibraryRepository` recebe um validador de URI (`file:///` no desktop).
- `MediaKitEngine` espelha o `JustAudioEngine`: playlist `[atual, próxima]` do mpv para gapless; um segundo player para o crossfade; `af=lavfi=[equalizer…,volume…]` para equalizador e reforço de volume.
- `WindowHost` é a fronteira com a janela. `DesktopWindowHost` (window_manager, tray_manager, launch_at_startup) cuida da barra de título própria, da bandeja, do "fechar = segundo plano" e da instância única; `NoopWindowHost` serve aos testes.
- A interface fica em `lib/desktop`: `DesktopShell` (atalhos), `DesktopNav` (histórico e painel lateral), `DesktopTrackTable`, barra do player, painéis e Ajustes. Telas do celular reaproveitadas (editar música, equalizador, seletor de músicas) abrem em diálogos.

## Interface e sistema de design

- `lib/design`: tokens (`Tone`, `Sp`, `Rad`, `Motion`, `Screen`), tema único escuro (`buildTheme`) e componentes reutilizáveis (`Pressable`, `AppButton`, `IconAction`, `PlayButton`, `SeekBar`, `SearchField`, `SegmentedTabs`, `StateMessage`, folhas e diálogos). Fontes Geist/Geist Mono em `assets/fonts`.
- Celular/tablet: `ShellScreen` mantém o player compacto e a navegação fora de um `Navigator` interno; telas de detalhe abrem por `ShellNav.push`, então ficam sob o player. O player expandido abre no navegador raiz.
- Computador: `DesktopShell` (barra lateral adaptável, conteúdo, painel direito, `DesktopPlayerBar` fixa na base).

## Escopo da biblioteca

1. `MainActivity.queryMusic` consulta o MediaStore só em `external_primary` com `RELATIVE_PATH LIKE 'Music/%'`.
2. `LibraryRepository.load` revalida cada item (`isInsideMusicFolder`) e descarta o que fugir do escopo ou vier incompleto.
3. `Track.key` (`relativePath + displayName`) identifica a música em favoritos, playlists, edições, letras e estatísticas. Não depende do id do MediaStore.

## Downloads

```
DownloadSheet ─► DownloadManager ─► AudioExtractor (plugin `extractor`: yt-dlp + FFmpeg)
                      │          └─► DownloadService.kt (notificação em primeiro plano, dataSync)
                      └─► files/Downloads ─► scanDownloads ─► LibraryRepository.downloaded
```

- Playlist: `AudioExtractor.list` (`--flat-playlist`) devolve os ids e o `DownloadManager` baixa um por vez, pelo mesmo caminho do vídeo avulso. No Android os ids chegam pelo `onLog` do plugin.
- Tudo é feito em `files/Downloads.partial`; só o MP3 pronto é movido para `files/Downloads`. Os próprios arquivos são o índice.
- As baixadas entram na biblioteca como `Music/Downloads/<arquivo>`, com URI `file:` e id negativo.
- Ao cancelar, o FFmpeg filho é encerrado por `DownloadService.killChildren` (a biblioteca só mata o Python).
- O andamento aparece no `DownloadIndicator` (ícone flutuante com anel de progresso, montado em `app.dart` sobre qualquer tela). O download não prende a interface: `DownloadSheet` se fecha ao começar. `DownloadManager.progress` dá o andamento geral (uma playlist soma as faixas). Com o app removido dos recentes, `ResonanceHandler.keepAlive` impede que o serviço de mídia pare e derrube o motor do Flutter, e `DownloadService` o mantém ligado durante o download.
- No Android o progresso chega pelos streams do plugin (canal Pigeon), não por um `EventChannel` próprio.
- No computador, `DesktopExtractor` executa o yt-dlp como processo e `DesktopTools` acha ou baixa as ferramentas. As parciais ficam no diretório de suporte (fora de Music) e o MP3 pronto vai para `Music/Downloads`, onde a varredura normal o encontra.

## Reprodução sem pausa

`ResonanceHandler._scheduleNext` informa ao motor qual é a próxima faixa sempre que a fila, o repetir ou os ajustes mudam.

- **Gapless:** o motor mantém uma playlist interna `[atual, próxima]`. Quando o player passa para o índice 1, remove o índice 0 e avisa o handler (`advanced`), que avança a fila e prepara a seguinte.
- **Crossfade:** com duração maior que zero, perto do fim da faixa o motor abre um segundo player (com seus próprios efeitos), faz a rampa de volume e troca de player ao terminar.
- Sem próxima, repetir uma ou timer "ao fim da faixa": nada é preparado e o fim da faixa segue o fluxo normal (`_onCompleted`).

## Capas

`ArtworkCache` resolve a capa de cada música (a personalizada, ou a embutida no arquivo, extraída pelo sistema para o cache do app) e a guarda **por álbum**: as outras músicas do álbum reaproveitam a capa da primeira, sem extrair o mesmo arquivo de novo, e pedidos simultâneos do mesmo álbum esperam uma única extração. Músicas sem álbum conhecido e as que têm capa própria (baixadas, editadas) seguem uma a uma.

- `peek` devolve a capa já conhecida sem esperar, e `CoverArt` a usa como valor inicial: a capa aparece no primeiro quadro, sem piscar a arte padrão.
- Pré-carregamento: a cada mudança de fila o `ResonanceHandler` manda resolver a capa da **próxima** música (`prefetch`), e o `CoverPreloader` (`lib/ui/widgets/cover_preloader.dart`) já decodifica a imagem nos tamanhos em que ela vai aparecer (a decodificação é arredondada para múltiplos de 128 px para os tamanhos parecidos dividirem a mesma imagem em memória).

## Dados locais

- **SQLite** (`lib/data/app_database.dart`, mesmo banco no celular e no computador: `sqflite` no Android e `sqflite_common_ffi` no desktop): playlists (com a ordem das faixas), favoritas, contadores de reprodução, edições de metadados (com o caminho da capa personalizada), letras e bubbles salvas do Loop Bubble. As faixas são sempre identificadas pela `Track.key`. O `AppController` fala com a interface `UserStore`; os testes de interface usam uma versão em memória.
- **`shared_preferences`**: só ajustes simples (volume, equalizador, tom da capa, janela, fila e posição salvas…).
- **Migração**: até a 2.2 playlists, favoritas, contadores, edições e letras ficavam em JSON no `shared_preferences`. Na primeira abertura da versão nova, `migrateLegacyData` copia tudo para o SQLite e só então apaga o formato antigo. Se for interrompida, repete sem duplicar.
- Capas personalizadas ficam em `<dados do app>/covers` (`filesDir/covers` no Android).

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
- `user_data_test`: banco SQLite e a migração do formato antigo.
- `phone_sync_test`: espelhamento por USB nos dois sentidos, com celular simulado.
- `ui_smoke_test`, `ui_features_test`: telas no tema escuro, seleção em lote, Tocando agora, paisagem e edição de faixa.
- `desktop_library_test`: varredura da pasta Music, cache, ids, capas, observador e filtros do motor mpv.
- `desktop_ui_test`: interface de computador (tabela, seleção, atalhos, menu de contexto, painéis, playlists, arrastar e soltar, Ajustes, janela mínima).
- `integration_test/` (roda de verdade no desktop, com `-d windows|linux|macos`): `desktop_engine_test` (mpv real: gapless, crossfade, formatos, efeitos, tags e capas) e `desktop_app_test` (percorre o app inteiro tocando áudio).
  `RESONANCE_TEST_AUDIO=<pasta com áudios> flutter test integration_test/desktop_engine_test.dart -d windows`
