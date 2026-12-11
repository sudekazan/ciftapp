import 'package:flutter/material.dart';

/// A dialog's actions in one row that never stacks.
///
/// AlertDialog puts its buttons under each other when they don't fit in a
/// row (a long label such as "Sil ve temiz başla", or larger system text),
/// which left "Vazgeç" sitting above the main button. Here the short buttons
/// keep their width and the last (main) button takes the rest, wrapping its
/// label if it has to. A single button is returned unchanged.
List<Widget> dialogActions(List<Widget> buttons) =>
    buttons.length < 2 ? buttons : [DialogActionRow(buttons: buttons)];

class DialogActionRow extends StatelessWidget {
  const DialogActionRow({super.key, required this.buttons});

  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        for (var i = 0; i < buttons.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          if (i == buttons.length - 1) Flexible(child: buttons[i]) else buttons[i],
        ],
      ],
    );
  }
}
