import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';

import 'flutter_ui.dart';
import 'platform_style.dart';

/// Platform-styled text form field for use inside a [Form].
///
/// [validator] always receives the controller's current text. (The
/// package's Cupertino field only updates its form value on edits, so a
/// pre-filled controller would otherwise validate as empty.)
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    this.placeholder,
    this.validator,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.onChanged,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String label;
  final String? placeholder;
  final String? Function(String value)? validator;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<String>? autofillHints;
  final ValueChanged<String>? onChanged;
  final bool enabled;

  String? _validate(String? _) => validator?.call(controller.text);

  @override
  Widget build(BuildContext context) {
    final style = PlatformStyle.of(context);

    if (style.handledByPackage) {
      final field = AdaptiveTextFormField(
        controller: controller,
        placeholder: style.isCupertino ? (placeholder ?? label) : null,
        decoration: style.isCupertino
            ? null
            : InputDecoration(
                labelText: label,
                hintText: placeholder,
                border: const OutlineInputBorder(),
              ),
        validator: _validate,
        obscureText: obscureText,
        autocorrect: false,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        autofillHints: autofillHints,
        onChanged: onChanged,
        enabled: enabled,
      );
      return style.isCupertino
          ? CupertinoLabeled(label: label, child: field)
          : field;
    }

    if (style.isCupertino) {
      return CupertinoLabeled(
        label: label,
        child: CupertinoTextFormFieldRow(
          controller: controller,
          placeholder: placeholder ?? label,
          validator: _validate,
          obscureText: obscureText,
          autocorrect: false,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          autofillHints: autofillHints,
          onChanged: onChanged,
          enabled: enabled,
          padding: EdgeInsets.zero,
          decoration: BoxDecoration(
            border: Border.all(color: CupertinoColors.separator),
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      );
    }

    return TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        hintText: placeholder,
        border: const OutlineInputBorder(),
      ),
      validator: _validate,
      obscureText: obscureText,
      autocorrect: false,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      onChanged: onChanged,
      enabled: enabled,
    );
  }
}

/// Small secondary label above a Cupertino form control.
class CupertinoLabeled extends StatelessWidget {
  const CupertinoLabeled({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 4),
          child: Text(
            label,
            style: CupertinoTheme.of(context).textTheme.textStyle.copyWith(
              fontSize: 13,
              color: CupertinoColors.secondaryLabel.resolveFrom(context),
            ),
          ),
        ),
        child,
      ],
    );
  }
}
