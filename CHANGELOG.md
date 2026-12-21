# Changelog

O formato segue o [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/).

## [2.3.0] - 2026-12-20

### Adicionado
- **Cache de capas por álbum e pré-carregamento da próxima capa**: as músicas de um álbum reaproveitam a capa já extraída, a capa conhecida aparece no primeiro quadro (sem piscar) e a da próxima música da fila é preparada antes da troca.
- **Download em segundo plano**: ao baixar, o popup se fecha e um ícone de música com anel de progresso flutua sobre o app (arrastável; tocar abre os detalhes). O resultado é avisado por mensagem e, fora do app, por notificação.
- **Sincronização com o celular por USB** (depuração USB), absoluta e completa: leva músicas, playlists, favoritas, estatísticas de reprodução, edições de metadados, capas personalizadas e letras, e pode rodar sozinha ao conectar o cabo. Veja [docs/SYNC.md](docs/SYNC.md).
- Android, Windows, Linux e macOS: **Baixar para ouvir offline** (link do YouTube para MP3 192 kbps com tags e capa), com progresso, cancelamento, nova tentativa e escolha opcional de playlist.
- Download de playlists inteiras do YouTube, com contagem de faixas; as que falham são puladas.
- Capas das músicas baixadas quadradas e com qualidade bem maior (até 720×720). Quem já foi baixada precisa ser baixada de novo pelo link do vídeo para ganhar a capa nova.

### Alterado
- **Playlists, favoritas, estatísticas, edições e letras agora ficam em SQLite** (celular e computador). Na primeira abertura da versão nova o formato antigo (JSON) é migrado por inteiro e apagado.
- **Sincronização absoluta, no sentido escolhido** (computador → celular ou celular → computador): o destino fica exatamente igual à origem. O que já é igual não é copiado de novo; o que a origem não tem é apagado do destino, com confirmação antes de apagar. Exige o app novo nos dois lados.
- A tela Tocando agora (celular e computador) se veste com as **cores da capa** (degradê, brilho atrás da capa, barra de progresso e barras animadas); capas em preto e branco ganham um cinza mais presente. "Tom da capa" passa a vir ligado.
- No computador, as playlists da lateral mostram as capas das primeiras músicas, como no celular.
- Android: o download continua mesmo se o app for removido dos recentes.
- **Nova interface, só no tema escuro**: preto, branco e um único violeta (#8C7BFF) para o que está vivo (faixa tocando, progresso, seleção e foco). Fonte Geist embutida, cantos contínuos, sistema de design único em `lib/design` e animações que respeitam "reduzir movimento".
- Nova tela **Início** (celular e computador), montada com o histórico e a biblioteca reais.
- **Player compacto sempre visível**: no celular e no tablet ele fica acima da navegação em todas as telas, inclusive álbuns, playlists e fila (as telas de detalhe abrem num navegador interno); no computador continua ancorado na base. O player expandido abre com a capa "voando" do compacto e fecha arrastando para baixo.
- Layouts por largura: navegação inferior no celular, trilho lateral no tablet, barra lateral que vira só ícones em janelas estreitas no computador.
- Removidos os temas claro e automático (e a opção em Ajustes). "Cores da capa" virou "Tom da capa" e acompanha só o brilho da capa, em cinza.
- O app Android passa a declarar a permissão `INTERNET`, usada só pelos downloads.

### Corrigido
- Capas da mesma coleção sendo extraídas uma a uma, e a arte padrão piscando antes de a capa aparecer.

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
