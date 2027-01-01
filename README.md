<div align="center">

<img src="assets/logo.png" alt="Logo do RESONANCE" width="140" />

# RESONANCE

**Player de música offline para Android, Windows, Linux e macOS, feito em Flutter.**

[![CI](https://github.com/pedronicolasg/resonance/actions/workflows/ci.yml/badge.svg)](https://github.com/pedronicolasg/resonance/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![Flutter](https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white)
![Platforms](https://img.shields.io/badge/plataformas-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20macOS-lightgrey)

</div>

Lê somente a pasta `Music`, toca em segundo plano e não tem anúncios nem telemetria. A internet só é usada quando você pede para baixar uma música. Interface em português do Brasil, preto e branco, inspirada na logo.

## Destaques

- **Uma base de código, quatro plataformas:** o mesmo `AppController` e `ResonanceHandler` servem ao celular e ao computador; só mudam a interface e o motor de áudio (`just_audio` no Android, mpv via `media_kit` no desktop).
- **Privacidade por construção:** sem `MANAGE_EXTERNAL_STORAGE`, consulta restrita a `Music/`, arquivos de áudio nunca alterados e sem telemetria.
- **Testável:** a fronteira `PlayerEngine` permite testar o handler com um motor falso, sem plugin nativo. 138 testes de unidade e de interface rodam no CI.
- **Integração nativa:** widget de tela inicial, Android Auto, SMTC (Windows), MPRIS (Linux), bandeja do sistema e atalhos de teclado.

## Recursos

**Biblioteca**
- Músicas, álbuns e artistas, com busca sem acento, filtro de favoritas e índice lateral A–Z.
- Atualização automática ao voltar ao app e quando a mídia muda.
- Seleção múltipla: tocar a seguir, adicionar à fila ou a uma playlist e favoritar em lote.

**Reprodução**
- Segundo plano com notificação e tela de bloqueio, fila editável, aleatório, repetir e retomada da última sessão.
- Timer de sono, velocidade de 0,5× a 2×, gapless e crossfade de 0 a 12 s.
- Equalizador com presets, reforço de volume e controles do botão do fone.

**Sua coleção**
- Playlists com reordenação por arrastar e aviso de faixas indisponíveis.
- Edição de título, artista, álbum, ano, nº da faixa e capa, sem alterar o arquivo de áudio.
- Listas automáticas: Favoritas, Tocadas recentemente, Mais tocadas e Adicionadas recentemente.
- Letras: importe um `.lrc` sincronizado ou cole o texto. Um trecho aparece na tela Tocando, e o botão de maximizar deixa a letra tomar a tela.
- **Loop Bubble:** repita só um trecho da música (o refrão, por exemplo). Arraste a bolha na linha do tempo, marque o início e o fim enquanto ouve ou escolha pela letra; a emenda pode ser seca, com fade, com mergulho de volume ou com uma pausa. Salve quantas bubbles quiser em cada música, com nome, e ligue com um toque; elas vão junto na sincronização.

**Download offline:** link do YouTube para MP3 com tags e capa, em segundo plano (um ícone com o progresso flutua sobre o app e o download segue mesmo com o app fechado). Veja [docs/DOWNLOADS.md](docs/DOWNLOADS.md).

**Sincronizar com o celular:** pelo cabo USB (depuração USB), de forma absoluta e no sentido que você escolher: o destino fica idêntico à origem (músicas, playlists, favoritas, estatísticas, letras, capas personalizadas e edições), copiando só o que é diferente e podendo rodar sozinho ao conectar. Veja [docs/SYNC.md](docs/SYNC.md).

**Android:** widget com controles, atalhos do ícone, Android Auto, layout em duas colunas para tablets e dobráveis, tema escuro e a tela Tocando agora vestida com as cores da capa.

**Computador:** barra de título própria, tabela de músicas com Ctrl/Shift, bandeja do sistema, instância única e atalhos. Veja [docs/DESKTOP.md](docs/DESKTOP.md).

## Regras do projeto

| Regra | Como é cumprida |
|---|---|
| Só a pasta `Music/` (mais as baixadas pelo app) | Consulta ao MediaStore restrita a `external_primary` e `RELATIVE_PATH LIKE 'Music/%'`, revalidada no Dart (`lib/data/music_scope.dart`). |
| Sem `MANAGE_EXTERNAL_STORAGE` | Só `READ_MEDIA_AUDIO` (ou `READ_EXTERNAL_STORAGE` até o Android 12). |
| Internet só para baixar | A permissão `INTERNET` é usada apenas por "Baixar para ouvir offline". Sem anúncios nem telemetria. |
| Arquivos intocados | Edições, playlists, letras e contadores ficam no armazenamento privado do app (banco SQLite). |

Sob essa regra o app não lê um `.lrc` ao lado da música; a letra é importada pelo seletor de arquivos do sistema (o texto é guardado no app) ou colada.

## Estrutura

```
lib/
  core/      formatadores, letras (LRC), presets de EQ, cor da capa
  data/      Track, modelos, fontes de biblioteca (MediaStore e pasta), preferências, banco SQLite
  player/    PlayerEngine (abstração), JustAudioEngine, MediaKitEngine, fila, ResonanceHandler
  state/     AppController (estado do app), árvore do Android Auto
  downloads/ extração de áudio, gerenciador e ferramentas de download
  ui/        telas e widgets do celular
  desktop/   interface do computador (janela, bandeja, tabela, painéis)
android/     ponte nativa (MainActivity, DownloadService), widget, atalhos
assets/      logo e ícones da bandeja
docs/        arquitetura e guias
test/        unidade, handler com motor falso e testes de interface
integration_test/  testes de integração do desktop
```

Detalhes em [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Como rodar

Requisitos: Flutter 3.50 (Dart 3.14).

```bash
flutter pub get
```

| Plataforma | Pré-requisitos | Rodar | Build |
|---|---|---|---|
| Android | Android SDK, NDK 28.2.13676358 e um aparelho | `flutter run --release` | `flutter build apk --release` |
| Windows | Visual Studio com "Desenvolvimento para desktop com C++" e Modo de Desenvolvedor ligado | `flutter run -d windows` | `flutter build windows --release` |
| Linux | `sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev libmpv-dev mpv libayatana-appindicator3-dev` | `flutter run -d linux` | `flutter build linux --release` |
| macOS | Xcode | `flutter run -d macos` | `flutter build macos --release` |

No celular, coloque músicas em `Armazenamento Interno/Music/` (subpastas valem). No computador, o app abre a pasta Music do usuário.

## Qualidade

```bash
dart format --set-exit-if-changed lib test integration_test
flutter analyze
flutter test
```

Os testes cobrem fila, handler (com motor falso), biblioteca, playlists, edições, letras, estatísticas, árvore do Android Auto, downloads e as telas principais. O CI roda tudo isso e compila o app para Windows, Linux e macOS.

## Limitações conhecidas

- O que depende do aparelho real (gapless/crossfade, equalizador, widget, atalhos, Android Auto, parar ao remover dos recentes) não é coberto pelos testes automáticos.
- O widget só controla a reprodução com o app ativo, pois usa o mesmo caminho dos botões do fone.
- As barras animadas da tela Tocando agora são decorativas: não leem o sinal de áudio.
- Em aparelhos Xiaomi, a economia de bateria pode interromper a música com a tela apagada; há um atalho nos Ajustes.
- Android Auto exige instalar o app por uma loja ou ativar o modo desenvolvedor do Android Auto.
- Limitações do desktop em [docs/DESKTOP.md](docs/DESKTOP.md#limitações).

## Contribuindo

Veja [CONTRIBUTING.md](CONTRIBUTING.md). Histórico de versões em [CHANGELOG.md](CHANGELOG.md).

## Licença

[MIT](LICENSE) © Pedro Nícolas Gomes de Souza
