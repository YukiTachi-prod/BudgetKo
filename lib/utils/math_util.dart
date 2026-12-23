import 'package:math_expressions/math_expressions.dart';

final GrammarParser _expressionParser = GrammarParser();

double parseAmount(String input) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) return 0.0;

  final direct = double.tryParse(trimmed);
  if (direct != null) return direct;

  try {
    final Expression exp = _expressionParser.parse(trimmed);
    return RealEvaluator().evaluate(exp).toDouble();
  } catch (_) {
    return 0.0;
  }
}
