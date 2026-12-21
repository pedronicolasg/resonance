# Baixar para ouvir offline

> Os downloads são para audição pessoal offline. Respeite os termos de uso do YouTube e os direitos autorais do conteúdo. O projeto não é afiliado nem endossado pelo YouTube.

O app converte o áudio de um link do YouTube em MP3 192 kbps, com título, artista (nome do canal) e capa quadrada (até 720×720, recorte central da miniatura).

## Em segundo plano

- Ao tocar em **Baixar**, a folha (ou o diálogo, no computador) se fecha e o download segue por conta própria: o resto do app fica livre. Enquanto baixa, um **ícone de música com um anel de progresso** flutua sobre qualquer tela (uma playlist mostra também "2/10"). Dá para arrastá-lo para outro canto; tocar nele abre os detalhes e o botão de cancelar.
- Ao terminar (ou falhar), o app avisa com uma mensagem; se você saiu do app, no Android o aviso vai por notificação.
- Android: o download continua com a tela apagada e **mesmo se você remover o app dos recentes**. O serviço em primeiro plano mantém o processo vivo e, enquanto baixa, o serviço de mídia também fica ligado (é nele que vive o motor do Flutter onde o download roda); remover o app dos recentes durante o download só pausa a música.
- Computador: fechar a janela manda o app para a bandeja e o download continua.

## Android

- Na Biblioteca, toque no ícone de download, cole um link do YouTube e, se quiser, escolha uma playlist.
- Link de playlist baixa todas as faixas, uma por vez; num vídeo aberto dentro de uma playlist, marque "Baixar a playlist inteira". "Mix" automático conta como vídeo avulso. Cancelar mantém as faixas prontas, e repetir não baixa de novo o que já existe.
- Os arquivos ficam na pasta própria do app (`Android/data/br.resonance.resonance/files/Downloads`) e **são apagados se o app for desinstalado**. Ainda não há botão para excluir uma música baixada.
- Se o YouTube recusar (SABR/403), o app atualiza o yt-dlp e tenta de novo.
- yt-dlp, Python e FFmpeg vêm do [youtubedl-android](https://github.com/yausername/youtubedl-android) (**GPL-3.0**; considere isso ao distribuir o APK). A versão está fixada em `android/app/build.gradle.kts`, com o passo a passo para atualizar.
- Gere o APK por arquitetura: `flutter build apk --release --split-per-abi`.

## Computador (Windows, Linux e macOS)

- Mesmo fluxo, pelo ícone de download em Músicas. Os MP3 vão para `Music/Downloads`, são arquivos seus e continuam lá se o app for removido.
- Usa o yt-dlp, o FFmpeg/ffprobe e o Deno instalados no sistema. O que faltar é baixado das publicações oficiais no GitHub (yt-dlp, yt-dlp/FFmpeg-Builds, Deno), com SHA-256 conferido, para a pasta de dados do app.
- Se o YouTube recusar o download, o app baixa um yt-dlp mais novo para si, sem mexer no instalado.
- macOS: o FFmpeg não é baixado pelo app; instale com `brew install ffmpeg`.
- Linux: para descompactar o Deno é preciso ter `unzip`.
