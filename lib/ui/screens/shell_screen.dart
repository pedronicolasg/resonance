import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../widgets/mini_player.dart';
import 'library_screen.dart';
import 'playlists_screen.dart';
import 'settings_screen.dart';

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  int _tab = 0;

  static const _destinations = [
    (Icons.library_music_outlined, Icons.library_music_rounded, 'Músicas'),
    (Icons.queue_music_outlined, Icons.queue_music_rounded, 'Playlists'),
    (Icons.tune_rounded, Icons.tune_rounded, 'Ajustes'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    final pages = IndexedStack(
      index: _tab,
      children: const [LibraryScreen(), PlaylistsScreen(), SettingsScreen()],
    );
    // Tablet, dobrável aberto ou paisagem: navegação lateral em vez de barra inferior.
    final wide = MediaQuery.sizeOf(context).width >= 720;
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final d in _destinations)
                  NavigationRailDestination(
                    icon: Icon(d.$1),
                    selectedIcon: Icon(d.$2),
                    label: Text(d.$3),
                  ),
              ],
            ),
            VerticalDivider(width: 1, color: c.outline),
            Expanded(child: pages),
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MiniPlayer(),
            Divider(height: 1, color: c.outline),
          ],
        ),
      );
    }
    return Scaffold(
      body: pages,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MiniPlayer(),
          Divider(color: c.outline),
          NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              for (final d in _destinations)
                NavigationDestination(
                  icon: Icon(d.$1),
                  selectedIcon: Icon(d.$2),
                  label: d.$3,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
