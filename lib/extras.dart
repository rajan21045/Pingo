import 'package:material_ui/material_ui.dart';

/// Disposes controllers only after the dialog has finished closing.
class Disposer extends StatefulWidget {
  const Disposer({super.key, required this.controllers, required this.child});
  final List<TextEditingController> controllers;
  final Widget child;
  @override
  State<Disposer> createState() => _DisposerState();
}

class _DisposerState extends State<Disposer> {
  @override
  void dispose() {
    for (final c in widget.controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
