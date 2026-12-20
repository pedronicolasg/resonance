import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';

/// Grupo de ajustes: legenda em caixa alta e um painel com linhas separadas.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup(this.title, this.children, {super.key});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Sp.x6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: Sp.x1, bottom: Sp.x2),
            child: Eyebrow(title),
          ),
          Panel(
            padding: EdgeInsets.zero,
            clip: true,
            child: Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const Divider(indent: Sp.x4),
                  children[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Linha base de ajuste: título, descrição e um controle à direita.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.semanticValue,
  });
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final String? semanticValue;

  @override
  Widget build(BuildContext context) {
    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Sp.x4, vertical: Sp.x3),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Type.title.copyWith(fontWeight: FontWeight.w500),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: Type.small),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: Sp.x3), trailing!],
          ],
        ),
      ),
    );
    if (onTap == null) return body;
    return Pressable(
      onTap: onTap,
      scale: 1,
      semanticLabel: title,
      builder: (context, st) => AnimatedContainer(
        duration: Motion.of(context, Motion.fast),
        color: st.hovered ? Tone.white(0.04) : Colors.transparent,
        child: body,
      ),
    );
  }
}

class SettingSwitch extends StatelessWidget {
  const SettingSwitch({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: value,
    child: SettingRow(
      title: title,
      subtitle: subtitle,
      onTap: () => onChanged(!value),
      trailing: IgnorePointer(
        child: ExcludeSemantics(
          child: Switch(value: value, onChanged: (_) {}),
        ),
      ),
    ),
  );
}

class SettingInfo extends StatelessWidget {
  const SettingInfo(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Type.title.copyWith(fontWeight: FontWeight.w500);
    final valueStyle = Type.body.copyWith(color: Tone.textDim);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Sp.x4, vertical: Sp.x4),
      // Valores longos descem para baixo do rótulo em vez de quebrar em colunas.
      child: value.length > 22
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: labelStyle),
                const SizedBox(height: 2),
                Text(value, style: valueStyle),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: labelStyle),
                const SizedBox(width: Sp.x4),
                Expanded(
                  child: Text(
                    value,
                    textAlign: TextAlign.end,
                    style: valueStyle,
                  ),
                ),
              ],
            ),
    );
  }
}

class SettingAction extends StatelessWidget {
  const SettingAction({
    super.key,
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
  Widget build(BuildContext context) => SettingRow(
    title: title,
    subtitle: subtitle,
    onTap: onTap,
    trailing: loading
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.chevron_right_rounded, color: Tone.textMute),
  );
}

/// Linha com controle deslizante (transição suave, velocidade…).
class SettingSlider extends StatelessWidget {
  const SettingSlider({
    super.key,
    required this.title,
    required this.subtitle,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
    this.onChangeEnd,
  });
  final String title, subtitle, label;
  final double value, min, max;
  final int divisions;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x3, Sp.x4, Sp.x1),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: Type.title.copyWith(fontWeight: FontWeight.w500),
              ),
            ),
            Text(
              label,
              style: Type.mono.copyWith(color: Tone.accent, fontSize: 13),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(subtitle, style: Type.small),
        Slider(
          min: min,
          max: max,
          divisions: divisions,
          value: value,
          label: label,
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
        ),
      ],
    ),
  );
}
