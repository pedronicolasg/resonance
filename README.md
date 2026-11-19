# RESONANCE

Player de música **offline** para Android, feito em Flutter. Lê somente a pasta `Music/` do armazenamento interno, toca em segundo plano com controles na tela de bloqueio e não usa internet, anúncios nem telemetria.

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

## Regras do projeto

| Regra | Como é cumprida |
|---|---|
| Só a pasta `Music/` | Consulta ao MediaStore restrita a `external_primary` e `RELATIVE_PATH LIKE 'Music/%'`, revalidada no Dart (`lib/data/music_scope.dart`). |
| Sem `MANAGE_EXTERNAL_STORAGE` | Só `READ_MEDIA_AUDIO` (ou `READ_EXTERNAL_STORAGE` até o Android 12). |
| Sem internet | O manifesto de release não declara a permissão `INTERNET` (só o de debug, usado pelo hot reload). Nada é enviado nem baixado. |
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

Requisitos: Flutter 3.50 (Dart 3.14), Android SDK com NDK 28.2.13676358 e um aparelho Android.

```powershell
flutter pub get
flutter run --release            # no aparelho conectado
flutter build apk --release      # build/app/outputs/flutter-apk/app-release.apk
```

Coloque músicas em `Armazenamento Interno/Music/` (subpastas valem) e abra o app.

## Qualidade

```powershell
flutter analyze
flutter test
```

Os testes cobrem fila, handler (com um motor falso), biblioteca, playlists, edições, letras, estatísticas, árvore do Android Auto e as telas principais.

## Limitações conhecidas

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
