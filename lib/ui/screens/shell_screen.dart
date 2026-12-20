import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart' show SystemNavigator;
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../shell/nav_widgets.dart';
import '../shell/shell_nav.dart';
import '../widgets/mini_player.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'playlists_screen.dart';
import 'settings_screen.dart';

/// Estrutura global do celular e do tablet: as telas ficam num navegador
/// interno, e o player compacto e a navegação principal ficam fora dele, por
/// isso continuam visíveis em qualquer tela, inclusive álbuns, playlists e fila.
class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  final _navKey = GlobalKey<NavigatorState>(debugLabel: 'shell');
  final _libraryView = ValueNotifier<int>(0);
  final _tabNotifier = ValueNotifier<int>(0);
  int _tab = 0;

  static const _destinations = [
    NavDest(Icons.home_outlined, Icons.home_rounded, 'Início'),
    NavDest(
      Icons.library_music_outlined,
      Icons.library_music_rounded,
      'Biblioteca',
    ),
    NavDest(Icons.queue_music_outlined, Icons.queue_music_rounded, 'Playlists'),
    NavDest(Icons.settings_outlined, Icons.settings_rounded, 'Ajustes'),
  ];

  @override
  void initState() {
    super.initState();
    ShellNav.attach(_navKey);
  }

  @override
  void dispose() {
    ShellNav.detach(_navKey);
    _libraryView.dispose();
    _tabNotifier.dispose();
    super.dispose();
  }

  void _select(int i) {
    // Trocar de aba (ou tocar na ativa) volta ao topo da navegação interna.
    _navKey.currentState?.popUntil((r) => r.isFirst);
    if (i != _tab) {
      _tabNotifier.value = i;
      setState(() => _tab = i);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = Screen.of(context) != Screen.compact;
    final content = HeroControllerScope(
      controller: MaterialApp.createMaterialHeroController(),
      child: Navigator(
        key: _navKey,
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => _Tabs(
            index: _tabNotifier,
            libraryView: _libraryView,
            onOpenLibrary: (v) {
              _libraryView.value = v;
              _select(1);
            },
          ),
        ),
      ),
    );
    // O voltar do sistema é do navegador interno primeiro (fecha detalhes e a
    // seleção de músicas); depois volta ao Início e só então sai do app.
    final navigator = NavigatorPopHandler(
      onPopWithResult: (_) async {
        final handled = await _navKey.currentState?.maybePop() ?? false;
        if (handled || !mounted) return;
        if (_tab != 0) {
          _select(0);
        } else {
          await SystemNavigator.pop();
        }
      },
      child: content,
    );

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            AppNavRail(
              destinations: _destinations,
              selected: _tab,
              onSelected: _select,
            ),
            Expanded(
              child: Column(
                children: [
                  Expanded(child: navigator),
                  SafeArea(
                    top: false,
                    left: false,
                    child: const MiniPlayer(wide: true),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      body: Column(
        children: [
          Expanded(child: navigator),
          const MiniPlayer(),
          AppNavBar(
            destinations: _destinations,
            selected: _tab,
            onSelected: _select,
          ),
        ],
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.index,
    required this.libraryView,
    required this.onOpenLibrary,
  });
  final ValueListenable<int> index;
  final ValueNotifier<int> libraryView;
  final ValueChanged<int> onOpenLibrary;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ValueListenableBuilder<int>(
        valueListenable: index,
        builder: (context, i, _) => IndexedStack(
          index: i,
          children: [
            HomeScreen(onOpenLibrary: onOpenLibrary),
            LibraryScreen(view: libraryView),
            const PlaylistsScreen(),
            const SettingsScreen(),
          ],
        ),
      ),
    );
  }
}
