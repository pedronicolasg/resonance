import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';

/// Barra superior das telas de detalhe: voltar à esquerda, ações à direita.
PreferredSizeWidget detailBar(
  BuildContext context, {
  List<Widget> actions = const [],
  String? title,
}) {
  return AppBar(
    automaticallyImplyLeading: false,
    leadingWidth: 64,
    toolbarHeight: 60,
    leading: Center(
      child: IconAction(
        icon: Icons.arrow_back_rounded,
        tooltip: 'Voltar',
        color: Tone.text,
        filled: true,
        onPressed: () => Navigator.of(context).maybePop(),
      ),
    ),
    title: title == null
        ? null
        : Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
    actions: [
      ...actions,
      const SizedBox(width: Sp.x2),
    ],
  );
}
