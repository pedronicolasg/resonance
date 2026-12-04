# RESONANCE

Player de música **offline** para **Android, Windows, Linux e macOS**, feito em Flutter num único repositório. Lê somente a pasta `Music` (no celular, a do armazenamento interno; no computador, a do usuário), toca em segundo plano e não tem anúncios nem telemetria. A internet só é usada quando você pede para baixar uma música.

> Interface em português do Brasil, preto e branco, inspirada na logo.

## Recursos

**Biblioteca**
- Músicas, álbuns e artistas, com busca sem acento, filtro de favoritas e índice lateral A–Z.
- Atualização automática: ao voltar ao app e quando o Android avisa que a mídia mudou.
- Seleção múltipla (segure uma música): tocar a seguir, adicionar à fila ou a uma playlist e favoritar em lote.

**Reprodução**
- Segundo plano com notificação e tela de bloqueio (`audio_service` + `just_audio`), e a opção de parar ao remover o app dos recentes.
- Fila editável, aleatório, repetir fila/uma, retomada da última sessão.
- Timer de sono (15, 30 ou 60 min, ou ao fim da faixa).
- Velocidade de 0,5× a 2×.
- Sem pausa entre músicas (gapless) e transição suave (crossfade) de 0 a 12 s.
- Equalizador com presets, reforço de volume, e botão do fone: 1 toque pausa/toca, 2 pulam, 3 voltam.

**Sua coleção**
- Playlists salvas em JSON local, com reordenação por arrastar e aviso de faixas indisponíveis.
- Edição de título, artista, álbum, ano, nº da faixa e capa. O arquivo de áudio nunca é alterado.
- Listas automáticas: Favoritas, Tocadas recentemente, Mais tocadas e Adicionadas recentemente.
- Letras: importe um `.lrc` (sincronizado) ou cole o texto.

**Android**
- Widget de tela inicial com controles, atalhos do ícone (Aleatório, Continuar) e navegação por Android Auto/Bluetooth.
- Layout em duas colunas e navegação lateral em tablets, dobráveis e paisagem.
- Tema escuro, claro ou automático, e tom opcional tirado da capa.

## Baixar para ouvir offline

Downloads are for personal offline playback. YouTube ToS gray area; not endorsed by YouTube.

**Android**

