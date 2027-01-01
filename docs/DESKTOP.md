# App de computador (Windows, Linux e macOS)

Mesmas funções do app de celular, com interface própria para mouse e teclado, no mesmo estilo preto e branco chanfrado.

- **Biblioteca:** `C:\Users\<usuário>\Music` no Windows, `~/Music` no Linux (respeita `XDG_MUSIC_DIR`) e no macOS, com subpastas. Lê as tags (mp3, flac, m4a, ogg, opus, wav, wma, aiff e outros) e usa a capa embutida ou `cover.jpg`/`folder.jpg` da pasta. Atualiza sozinha quando a pasta muda. Para testar com outra pasta: `RESONANCE_MUSIC_DIR`.
- **Áudio:** mpv (via `media_kit`) com gapless, transição suave, velocidade, volume, equalizador de 5 bandas e reforço de volume.
- **Segundo plano:** fechar a janela manda o app para a bandeja do sistema, e a música continua. O menu da bandeja tem Reproduzir/Pausar, Anterior, Próxima e Sair. Há instância única (abrir de novo traz a janela) e "Iniciar com o sistema" (Windows e Linux). As teclas de mídia do teclado funcionam pelo sistema (`audio_service`).
- **Interface:** barra de título própria, navegação lateral (Músicas, Álbuns, Artistas, listas automáticas e playlists), tabela de músicas com seleção (Ctrl/Shift), duplo clique para tocar, botão direito, arrastar para uma playlist, painéis de fila e Tocando agora (com um trecho da letra, que pode ser maximizada sobre as cores da capa), barra do player com busca, volume e Loop Bubble.
- **Celular (USB):** em Ajustes, sincroniza músicas e playlists com o celular pela depuração USB, sem duplicatas; pode rodar sozinho ao conectar o cabo. Veja [SYNC.md](SYNC.md).
- **Atalhos:** Espaço (tocar/pausar), Ctrl+→/← (próxima/anterior), Ctrl+↑/↓ (volume), M (silenciar), Ctrl+F (buscar), Ctrl+L (letra em destaque; Esc volta), Ctrl+J (fila). No macOS, ⌘ no lugar de Ctrl.

## Limitações

- Testado no Windows (build, motor mpv, biblioteca, interface, atalhos e bandeja). Linux e macOS usam o mesmo código e os mesmos pacotes multiplataforma, e o CI compila os três, mas ainda não foram executados em máquinas reais.
- Linux: precisa de `libmpv`; o ícone da bandeja depende de `libayatana-appindicator` (alguns ambientes GNOME precisam da extensão AppIndicator). "Iniciar com o sistema" cria um `.desktop` em `~/.config/autostart`.
- macOS: o app roda sem App Sandbox (para ler `~/Music` e abrir o soquete de instância única), então não serve como está para a Mac App Store. "Iniciar com o sistema" não está disponível.
- O equalizador usa filtros do mpv (5 bandas, ±12 dB); no Android usa o equalizador do aparelho.
