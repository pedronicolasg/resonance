import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../tokens.dart';
import 'pressable.dart';

/// Campo de busca em pílula, com botão de limpar que aparece só com texto.
class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    required this.onChanged,
    this.hint = 'Buscar',
    this.controller,
    this.focusNode,
    this.autofocus = false,
  });

  final ValueChanged<String> onChanged;
  final String hint;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  late final TextEditingController _ctrl =
      widget.controller ?? TextEditingController();
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
    _ctrl.addListener(_onText);
  }

  void _onFocus() {
    if (_focus.hasFocus != _focused) setState(() => _focused = _focus.hasFocus);
  }

  void _onText() => setState(() {});

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _ctrl.removeListener(_onText);
    if (widget.focusNode == null) _focus.dispose();
    if (widget.controller == null) _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasText = _ctrl.text.isNotEmpty;
    return AnimatedContainer(
      duration: Motion.of(context, Motion.fast),
      height: 48,
      decoration: ShapeDecoration(
        color: Tone.s2,
        shape: StadiumBorder(
          side: BorderSide(
            color: _focused ? Tone.accent : Tone.line,
            width: _focused ? 1.5 : 1,
          ),
        ),
      ),
      child: Row(
        children: [
          const SizedBox(width: 16),
          Icon(
            Icons.search_rounded,
            size: 20,
            color: _focused ? Tone.text : Tone.textDim,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _ctrl,
              focusNode: _focus,
              autofocus: widget.autofocus,
              onChanged: widget.onChanged,
              textInputAction: TextInputAction.search,
              style: context.tt.bodyLarge,
              cursorColor: Tone.accent,
              decoration: InputDecoration(
                hintText: widget.hint,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isCollapsed: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          AnimatedSwitcher(
            duration: Motion.of(context, Motion.fast),
            child: hasText
                ? Padding(
                    key: const ValueKey('clear'),
                    padding: const EdgeInsets.only(right: 6),
                    child: Pressable(
                      semanticLabel: 'Limpar busca',
                      focusRadius: Rad.pill,
                      scale: 0.88,
                      onTap: () {
                        _ctrl.clear();
                        widget.onChanged('');
                      },
                      builder: (context, st) => Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: st.hovered
                              ? Tone.white(0.12)
                              : Tone.white(0.07),
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: Tone.text,
                        ),
                      ),
                    ),
                  )
                : const SizedBox(key: ValueKey('none'), width: 16),
          ),
        ],
      ),
    );
  }
}

/// Seletor de abas em pílula com marcador que desliza.
class SegmentedTabs extends StatelessWidget {
  const SegmentedTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.counts,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  /// Contagem opcional exibida ao lado do rótulo.
  final List<int?>? counts;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: ShapeDecoration(
        color: Tone.s2,
        shape: const StadiumBorder(side: BorderSide(color: Tone.line)),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth / labels.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: Motion.of(context, Motion.base),
                curve: Motion.out,
                left: w * selected,
                width: w,
                top: 0,
                bottom: 0,
                child: const DecoratedBox(
                  decoration: ShapeDecoration(
                    color: Tone.text,
                    shape: StadiumBorder(),
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    Expanded(
                      child: Pressable(
                        onTap: () => onChanged(i),
                        selected: i == selected,
                        semanticLabel: labels[i],
                        focusRadius: Rad.pill,
                        scale: 0.96,
                        builder: (context, st) => Center(
                          child: AnimatedDefaultTextStyle(
                            duration: Motion.of(context, Motion.fast),
                            style: Type.button.copyWith(
                              color: i == selected
                                  ? Tone.inverse
                                  : (st.hovered ? Tone.text : Tone.textDim),
                            ),
                            child: Text(
                              labels[i],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Filtro ligável em pílula (ex.: Favoritas).
class FilterPill extends StatelessWidget {
  const FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onChanged,
    this.icon,
    this.selectedIcon,
    this.iconOnly = false,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool> onChanged;

  /// Só o ícone (o rótulo vira dica e texto para leitores de tela).
  final bool iconOnly;
  final IconData? icon;
  final IconData? selectedIcon;

  @override
  Widget build(BuildContext context) {
    final pill = Pressable(
      onTap: () => onChanged(!selected),
      selected: selected,
      semanticLabel: label,
      focusRadius: Rad.pill,
      scale: 0.95,
      builder: (context, st) => AnimatedContainer(
        duration: Motion.of(context, Motion.fast),
        height: iconOnly ? 38 : 40,
        width: iconOnly ? 38 : null,
        alignment: iconOnly ? Alignment.center : null,
        padding: EdgeInsets.symmetric(horizontal: iconOnly ? 0 : 16),
        decoration: ShapeDecoration(
          color: selected
              ? Tone.accentSoft(0.16)
              : (st.hovered ? Tone.s3 : Tone.s2),
          shape: StadiumBorder(
            side: BorderSide(color: selected ? Tone.accent : Tone.line),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                selected ? (selectedIcon ?? icon) : icon,
                size: 18,
                color: selected ? Tone.accent : Tone.textDim,
              ),
              if (!iconOnly) const SizedBox(width: 8),
            ],
            if (!iconOnly)
              Text(
                label,
                style: Type.button.copyWith(
                  color: selected ? Tone.accent : Tone.text,
                  fontWeight: FontWeight.w500,
                ),
              ),
          ],
        ),
      ),
    );
    return iconOnly ? Tooltip(message: label, child: pill) : pill;
  }
}
