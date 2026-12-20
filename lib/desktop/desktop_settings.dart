import 'package:material_ui/material_ui.dart';

import '../core/platform.dart';
import '../core/theme.dart';
import '../data/music_scope.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../sync/phone_sync.dart';
import '../ui/screens/settings_screen.dart' show appCreator, appVersion;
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
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 40),
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Ajustes', style: context.tt.headlineLarge),
                  const SizedBox(height: 24),
                  _Section('Aparência', [
                    _Row(
                      title: 'Tema',
                      control: SegmentedButton<ThemeMode>(
                        showSelectedIcon: false,
                        style: SegmentedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: Text('Automático'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: Text('Escuro'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: Text('Claro'),
                          ),
                        ],
                        selected: {app.themeMode},
                        onSelectionChanged: (s) => app.setThemeMode(s.first),
                      ),
                    ),
                    _Row(
                      title: 'Cores da capa',
                      description: 'O painel Tocando agora ganha um tom da capa do álbum.',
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
                      control: OutlinedButton(
                        onPressed: () => showEqualizerDialog(context),
                        child: const Text('Abrir'),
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
                      control: OutlinedButton(
                        onPressed: app.source.openAppSettings,
                        child: const Text('Abrir pasta'),
                      ),
                    ),
                    _Row(
                      title: 'Músicas',
                      control: Text(
                        '${app.tracks.length}',
                        style: context.tt.bodyLarge,
                      ),
                    ),
                    _Row(
                      title: 'Playlists',
                      control: Text(
                        '${app.playlists.length}',
                        style: context.tt.bodyLarge,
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
                          : OutlinedButton(
                              onPressed: () => app.scan(),
                              child: const Text('Atualizar'),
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
                      control: Text(appCreator, style: context.tt.bodyLarge),
                    ),
                    _Row(
                      title: 'Versão',
                      control: Text(appVersion, style: context.tt.bodyLarge),
                    ),
                    _Row(
                      title: 'Privacidade',
                      control: Text(
                        'Funciona offline, sem anúncios',
                        style: context.tt.bodyLarge,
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
  Widget build(BuildContext context) {
    final c = context.rt;
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              title,
              style: context.tt.titleMedium!.copyWith(color: c.textDim),
            ),
          ),
          Material(
            color: c.surface,
            clipBehavior: Clip.antiAlias,
            shape: BeveledRectangleBorder(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                bottomRight: Radius.circular(16),
              ),
              side: BorderSide(color: c.outline),
            ),
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: c.outline),
                  rows[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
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
        Text(title, style: context.tt.bodyLarge),
        if (description != null) ...[
          const SizedBox(height: 2),
          Text(description!, style: context.dimStyle),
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
    final c = context.rt;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: ShapeDecoration(color: c.surfaceHigh, shape: c.cut(6)),
      child: Text(keys, style: context.tt.labelMedium!.copyWith(color: c.text)),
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
                style: context.tt.labelMedium,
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
                  OutlinedButton(
                    onPressed: s.cancel,
                    child: const Text('Cancelar'),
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
              control: FilledButton(
                onPressed: s.syncNow,
                child: const Text('Sincronizar agora'),
              ),
            ),
          _Row(
            title: 'Sincronizar automaticamente',
            description: 'Ao conectar o celular e de novo quando algo mudar com ele conectado.',
            control: Switch(value: s.autoSync, onChanged: s.setAutoSync),
          ),
          _Row(
            title: 'Trazer músicas do celular',
            description:
                'As músicas que só estão no celular também vêm para $musicDisplayPath.',
            control: Switch(
              value: s.pullFromPhone,
              onChanged: s.setPullFromPhone,
            ),
          ),
          _Row(
            title: 'Como funciona',
            description: 'Só vai o que falta: uma música que o celular já tem, mesmo com outro nome ou em outra pasta, não é copiada de novo. As playlists são juntadas nos dois lados e nenhum arquivo é apagado.',
            control: const SizedBox.shrink(),
          ),
        ]);
      },
    );
  }
}
