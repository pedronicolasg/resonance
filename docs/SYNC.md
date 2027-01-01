# Sincronizar com o celular por USB

O app de computador espelha a biblioteca com o celular pelo cabo USB, com a depuração USB do Android. A sincronização é **absoluta e num sentido só, o que você escolher**: o destino fica exatamente como a origem. Não precisa de internet (só para baixar o `adb` uma vez, se ele não estiver instalado).

## Como usar

1. No celular, ative as **Opções do desenvolvedor** (toque 7 vezes em *Número da versão*, em *Sobre o telefone*) e ligue a **Depuração USB**.
2. Instale e abra o Resonance no celular pelo menos uma vez.
3. Conecte o cabo e aceite o pedido **Permitir depuração USB** no celular (marque "Sempre permitir deste computador").
4. No computador: **Ajustes › Celular (USB)**, escolha o **Sentido da sincronização** e toque em **Sincronizar agora**.

Se a sincronização for apagar músicas do destino, o app mostra quantas e quais antes de mexer em qualquer arquivo, e só segue com a sua confirmação.

## O que acontece

Com **Computador → Celular**, o celular passa a ser igual ao computador. Com **Celular → Computador**, é o computador que passa a ser igual ao celular. Em qualquer sentido:

- **Músicas:** o destino ganha o que lhe falta e **perde o que a origem não tem**. O que já é igual não é copiado de novo, por causa da velocidade: são consideradas a mesma música
  - o mesmo caminho dentro de `Music` (sem diferenciar maiúsculas);
  - o mesmo nome de arquivo e o mesmo tamanho;
  - o mesmo tamanho e o mesmo conteúdo (MD5, calculado só nesse caso).

  Uma música igual que está em outra pasta ou com outro nome é só **movida/renomeada** no destino para ficar com o caminho da origem. Se o caminho é o mesmo mas o tamanho mudou, o arquivo é substituído. Duas cópias na origem continuam duas cópias no destino.
- **Tudo o que você construiu no app:** playlists, favoritas, contadores de reprodução (mais tocadas e tocadas recentemente), edições de título/artista/álbum/ano/faixa, **capas personalizadas**, letras e bubbles salvas do Loop Bubble. O destino fica com exatamente os dados da origem (os dele são substituídos).
- Só entram músicas dentro de `Music` (no celular, também as baixadas pelo app). Ajustes do aparelho (volume, equalizador, janela…) não são sincronizados.

### Proteções

- Se a biblioteca de **origem** estiver vazia, nada é apagado do destino (evita esvaziar um aparelho por um erro de leitura).
- Se algum arquivo falhar ao ser copiado, **nada é apagado** naquela rodada; a seguinte termina o serviço.
- Cada música é enviada para um arquivo temporário e só então movida para `Music/`: um envio interrompido nunca deixa uma música pela metade.
- A sincronização automática apaga sem perguntar (ela avisa disso ao ser ligada).

### Automática

Com **Sincronizar automaticamente** ligada, o app sincroniza quando o celular é conectado e de novo quando algo muda com ele conectado (uma música, uma playlist, uma letra…), sempre no sentido escolhido.

## Como funciona

```
Computador (PhoneSync)                         Celular (AppController + SyncInbox)
  adb devices / pm path                          ao abrir e a cada mudança:
  cat .../sync/phone_state.json   ◄────────────    grava phone_state.json (revisão + assinatura)
  find /sdcard/Music ... (tamanhos)
  planMirror → mv / adb push / rm
  [PC→celular] push covers/ + incoming.json (apply)
  [celular→PC] push incoming.json (export)
  am broadcast br.resonance.action.SYNC  ──────►  apply: troca todos os dados (SQLite) e copia as capas
                                                  export: grava export.json e covers/
  cat .../sync/result.json        ◄────────────   grava result.json
  [celular→PC] pull export.json + covers/ → importa no SQLite do computador
```

- A troca acontece em `Android/data/br.resonance.resonance/files/sync`, a pasta própria do app no armazenamento compartilhado: o `adb` alcança, o app lê sem permissão e nada do armazenamento privado é exposto.
- O computador guarda, por aparelho, a impressão digital dos dados na última sincronização confirmada (`phone_sync/base-<serial>.json` no diretório de suporte do app). Se nem o computador nem o celular mudaram os dados desde então, eles não são trocados de novo.
- Se o app do celular estiver aberto, ele recebe o aviso por broadcast, sem vir para a frente. Se estiver fechado, a sincronização manual e a feita ao conectar o abrem; nas automáticas seguintes o pedido fica guardado e é aplicado quando você abrir o app.
- Depois de apagar ou mover arquivos no celular, o app pede ao sistema para reindexar esses caminhos (`MediaScannerConnection`), para a biblioteca refletir a mudança na hora.
- `adb`: usa o que estiver no `PATH` ou no Android SDK; se não houver, baixa o *platform-tools* oficial do Google (`dl.google.com`) para a pasta do app.
- Os dois apps precisam ser desta versão (formato 4 do protocolo). Com um app antigo no celular, o computador pede para atualizá-lo.

## Código

| Peça | Arquivo |
|---|---|
| Formato dos arquivos trocados e dos dados | `lib/sync/sync_protocol.dart` |
| Comparação e plano de espelhamento (lógica pura) | `lib/sync/sync_plan.dart` |
| Chamadas ao `adb` | `lib/sync/adb.dart` |
| Lado do computador (fluxo, automática, base) | `lib/sync/phone_sync.dart` |
| Lado do celular (pasta de troca) | `lib/sync/sync_inbox.dart`, `AppController.importSync` |
| Dados do usuário (SQLite) | `lib/data/app_database.dart`, `lib/data/user_data.dart` |
| Broadcast e indexação no Android | `MainActivity.kt` (`syncReceiver`, `scanFiles`) |
| Tela | `lib/desktop/desktop_settings.dart` (`_PhoneSyncSection`) |

Os testes (`test/phone_sync_test.dart`) simulam o celular numa pasta temporária, interpretando os comandos de `adb`, e rodam os dois sentidos com o `AppController` de verdade do lado do celular.

## Limitações

- Com mais de um celular conectado, sincroniza o primeiro autorizado.
- Depuração USB por Wi-Fi (`adb connect`) também funciona, mas não foi testada.
- Músicas fora de `Music` (e pastas que o app não lê) não participam.
