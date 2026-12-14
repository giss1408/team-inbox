import 'package:material_ui/material_ui.dart';

/// A password or code: never suggested, corrected or remembered by the keyboard.
class SecretField extends StatelessWidget {
  const SecretField({super.key, required this.controller, required this.label, this.digits = false, this.autofocus = false});

  final TextEditingController controller;
  final String label;
  final bool digits;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        autofocus: autofocus,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: digits ? TextInputType.number : TextInputType.visiblePassword,
        decoration: InputDecoration(labelText: label),
      );
}
