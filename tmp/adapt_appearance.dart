import 'dart:io';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

class AppearanceEdits extends RecursiveAstVisitor<void> {
  final Map<int, (int, String)> edits = {};
  void removeConst(AstNode node) {
    for (AstNode? p = node; p != null; p = p.parent) {
      final token = switch (p) {
        InstanceCreationExpression() => p.keyword,
        ListLiteral() => p.constKeyword,
        SetOrMapLiteral() => p.constKeyword,
        _ => null,
      };
      if (token?.lexeme == 'const') edits[token!.offset] = (5, '');
    }
  }

  @override
  void visitNamedArgument(NamedArgument node) {
    final value = node.argumentExpression.toSource();
    final name = node.name.lexeme;
    final parent = node.parent?.parent;
    final type = switch (parent) {
      InstanceCreationExpression() => parent.constructorName.type.name.lexeme,
      MethodInvocation() => parent.methodName.name,
      _ => '',
    };
    String? replacement;
    if (['BoxDecoration', 'Container', 'Card', 'Material'].contains(type) &&
        name == 'color' && value == 'Colors.white') {
      replacement = 'ClinicPreferences.surface';
    } else if (name == 'backgroundColor' && value == 'cream') {
      replacement = 'ClinicPreferences.background';
    } else if (['color', 'backgroundColor', 'tileColor', 'fillColor', 'selectedColor'].contains(name) && value == 'mint') {
      replacement = 'ClinicPreferences.tint';
    } else if (name == 'color' && value == 'cream') {
      replacement = 'ClinicPreferences.background';
    } else if (name == 'color' && value == 'Colors.black54') {
      replacement = 'ClinicPreferences.muted';
    } else if (name == 'color' && value == 'navy' && type == 'TextStyle') {
      replacement = 'ClinicPreferences.foreground';
    } else if (name == 'color' && value == 'ink' && type == 'TextStyle') {
      replacement = 'ClinicPreferences.foreground';
    } else if (name == 'color' && value == 'teal' && ['TextStyle', 'Icon'].contains(type)) {
      replacement = 'ClinicPreferences.accent';
    } else if (name == 'fillColor' && value == 'Colors.white') {
      replacement = 'ClinicPreferences.surface';
    }
    if (replacement != null) {
      edits[node.argumentExpression.offset] = (node.argumentExpression.length, replacement);
      removeConst(node);
    }
    super.visitNamedArgument(node);
  }
}

void main() {
  for (final file in Directory('lib/features').listSync(recursive: true).whereType<File>()) {
    if (!file.path.endsWith('.dart')) continue;
    var source = file.readAsStringSync();
    if (!source.contains('theme/clinic_ui.dart')) continue;
    final visitor = AppearanceEdits();
    parseString(content: source, throwIfDiagnostics: false).unit.accept(visitor);
    final offsets = visitor.edits.keys.toList()..sort((a, b) => b.compareTo(a));
    for (final offset in offsets) {
      final (length, replacement) = visitor.edits[offset]!;
      source = source.replaceRange(offset, offset + length, replacement);
    }
    if (offsets.isNotEmpty) file.writeAsStringSync(source);
  }
}
