import 'package:material_ui/material_ui.dart';

import '../../data/music_scope.dart';
import '../../design/design.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../widgets/settings_parts.dart';
import 'equalizer_screen.dart';

/// Mantenha igual à versão do pubspec.yaml (há um teste que confere).
const appVersion = '2.2.0';
const appCreator = 'Pedro Nícolas Gomes de Souza';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final gut = gutterFor(MediaQuery.sizeOf(context).width);
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: app,
        builder: (context, _) => ContentWidth(
          max: 760,
          child: ListView(
            padding: EdgeInsets.fromLTRB(gut, Sp.x4, gut, Sp.x8),
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: Sp.x6),
                child: ScreenHeader(eyebrow: 'RESONANCE', title: 'Ajustes'),
              ),
              SettingsGroup('Aparência', [
                SettingSwitch(
                  value: app.coverColors,
                  onChanged: app.setCoverColors,
                  title: 'Tom da capa',
                  subtitle:
                      'O fundo do player acompanha o brilho da capa do álbum.',
                ),
                SettingSwitch(
                  value: app.visualizer,
                  onChanged: app.setVisualizer,
                  title: 'Barras animadas',
                  subtitle: 'Animação decorativa enquanto a música toca.',
                ),
              ]),
              SettingsGroup('Reprodução', [
                SettingSwitch(
                  value: app.keepPlaying,
                  onChanged: app.setKeepPlaying,
                  title: 'Tocar em segundo plano',
                  subtitle: app.keepPlaying
                      ? 'A música continua mesmo se você fechar o app.'
                      : 'A música para se você fechar o app dos recentes.',
                ),
                SettingSwitch(
                  value: app.gapless,
                  onChanged: app.setGapless,
                  title: 'Sem pausa entre músicas',
                  subtitle: 'Uma música emenda na outra, sem silêncio.',
                ),
                _CrossfadeTile(app: app),
                SettingAction(
                  title: 'Equalizador e volume',
                  subtitle: app.fx.eqEnabled
                      ? 'Equalizador ligado'
                      : 'Graves, agudos e reforço de volume',
                  onTap: () => openEqualizer(context),
                ),
                const SettingInfo(
                  'Botão do fone',
                  '1 toque pausa, 2 pulam, 3 voltam',
                ),
                SettingAction(
                  title: 'A música para com a tela apagada?',
                  subtitle: 'Libere o uso de bateria do RESONANCE.',
                  onTap: app.source.openBatterySettings,
                ),
              ]),
              SettingsGroup('Biblioteca', [
                SettingInfo('Pasta', musicDisplayPath),
                SettingInfo('Músicas', '${app.tracks.length}'),
                SettingInfo('Playlists', '${app.playlists.length}'),
                SettingAction(
                  title: 'Atualizar biblioteca',
                  subtitle: 'Última vez: ${_fmt(app.lastScan)}',
                  loading: app.status == LibraryStatus.loading,
                  onTap: app.status == LibraryStatus.loading
                      ? null
                      : () => app.scan(),
                ),
              ]),
              SettingsGroup('Permissões', [
                SettingInfo(
                  'Acesso às músicas',
                  app.permissionGranted ? 'Permitido' : 'Não permitido',
                ),
                if (!app.permissionGranted)
                  SettingAction(
                    title: 'Permitir acesso',
                    onTap: () => app.scan(requestPermission: true),
                  ),
                SettingAction(
                  title: 'Abrir ajustes do app',
                  onTap: app.source.openAppSettings,
                ),
              ]),
              const SettingsGroup('Sobre', [
                SettingInfo('Criado por', appCreator),
                SettingInfo('Versão', appVersion),
                SettingInfo('Privacidade', 'Funciona offline, sem anúncios'),
              ]),
            ],
          ),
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
    return SettingSlider(
      title: 'Transição suave',
      subtitle: 'Uma música se mistura com a próxima.',
      label: v == 0 ? 'Desligado' : '${v.round()} s',
      value: v,
      min: 0,
      max: 12,
      divisions: 12,
      onChanged: (x) => setState(() => _drag = x),
      onChangeEnd: (x) {
        setState(() => _drag = null);
        widget.app.setCrossfade(x.round());
      },
    );
  }
}
