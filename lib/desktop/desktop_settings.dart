import 'package:material_ui/material_ui.dart';

import '../core/platform.dart';
import '../design/design.dart';
import '../data/music_scope.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../sync/phone_sync.dart';
import '../ui/screens/settings_screen.dart' show appCreator, appVersion;
import '../ui/widgets/settings_parts.dart' show SettingsGroup;
import 'desktop_dialogs.dart';
import 'desktop_nav.dart';
import 'window_host.dart';

/// Ajustes do app de computador.
class DesktopSettingsView extends StatelessWidget {
  const DesktopSettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final host = DesktopScope.hostOf(context);
    final phoneSync = DesktopScope.phoneSyncOf(context);
    final mac =
        isDesktopPlatform && Theme.of(context).platform == TargetPlatform.macOS;
    final mod = mac ? '⌘' : 'Ctrl';
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(32, 28, 32, 40),
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Eyebrow('RESONANCE'),
                  const SizedBox(height: 8),
                  Text('Ajustes', style: Type.display.copyWith(fontSize: 40)),
                  const SizedBox(height: 28),
                  _Section('Aparência', [
                    _Row(
                      title: 'Tom da capa',
                      description: 'O painel Tocando agora se veste com as cores da capa do álbum.',
                      control: Switch(
                        value: app.coverColors,
                        onChanged: app.setCoverColors,
                      ),
                    ),
                    _Row(
                      title: 'Barras animadas',
                      description:
                          'Animação decorativa enquanto a música toca.',
                      control: Switch(
                        value: app.visualizer,
                        onChanged: app.setVisualizer,
                      ),
                    ),
                  ]),
                  _Section('Reprodução', [
                    _Row(
                      title: 'Sem pausa entre músicas',
                      description: 'Uma música emenda na outra, sem silêncio.',
                      control: Switch(
                        value: app.gapless,
                        onChanged: app.setGapless,
                      ),
                    ),
                    _CrossfadeRow(app: app),
                    _Row(
                      title: 'Equalizador e volume',
                      description: app.fx.eqEnabled
                          ? 'Equalizador ligado'
                          : 'Graves, agudos e reforço de volume',
                      control: AppButton(
                        onPressed: () => showEqualizerDialog(context),
                        label: 'Abrir',
                        compact: true,
                        style: AppButtonStyle.outline,
                      ),
                    ),
                  ]),
                  _Section('Janela e segundo plano', [
                    _Row(
                      title: 'Continuar tocando ao fechar a janela',
                      description: app.keepPlaying
                          ? 'O RESONANCE vai para a bandeja do sistema e a música não para. Para sair de vez, use Sair no menu da bandeja.'
                          : 'Fechar a janela encerra o RESONANCE e a música.',
                      control: Switch(
                        value: app.keepPlaying,
                        onChanged: app.setKeepPlaying,
                      ),
                    ),
                    if (host.startupSupported) _StartupRow(host: host),
                  ]),
                  _Section('Biblioteca', [
                    _Row(
                      title: 'Pasta de músicas',
                      description: '$musicDisplayPath (e subpastas)',
                      control: AppButton(
                        onPressed: app.source.openAppSettings,
                        label: 'Abrir pasta',
                        compact: true,
                        style: AppButtonStyle.outline,
                      ),
                    ),
                    _Row(
                      title: 'Músicas',
                      control: Text(
                        '${app.tracks.length}',
                        style: Type.body.copyWith(color: Tone.textDim),
                      ),
                    ),
                    _Row(
                      title: 'Playlists',
                      control: Text(
                        '${app.playlists.length}',
                        style: Type.body.copyWith(color: Tone.textDim),
                      ),
                    ),
                    _Row(
                      title: 'Atualizar biblioteca',
                      description:
                          'Última vez: ${_fmt(app.lastScan)}. Ela também atualiza sozinha quando a pasta muda.',
                      control: app.status == LibraryStatus.loading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : AppButton(
                              onPressed: () => app.scan(),
                              label: 'Atualizar',
                              compact: true,
                              style: AppButtonStyle.outline,
                            ),
                    ),
                  ]),
                  if (phoneSync != null) _PhoneSyncSection(sync: phoneSync),
                  _Section('Atalhos de teclado', [
                    for (final (keys, what) in [
                      ('Espaço', 'Reproduzir ou pausar'),
                      ('$mod + →', 'Próxima música'),
                      ('$mod + ←', 'Música anterior'),
                      ('$mod + ↑ / ↓', 'Aumentar ou diminuir o volume'),
                      ('M', 'Silenciar'),
                      ('$mod + F', 'Buscar na biblioteca'),
                      ('$mod + L', 'Mostrar ou esconder a letra'),
                      ('$mod + J', 'Mostrar ou esconder a fila'),
                      ('Enter', 'Tocar a música selecionada'),
                      (
                        '$mod + clique / Shift + clique',
                        'Selecionar várias músicas',
                      ),
                      (
                        'Botões de mídia do teclado',
                        'Também funcionam, com a janela em segundo plano',
                      ),
                    ])
                      _Row(title: what, control: _Keys(keys)),
                  ]),
                  _Section('Sobre', [
                    _Row(
                      title: 'Criado por',
                      control: Text(
                        appCreator,
                        style: Type.body.copyWith(color: Tone.textDim),
                      ),
                    ),
                    _Row(
                      title: 'Versão',
                      control: Text(
                        appVersion,
                        style: Type.body.copyWith(color: Tone.textDim),
                      ),
                    ),
                    _Row(
                      title: 'Privacidade',
                      control: Text(
                        'Funciona offline, sem anúncios',
                        style: Type.body.copyWith(color: Tone.textDim),
                      ),
                    ),
                  ]),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _fmt(DateTime? t) {
    if (t == null) return 'nunca';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.day)}/${two(t.month)}/${t.year} ${two(t.hour)}:${two(t.minute)}';
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.rows);
  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => SettingsGroup(title, rows);
}

