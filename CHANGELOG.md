# Changelog

O formato segue o [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/).

## [Não lançado]

### Adicionado
- **Sincronização com o celular por USB** (depuração USB): o app de computador envia ao celular só as músicas que ele não tem (sem duplicatas, mesmo com outro nome ou pasta), junta as playlists dos dois lados e, se você quiser, traz as músicas que só estão no celular. Pode rodar sozinha ao conectar o cabo. Veja [docs/SYNC.md](docs/SYNC.md).
- Android, Windows, Linux e macOS: **Baixar para ouvir offline** (link do YouTube para MP3 192 kbps com tags e capa), com progresso, cancelamento, nova tentativa e escolha opcional de playlist.
- Download de playlists inteiras do YouTube, com contagem de faixas; as que falham são puladas.
- Capas das músicas baixadas quadradas e com qualidade bem maior (até 720×720). Quem já foi baixada precisa ser baixada de novo pelo link do vídeo para ganhar a capa nova.

### Alterado
- O app Android passa a declarar a permissão `INTERNET`, usada só pelos downloads.

## [2.2.0] - 2026-11-20

### Adicionado
- **App de computador para Windows, Linux e macOS**, no mesmo repositório e com a mesma lógica do app de celular.
  - Lê a pasta `Music` do usuário (`C:\Users\<usuário>\Music` no Windows, `~/Music` no Linux e no macOS, ou a pasta definida em `user-dirs.dirs`), com subpastas, tags (mp3, flac, m4a, ogg, opus, wav e outros) e capas embutidas ou `cover.jpg` da pasta. A biblioteca atualiza sozinha quando a pasta muda.
  - Motor de áudio próprio sobre o mpv (`media_kit`): gapless, transição suave, velocidade, volume, equalizador de 5 bandas e reforço de volume.
  - Interface própria para o computador, no mesmo estilo preto e branco chanfrado: barra de título desenhada pelo app, navegação lateral, tabela de músicas (seleção com Ctrl/Shift, duplo clique, botão direito, arrastar para uma playlist), painéis de fila, letra e Tocando agora, e barra do player com busca e volume.
  - Segundo plano: ao fechar a janela o app vai para a bandeja do sistema e continua tocando (menu com Reproduzir/Pausar, Anterior, Próxima e Sair), instância única, "Iniciar com o sistema" (Windows e Linux) e controles de mídia do sistema (teclas de mídia).
  - Atalhos de teclado: Espaço, Ctrl+setas, M, Ctrl+F, Ctrl+L e Ctrl+J.
- Volume geral no motor de áudio (usado no desktop).
- O CI compila o app nos três sistemas.

## [2.1.0] - 2026-11-18

### Adicionado
- Timer de sono (15, 30 ou 60 min, ou ao fim da faixa) e velocidade de 0,5× a 2×.
- Telas de álbum e de artista, abertas pelas abas da biblioteca, pelo artista na tela Tocando agora ou pelo menu da música.
- Listas automáticas: Tocadas recentemente, Mais tocadas e Adicionadas recentemente.
- Seleção múltipla com ações em lote, filtro de favoritas, busca dentro das listas e índice A–Z.
- Equalizador com presets e reforço de volume.
- Letras sincronizadas (`.lrc`) ou em texto.
- Reprodução sem pausa (gapless) e transição suave (crossfade).
- Atualização automática da biblioteca ao voltar ao app e quando a mídia muda.
- Widget de tela inicial, atalhos do ícone e árvore de mídia para Android Auto/Bluetooth.
- Botão do fone com 1, 2 e 3 toques.
- Barras animadas e cores da capa na tela Tocando agora (opcionais).
- Layout em duas colunas e navegação lateral em telas largas.
- Aviso de faixas indisponíveis nas playlists.

### Alterado
- A barra de progresso voltou a ser um slider contínuo.
- Tela de Ajustes reorganizada, com o nome do autor em "Sobre".
- Versão do app (`pubspec.yaml`) alinhada com a exibida nos Ajustes.

## [2.0.0]

### Adicionado
- Interface refeita em preto e branco, tema claro espelhado.
- Playlists em JSON local e edição de título, artista, capa e demais informações.
- Opção de parar a música ao remover o app dos recentes.

## [1.0.0]

- Primeira versão: leitura da pasta `Music/`, reprodução em segundo plano, favoritos e fila.
