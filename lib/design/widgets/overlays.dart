import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../tokens.dart';
import 'buttons.dart';
import 'pressable.dart';

/// Painel de opções: folha na base no celular e no tablet; caixa centralizada
/// no computador, onde uma folha colada na base ficaria longe do mouse.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
}) {
  final size = MediaQuery.sizeOf(context);
  if (size.width >= 900) {
    return showDialog<T>(
      context: context,
      builder: (dialog) => Dialog(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 480,
            maxHeight: size.height * 0.8,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: builder(dialog),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: builder,
  );
}

/// Linha de ação de menus e folhas: ícone, rótulo e, opcionalmente, detalhe.
class ActionTile extends StatelessWidget {
  const ActionTile({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.subtitle,
    this.trailing,
    this.selected = false,
  });

  final String label;
  final String? subtitle;
  final IconData? icon;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Sp.x2),
      child: Pressable(
        onTap: onTap,
        selected: selected,
        semanticLabel: label,
        scale: 0.985,
        builder: (context, st) => AnimatedContainer(
          duration: Motion.fast,
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: Sp.x3, vertical: 8),
          decoration: ShapeDecoration(
            color: st.hovered ? Tone.white(0.06) : Colors.transparent,
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(Rad.md),
            ),
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 22, color: selected ? Tone.accent : Tone.text),
                const SizedBox(width: Sp.x4),
              ],
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Type.title.copyWith(
                        fontWeight: FontWeight.w500,
                        color: selected ? Tone.accent : Tone.text,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Type.small,
                      ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// Título de folhas e diálogos.
class SheetTitle extends StatelessWidget {
  const SheetTitle(this.title, {super.key, this.trailing, this.subtitle});
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Sp.x6, Sp.x1, Sp.x6, Sp.x3),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Type.h3),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: Type.small),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Item de menu com ícone, para `PopupMenuButton` e `showMenu`.
PopupMenuItem<T> menuItem<T>(T value, String label, IconData icon) =>
    PopupMenuItem<T>(
      value: value,
      height: 44,
      child: Row(
        children: [
          Icon(icon, size: 20, color: Tone.textDim),
          const SizedBox(width: 12),
          Flexible(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );

/// Confirmação com ação principal e cancelar. Retorna true se confirmado.
Future<bool> showConfirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actions: [
        AppButton(
          label: 'Cancelar',
          style: AppButtonStyle.ghost,
          compact: true,
          onPressed: () => Navigator.of(d).pop(false),
        ),
        AppButton(
          label: action,
          compact: true,
          onPressed: () => Navigator.of(d).pop(true),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Pede um nome (criar/renomear). Null se cancelado.
Future<String?> showNamePrompt(
  BuildContext context, {
  required String title,
  required String action,
  String initial = '',
}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        maxLength: 60,
        decoration: const InputDecoration(labelText: 'Nome'),
        onSubmitted: (v) =>
            Navigator.of(dialog).pop(v.trim().isEmpty ? null : v.trim()),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actions: [
        AppButton(
          label: 'Cancelar',
          style: AppButtonStyle.ghost,
          compact: true,
          onPressed: () => Navigator.of(dialog).pop(),
        ),
        AppButton(
          label: action,
          compact: true,
          onPressed: () {
            final v = ctrl.text.trim();
            Navigator.of(dialog).pop(v.isEmpty ? null : v);
          },
        ),
      ],
    ),
  );
}

/// Aviso curto na base da tela.
void showMessage(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}