class _Row extends StatelessWidget {
  const _Row({required this.title, this.description, required this.control});
  final String title;
  final String? description;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Type.title.copyWith(fontWeight: FontWeight.w500)),
        if (description != null) ...[
          const SizedBox(height: 2),
          Text(description!, style: Type.small),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: LayoutBuilder(
        builder: (context, box) {
          // Janela estreita (painel lateral aberto): o controle desce para baixo do texto.
          if (box.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                text,
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: control,
                  ),
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: text),
              const SizedBox(width: 16),
              control,
            ],
          );
        },
      ),
    );
  }
}

/// Teclas de um atalho, em caixinhas chanfradas.
class _Keys extends StatelessWidget {
  const _Keys(this.keys);
  final String keys;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: ShapeDecoration(
        color: Tone.s3,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(Rad.xs + 2),
          side: const BorderSide(color: Tone.lineStrong),
        ),
      ),
      child: Text(keys, style: Type.mono.copyWith(color: Tone.text)),
    );
  }
}

class _CrossfadeRow extends StatefulWidget {
  const _CrossfadeRow({required this.app});
  final AppController app;

  @override
  State<_CrossfadeRow> createState() => _CrossfadeRowState();
}

class _CrossfadeRowState extends State<_CrossfadeRow> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final v = _drag ?? widget.app.crossfadeSec.toDouble();
    final label = v == 0 ? 'Desligada' : '${v.round()} s';
    return _Row(
      title: 'Transição suave',
      description: 'Uma música se mistura com a próxima.',
      control: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 220,
              child: Slider(
                min: 0,
                max: 12,
                divisions: 12,
                value: v,
                label: label,
                onChanged: (x) => setState(() => _drag = x),
                onChangeEnd: (x) {
                  setState(() => _drag = null);
                  widget.app.setCrossfade(x.round());
                },
              ),
            ),
            SizedBox(
              width: 64,
              child: Text(
                label,
                textAlign: TextAlign.end,
                style: Type.mono.copyWith(color: Tone.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StartupRow extends StatefulWidget {
  const _StartupRow({required this.host});
  final WindowHost host;

  @override
  State<_StartupRow> createState() => _StartupRowState();
}

class _StartupRowState extends State<_StartupRow> {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final v = await widget.host.isStartupEnabled();
    if (mounted) setState(() => _enabled = v);
  }

  Future<void> _set(bool v) async {
    setState(() => _enabled = v);
    try {
      await widget.host.setStartup(v);
    } catch (_) {
      if (mounted) setState(() => _enabled = !v);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Row(
      title: 'Iniciar com o sistema',
      description: 'Abre direto na bandeja quando você entra no computador.',
      control: Switch(
        value: _enabled ?? false,
        onChanged: _enabled == null ? null : _set,
      ),
    );
  }
}

/// Sincronização com o celular pela depuração USB.
class _PhoneSyncSection extends StatefulWidget {
  const _PhoneSyncSection({required this.sync});
  final PhoneSync sync;

  @override
  State<_PhoneSyncSection> createState() => _PhoneSyncSectionState();
}

class _PhoneSyncSectionState extends State<_PhoneSyncSection> {
  @override
  void initState() {
    super.initState();
    // Mostra a situação atual sem baixar nada (o adb só é baixado ao sincronizar).
    if (!widget.sync.syncing) widget.sync.refresh();
  }

  static String _size(int bytes) => bytes >= 1 << 30
      ? '${(bytes / (1 << 30)).toStringAsFixed(1)} GB'
      : '${(bytes / (1 << 20)).toStringAsFixed(0)} MB';

  static String _confirmText(SyncPlan plan) {
    final n = plan.removals;
    final names = plan.removalSample.join(', ');
    return '${n == 1 ? '1 música será apagada' : '$n músicas serão apagadas'} d${plan.destination} '
        'por não existirem no ${plan.origin} ($names${n > 5 ? ' e mais ${n - 5}' : ''}). '
        '${plan.copies > 0 ? 'Também serão copiadas ${plan.copies} (${_size(plan.bytes)}). ' : ''}'
        'Playlists, favoritas, estatísticas, letras, capas e edições também ficam iguais ao ${plan.origin}. '
        'Isso não pode ser desfeito.';
  }

  (String, String) _status(PhoneSync s) {
    final name = s.device?.label ?? 'celular';
    return switch (s.link) {
      PhoneLink.ready => (
        'Conectado: $name',
        s.lastReport?.summary ?? 'Pronto para sincronizar.',
      ),
      PhoneLink.unauthorized => (
        'Aguardando autorização',
        'Desbloqueie o celular e toque em Permitir no pedido de depuração USB.',
      ),
      PhoneLink.offline => (
        'O celular não respondeu',
        'Desconecte e conecte o cabo de novo.',
      ),
      PhoneLink.notInstalled => (
        'Resonance não instalado em $name',
        'Instale o app no celular para sincronizar.',
      ),
      PhoneLink.noAdb => (
        'Nenhum celular conectado',
        'Na primeira sincronização o RESONANCE baixa o adb (ferramenta oficial do Android).',
      ),
      _ => (
        'Nenhum celular conectado',
        'Conecte o cabo USB com a Depuração USB ligada (Opções do desenvolvedor do Android).',
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.sync;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final (title, description) = _status(s);
        return _Section('Celular (USB)', [
          if (s.syncing)
            _Row(
              title: s.note ?? 'Sincronizando…',
              description: s.device?.label,
              control: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 160,
                    child: LinearProgressIndicator(value: s.progress),
                  ),
                  const SizedBox(width: 12),
                  AppButton(
                    onPressed: s.cancel,
                    label: 'Cancelar',
                    compact: true,
                    style: AppButtonStyle.outline,
                  ),
                ],
              ),
            )
          else
            _Row(
              title: title,
              description: s.error == null
                  ? description
                  : '${s.error}\n$description',
              control: AppButton(
                onPressed: () => s.syncNow(
                  confirm: (plan) => showConfirm(
                    context,
                    title:
                        'Apagar músicas d${plan.direction == SyncDirection.pcToPhone ? 'o celular' : 'o computador'}?',
                    message: _confirmText(plan),
                    action: 'Sincronizar',
                  ),
                ),
                label: 'Sincronizar agora',
                compact: true,
              ),
            ),
          _Row(
            title: 'Sentido da sincronização',
            description: s.direction == SyncDirection.pcToPhone
                ? 'O celular vai ficar IGUAL ao computador: o que só existe nele é apagado.'
                : 'O computador vai ficar IGUAL ao celular: o que só existe nele (em $musicDisplayPath) é apagado.',
            control: SizedBox(
              width: 340,
              child: SegmentedTabs(
                labels: const ['Computador → Celular', 'Celular → Computador'],
                selected: s.direction == SyncDirection.pcToPhone ? 0 : 1,
                onChanged: (i) => s.setDirection(
                  i == 0 ? SyncDirection.pcToPhone : SyncDirection.phoneToPc,
                ),
              ),
            ),
          ),
          _Row(
            title: 'Sincronizar automaticamente',
            description: 'Ao conectar o celular e de novo quando algo mudar com ele conectado, sempre no sentido acima e sem perguntar antes de apagar.',
            control: Switch(
              value: s.autoSync,
              onChanged: (on) async {
                if (on) {
                  final ok = await showConfirm(
                    context,
                    title: 'Ligar a sincronização automática?',
                    message: s.direction == SyncDirection.pcToPhone
                        ? 'Toda vez, o celular será deixado igual ao computador, apagando dele o que não existir aqui. Sem perguntar.'
                        : 'Toda vez, o computador será deixado igual ao celular, apagando daqui o que não existir lá. Sem perguntar.',
                    action: 'Ligar',
                  );
                  if (!ok) return;
                }
                await s.setAutoSync(on);
              },
            ),
          ),
          _Row(
            title: 'Como funciona',
            description: 'A sincronização é absoluta: músicas, playlists, favoritas, estatísticas, letras, capas personalizadas e edições de metadados ficam idênticas nos dois lados. O que já é igual não é copiado de novo, mesmo com outro nome ou em outra pasta.',
            control: const SizedBox.shrink(),
          ),
        ]);
      },
    );
  }
}
