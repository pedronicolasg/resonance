import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/music_scope.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import 'equalizer_screen.dart';

/// Mantenha igual à versão do pubspec.yaml (há um teste que confere).
const appVersion = '2.2.0';
const appCreator = 'Pedro Nícolas Gomes de Souza';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final t = context.tt;
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: app,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
          children: [
            Text('Ajustes', style: t.headlineMedium),
            const SizedBox(height: 24),
            _Section('Aparência', [
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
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
              ),
              const _Divider(),
              SwitchListTile(
                value: app.coverColors,
                onChanged: app.setCoverColors,
                title: const Text('Cores da capa'),
                subtitle: const Text(
                  'A tela Tocando agora ganha um tom da capa do álbum.',
                ),
              ),
              const _Divider(),
              SwitchListTile(
                value: app.visualizer,
                onChanged: app.setVisualizer,
                title: const Text('Barras animadas'),
                subtitle: const Text(
                  'Animação decorativa enquanto a música toca.',
                ),
              ),
            ]),
            _Section('Reprodução', [
              SwitchListTile(
                value: app.keepPlaying,
                onChanged: app.setKeepPlaying,
                title: const Text('Tocar em segundo plano'),
                subtitle: Text(
                  app.keepPlaying
                      ? 'A música continua mesmo se você fechar o app.'
                      : 'A música para se você fechar o app dos recentes.',
                ),
              ),
              const _Divider(),
              SwitchListTile(
                value: app.gapless,
                onChanged: app.setGapless,
                title: const Text('Sem pausa entre músicas'),
                subtitle: const Text(
                  'Uma música emenda na outra, sem silêncio.',
                ),
              ),
              const _Divider(),
              _CrossfadeTile(app: app),
              const _Divider(),
              _ActionTile(
                title: 'Equalizador e volume',
                subtitle: app.fx.eqEnabled
                    ? 'Equalizador ligado'
                    : 'Graves, agudos e reforço de volume',
                onTap: () => openEqualizer(context),
              ),
              const _Divider(),
              const _InfoTile(
                'Botão do fone',
                '1 toque pausa, 2 pulam, 3 voltam',
              ),
              const _Divider(),
              _ActionTile(
                title: 'A música para com a tela apagada?',
                subtitle: 'Libere o uso de bateria do RESONANCE.',
                onTap: app.source.openBatterySettings,
              ),
            ]),
            _Section('Biblioteca', [
              _InfoTile('Pasta', musicDisplayPath),
              const _Divider(),
              _InfoTile('Músicas', '${app.tracks.length}'),
              const _Divider(),
              _InfoTile('Playlists', '${app.playlists.length}'),
              const _Divider(),
              _ActionTile(
                title: 'Atualizar biblioteca',
                subtitle: 'Última vez: ${_fmt(app.lastScan)}',
                loading: app.status == LibraryStatus.loading,
                onTap: app.status == LibraryStatus.loading
                    ? null
                    : () => app.scan(),
              ),
            ]),
            _Section('Permissões', [
              _InfoTile(
                'Acesso às músicas',
                app.permissionGranted ? 'Permitido' : 'Não permitido',
              ),
              const _Divider(),
              if (!app.permissionGranted) ...[
                _ActionTile(
                  title: 'Permitir acesso',
                  onTap: () => app.scan(requestPermission: true),
                ),
                const _Divider(),
              ],
              _ActionTile(
                title: 'Abrir ajustes do app',
                onTap: app.source.openAppSettings,
              ),
            ]),
            _Section('Sobre', [
              _InfoTile('Criado por', appCreator),
              const _Divider(),
              _InfoTile('Versão', appVersion),
              const _Divider(),
              const _InfoTile('Privacidade', 'Funciona offline, sem anúncios'),
            ]),
          ],
        ),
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
  const _Section(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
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
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: c.outline),
            ),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }
}

/// Duração do crossfade: 0 = desligado.
class _CrossfadeTile extends StatefulWidget {
  const _CrossfadeTile({required this.app});
  final AppController app;

  @override
  State<_CrossfadeTile> createState() => _CrossfadeTileState();
}

class _CrossfadeTileState extends State<_CrossfadeTile> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final v = _drag ?? widget.app.crossfadeSec.toDouble();
    final label = v == 0 ? 'Desligado' : '${v.round()} s';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Transição suave', style: context.tt.bodyLarge),
              ),
              Text(
                label,
                style: context.tt.bodyLarge!.copyWith(
                  color: context.rt.textDim,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Uma música se mistura com a próxima.',
            style: context.tt.bodySmall,
          ),
          Slider(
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
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();
  @override
  Widget build(BuildContext context) =>
      Divider(height: 1, thickness: 1, color: context.rt.outline);
}

class _InfoTile extends StatelessWidget {
  const _InfoTile(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = context.tt;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.bodyLarge),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: t.bodyLarge!.copyWith(color: context.rt.textDim),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.title,
    this.subtitle,
    this.onTap,
    this.loading = false,
  });
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: loading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.chevron_right_rounded),
    );
  }
}