- Na Biblioteca, toque no ícone de download, cole um link do YouTube e, se quiser, escolha uma playlist.
- Só o áudio é baixado; vira MP3 192 kbps com título, artista (nome do canal) e capa quadrada (até 720×720, recorte central da miniatura).
- Link de playlist baixa todas as faixas, uma por vez; num vídeo aberto dentro de uma playlist, marque "Baixar a playlist inteira". "Mix" automático conta como vídeo avulso. Cancelar mantém as faixas prontas, e repetir não baixa de novo o que já existe.
- Os arquivos ficam na pasta própria do app (`Android/data/br.resonance.resonance/files/Downloads`) e **são apagados se o app for desinstalado**. Ainda não há botão para excluir uma música baixada.
- Se o YouTube recusar (SABR/403), o app atualiza o yt-dlp e tenta de novo.
- yt-dlp, Python e FFmpeg vêm do [youtubedl-android](https://github.com/yausername/youtubedl-android) (**GPL-3.0**; considere isso ao distribuir o APK). A versão está fixada em `android/app/build.gradle.kts`, com o passo a passo para atualizar.
- Gere o APK por arquitetura: `flutter build apk --release --split-per-abi`.

**Computador (Windows, Linux e macOS)**

- Mesmo fluxo, pelo ícone de download em Músicas. Os MP3 vão para `Music/Downloads`, são arquivos seus e continuam lá se o app for removido.
- Usa o yt-dlp, o FFmpeg/ffprobe e o Deno instalados no sistema. O que faltar é baixado das publicações oficiais no GitHub (yt-dlp, yt-dlp/FFmpeg-Builds, Deno), com SHA-256 conferido, para a pasta de dados do app.
- Se o YouTube recusar o download, o app baixa um yt-dlp mais novo para si, sem mexer no instalado.
- macOS: o FFmpeg não é baixado pelo app; instale com `brew install ffmpeg`.
- Linux: para descompactar o Deno é preciso ter `unzip`.

## App de computador (Windows, Linux e macOS)

Mesmas funções do app de celular, com interface própria para mouse e teclado, no mesmo estilo preto e branco chanfrado.

- **Biblioteca:** `C:\Users\<usuário>\Music` no Windows, `~/Music` no Linux (respeita `XDG_MUSIC_DIR`) e no macOS, com subpastas. Lê as tags (mp3, flac, m4a, ogg, opus, wav, wma, aiff e outros) e usa a capa embutida ou `cover.jpg`/`folder.jpg` da pasta. Atualiza sozinha quando a pasta muda. Para testar com outra pasta: `RESONANCE_MUSIC_DIR`.
- **Áudio:** mpv (via `media_kit`) com gapless, transição suave, velocidade, volume, equalizador de 5 bandas e reforço de volume.
- **Segundo plano:** fechar a janela manda o app para a bandeja do sistema, e a música continua. O menu da bandeja tem Reproduzir/Pausar, Anterior, Próxima e Sair. Há instância única (abrir de novo traz a janela) e "Iniciar com o sistema" (Windows e Linux). As teclas de mídia do teclado funcionam pelo sistema (`audio_service`).
- **Interface:** barra de título própria, navegação lateral (Músicas, Álbuns, Artistas, listas automáticas e playlists), tabela de músicas com seleção (Ctrl/Shift), duplo clique para tocar, botão direito, arrastar para uma playlist, painéis de fila/letra/Tocando agora e barra do player com busca e volume.
- **Atalhos:** Espaço (tocar/pausar), Ctrl+→/← (próxima/anterior), Ctrl+↑/↓ (volume), M (silenciar), Ctrl+F (buscar), Ctrl+L (letra), Ctrl+J (fila). No macOS, ⌘ no lugar de Ctrl.

## Regras do projeto

| Regra | Como é cumprida |
|---|---|
| Só a pasta `Music/` (mais as baixadas pelo app) | Consulta ao MediaStore restrita a `external_primary` e `RELATIVE_PATH LIKE 'Music/%'`, revalidada no Dart (`lib/data/music_scope.dart`). |
| Sem `MANAGE_EXTERNAL_STORAGE` | Só `READ_MEDIA_AUDIO` (ou `READ_EXTERNAL_STORAGE` até o Android 12). |
| Internet só para baixar | A permissão `INTERNET` é usada apenas por "Baixar para ouvir offline" (links do YouTube e atualização do yt-dlp). Sem anúncios nem telemetria. |
| Arquivos intocados | Edições, playlists, letras e contadores ficam no armazenamento privado do app. |

Letras: sob essa regra o app não consegue ler um `.lrc` que esteja ao lado da música. Por isso a letra é importada pelo seletor de arquivos do sistema (o texto é guardado no app) ou colada.

## Estrutura

```
lib/
  core/      tema, formatadores, letras (LRC), presets de EQ, cor da capa
  data/      Track, modelos, MediaStore (via canal nativo), preferências, agrupamentos
  player/    PlayerEngine (abstração), JustAudioEngine, fila, ResonanceHandler
  state/     AppController (estado do app), árvore do Android Auto
  ui/        telas e widgets
android/     MainActivity.kt (ponte nativa), PlayerWidget.kt, atalhos, recursos
test/        unidade, handler com motor falso e testes de interface
```

Mais detalhes em [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Como rodar

Requisitos: Flutter 3.50 (Dart 3.14).

**Android:** Android SDK com NDK 28.2.13676358 e um aparelho Android.

```powershell
flutter pub get
flutter run --release            # no aparelho conectado
flutter build apk --release      # build/app/outputs/flutter-apk/app-release.apk
```

Coloque músicas em `Armazenamento Interno/Music/` (subpastas valem) e abra o app.

**Windows:** Visual Studio com "Desenvolvimento para desktop com C++" e o Modo de Desenvolvedor do Windows ligado (os plugins usam symlinks).

```powershell
flutter run -d windows
flutter build windows --release  # build/windows/x64/runner/Release/resonance.exe
```

**Linux:** `sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev libmpv-dev mpv libayatana-appindicator3-dev`

```bash
flutter run -d linux
flutter build linux --release    # build/linux/x64/release/bundle/
```

**macOS:** Xcode.

```bash
flutter run -d macos
flutter build macos --release
```

O app de computador abre a pasta Music do usuário (no Windows, `C:\Users\<usuário>\Music`).

## Qualidade

```powershell
flutter analyze
flutter test
```

Os testes cobrem fila, handler (com um motor falso), biblioteca, playlists, edições, letras, estatísticas, árvore do Android Auto e as telas principais.

## Limitações conhecidas

- O app de computador foi testado no Windows (build, motor mpv, biblioteca, interface, atalhos e bandeja). Linux e macOS usam o mesmo código e os mesmos pacotes multiplataforma, e o CI compila os três, mas ainda não foram executados em máquinas reais.
- Linux: precisa de `libmpv` instalado; o ícone da bandeja depende de `libayatana-appindicator` (alguns ambientes GNOME precisam da extensão AppIndicator). "Iniciar com o sistema" cria um `.desktop` em `~/.config/autostart`.
- macOS: o app roda sem App Sandbox (para ler `~/Music` e abrir o soquete de instância única), então não serve como está para a Mac App Store. "Iniciar com o sistema" não está disponível.
- No desktop o equalizador usa filtros do mpv (5 bandas, ±12 dB); no Android usa o equalizador do aparelho.

- O que depende do aparelho real (gapless/crossfade, equalizador, widget, atalhos, Android Auto, parar ao remover dos recentes) não é coberto pelos testes automáticos e precisa de conferência no celular.
- O widget só controla a reprodução com o app ativo (tocando ou nos recentes), pois usa o mesmo caminho dos botões do fone.
- As barras animadas da tela Tocando agora são decorativas: não leem o sinal de áudio, o que exigiria a permissão de gravar áudio.
- Em aparelhos Xiaomi, a economia de bateria pode interromper a música com a tela apagada; há um atalho nos Ajustes.
- Android Auto exige instalar o app por uma loja ou ativar o modo desenvolvedor do Android Auto.

## Roadmap

- Migrar playlists e estatísticas para SQLite se as bibliotecas ficarem muito grandes.
- Cache de capas por álbum e pré-carregamento da próxima capa.

## Autor

Criado por **Pedro Nícolas Gomes de Souza**.
