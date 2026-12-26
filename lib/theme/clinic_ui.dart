import 'package:material_ui/material_ui.dart' as ui;

import 'clinic_preferences.dart';
import 'clinic_translations.dart';
import 'clinic_palette.dart';

export 'package:material_ui/material_ui.dart' hide Text, InputDecoration;
export 'clinic_preferences.dart';

/// Translates interface labels at display time, leaving stored values intact.
class Text extends ui.Text {
  const Text(
    super.data, {
    super.key,
    super.style,
    super.strutStyle,
    super.textAlign,
    super.textDirection,
    super.locale,
    super.softWrap,
    super.overflow,
    super.textScaler,
    super.maxLines,
    super.semanticsLabel,
    super.semanticsIdentifier,
    super.textWidthBasis,
    super.textHeightBehavior,
    super.hyphens,
    super.selectionColor,
  });

  const Text.rich(
    super.textSpan, {
    super.key,
    super.style,
    super.strutStyle,
    super.textAlign,
    super.textDirection,
    super.locale,
    super.softWrap,
    super.overflow,
    super.textScaler,
    super.maxLines,
    super.semanticsLabel,
    super.semanticsIdentifier,
    super.textWidthBasis,
    super.textHeightBehavior,
    super.hyphens,
    super.selectionColor,
  }) : super.rich();

  @override
  ui.Widget build(ui.BuildContext context) {
    ui.Localizations.localeOf(context);
    if (data == null) return super.build(context);
    var effectiveStyle = style;
    if (ClinicPreferences.dark && style?.color != null) {
      final color = style!.color;
      if ([
        ink,
        navy,
        ui.Colors.black,
        ui.Colors.black54,
        ui.Colors.black87,
      ].contains(color)) {
        effectiveStyle = style!.copyWith(color: ClinicPreferences.foreground);
      } else if (color == teal) {
        effectiveStyle = style!.copyWith(color: ClinicPreferences.accent);
      }
    }
    final displayed = ClinicPreferences.english
        ? clinicTranslate(data!)
        : data!;
    if (displayed == data && effectiveStyle == style)
      return super.build(context);
    return ui.Text(
      displayed,
      style: effectiveStyle,
      strutStyle: strutStyle,
      textAlign: textAlign,
      textDirection: textDirection,
      locale: locale,
      softWrap: softWrap,
      overflow: overflow,
      textScaler: textScaler,
      maxLines: maxLines,
      semanticsLabel: semanticsLabel,
      semanticsIdentifier: semanticsIdentifier,
      textWidthBasis: textWidthBasis,
      textHeightBehavior: textHeightBehavior,
      hyphens: hyphens,
      selectionColor: selectionColor,
    );
  }
}

class InputDecoration extends ui.InputDecoration {
  const InputDecoration({
    super.icon,
    super.iconColor,
    super.label,
    super.labelText,
    super.labelStyle,
    super.floatingLabelStyle,
    super.helper,
    super.helperText,
    super.helperStyle,
    super.helperMaxLines,
    super.hintText,
    super.hint,
    super.hintStyle,
    super.hintTextDirection,
    super.hintMaxLines,
    super.hintFadeDuration,
    super.maintainHintSize,
    super.maintainLabelSize,
    super.error,
    super.errorText,
    super.errorStyle,
    super.errorMaxLines,
    super.floatingLabelBehavior,
    super.floatingLabelAlignment,
    super.isCollapsed,
    super.isDense,
    super.contentPadding,
    super.prefixIcon,
    super.prefixIconConstraints,
    super.prefix,
    super.prefixText,
    super.prefixStyle,
    super.prefixIconColor,
    super.suffixIcon,
    super.suffix,
    super.suffixText,
    super.suffixStyle,
    super.suffixIconColor,
    super.suffixIconConstraints,
    super.counter,
    super.counterText,
    super.counterStyle,
    super.filled,
    super.fillColor,
    super.focusColor,
    super.hoverColor,
    super.errorBorder,
    super.focusedBorder,
    super.focusedErrorBorder,
    super.disabledBorder,
    super.enabledBorder,
    super.border,
    super.enabled,
    super.semanticCounterText,
    super.alignLabelWithHint,
    super.constraints,
    super.visualDensity,
  });

  @override
  ui.InputDecoration applyDefaults(Object theme) {
    final result = super.applyDefaults(theme);
    String? translated(String? value) =>
        value == null || !ClinicPreferences.english
        ? value
        : clinicTranslate(value);
    return result.copyWith(
      labelText: translated(result.labelText),
      hintText: translated(result.hintText),
      helperText: translated(result.helperText),
      errorText: translated(result.errorText),
      fillColor:
          ClinicPreferences.dark &&
              (result.fillColor == ui.Colors.white || result.fillColor == cream)
          ? ClinicPreferences.surface
          : result.fillColor,
    );
  }
}
