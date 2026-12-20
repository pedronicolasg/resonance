# Sincronizar com o celular por USB

O app de computador manda para o celular as músicas novas e junta as playlists dos dois lados, pelo cabo USB com a depuração USB do Android. Não precisa de internet (só para baixar o `adb` uma vez, se ele não estiver instalado).

## Como usar

1. No celular, ative as **Opções do desenvolvedor** (toque 7 vezes em *Número da versão*, em *Sobre o telefone*) e ligue a **Depuração USB**.
2. Instale e abra o Resonance no celular pelo menos uma vez.
3. Conecte o cabo e aceite o pedido **Permitir depuração USB** no celular (marque "Sempre permitir deste computador").
4. No computador: **Ajustes › Celular (USB) › Sincronizar agora**, ou ligue **Sincronizar automaticamente**.

Com a automática ligada, o app sincroniza quando o celular é conectado e de novo sempre que algo muda com ele conectado (uma música baixada, uma playlist editada no computador ou no celular).

## O que acontece

- **Músicas:** vão para o celular as que ele ainda não tem, na mesma subpasta (`Music/Rock/a.mp3` no computador → `Armazenamento interno/Music/Rock/a.mp3`). Uma música que o celular já tem **não é copiada de novo**, mesmo com outro nome ou em outra pasta. São consideradas a mesma música:
  - o mesmo caminho dentro de `Music` (sem diferenciar maiúsculas);
  - o mesmo nome de arquivo e o mesmo tamanho;
  - o mesmo tamanho e o mesmo conteúdo (MD5, calculado só nesse caso).
- **Trazer músicas do celular** (opcional): as que só existem no celular, inclusive as baixadas pelo app de celular, vêm para a pasta Music do computador, com as mesmas regras contra duplicatas.
- **Playlists:** juntadas nos dois lados.
  - Na primeira vez, playlists com o mesmo nome viram uma só, com as faixas das duas.
  - Depois disso: o que foi acrescentado de um lado entra no outro; o que foi tirado de um lado sai do outro; uma playlist criada aparece do outro lado; uma playlist apagada some do outro lado (a não ser que tenha sido alterada lá desde a última vez); renomear vale para os dois.
  - Uma playlist só recebe as faixas que existem naquele aparelho.
- **Nada é apagado** das pastas de música, de nenhum dos lados.

## Como funciona

```
Computador (PhoneSync)                         Celular (AppController + SyncInbox)
  adb devices / pm path                          ao abrir e a cada mudança de playlist:
  cat .../sync/phone_state.json   ◄────────────    grava phone_state.json (revisão + playlists)
  find /sdcard/Music ... (tamanhos)
  matchLibraries  →  adb push (arquivo temporário + mv)
  mergePlaylists  →  adb push .../sync/incoming.json
  am broadcast br.resonance.action.SYNC  ──────►  lê incoming.json, aplica as playlists,
                                                  indexa as músicas novas (MediaScanner)
  cat .../sync/result.json        ◄────────────   grava result.json
```

- A troca acontece em `Android/data/br.resonance.resonance/files/sync`, a pasta própria do app no armazenamento compartilhado: o `adb` alcança, o app lê sem permissão e nada do armazenamento privado é exposto.
- `incoming.json` diz sobre qual revisão do celular foi calculado. Se o celular mudou as playlists nesse meio tempo, ele só **acrescenta** o que veio (nada se perde) e a próxima sincronização acerta o resto.
- O computador guarda, por aparelho, como cada playlist ficou ao fim da última sincronização confirmada (`phone_sync/base-<serial>.json` no diretório de suporte do app). É isso que permite saber o que foi tirado ou apagado.
- Se o app do celular estiver aberto, ele recebe o aviso por broadcast, sem vir para a frente. Se estiver fechado, a sincronização manual e a feita ao conectar o abrem; nas automáticas seguintes o pedido fica guardado e é aplicado quando você abrir o app.
- Cada música é enviada para um arquivo temporário e só então movida para `Music/`: um envio interrompido nunca deixa uma música pela metade na biblioteca.
- `adb`: usa o que estiver no `PATH` ou no Android SDK; se não houver, baixa o *platform-tools* oficial do Google (`dl.google.com`) para a pasta do app.

## Código

| Peça | Arquivo |
|---|---|
| Formato dos arquivos trocados | `lib/sync/sync_protocol.dart` |
| Detecção de duplicatas e junção de playlists (lógica pura) | `lib/sync/sync_plan.dart` |
| Chamadas ao `adb` | `lib/sync/adb.dart` |
| Lado do computador (fluxo, automática, base) | `lib/sync/phone_sync.dart` |
| Lado do celular (pasta de troca) | `lib/sync/sync_inbox.dart`, `AppController.importSync` |
| Broadcast e indexação no Android | `MainActivity.kt` (`syncReceiver`, `scanFiles`) |
| Tela | `lib/desktop/desktop_settings.dart` (`_PhoneSyncSection`) |

Os testes (`test/phone_sync_test.dart`) simulam o celular numa pasta temporária, interpretando os comandos de `adb`, e rodam o fluxo inteiro com o `AppController` de verdade do lado do celular.

## Limitações

- Edições de faixa, letras, favoritas e contadores de reprodução não são sincronizados.
- Com mais de um celular conectado, sincroniza o primeiro autorizado.
- Uma música alterada no computador (por exemplo, tags reescritas) que já existe no celular com o mesmo caminho não é reenviada.
- Depuração USB por Wi-Fi (`adb connect`) também funciona, mas não foi testada.
