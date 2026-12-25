import 'package:material_ui/material_ui.dart';

/// A [Text] in which abbreviations like "F/K" and "PD/DD" do not break at the
/// slash. Tests find it, and screen readers read it, as it was written.
class WholeText extends StatelessWidget {
  const WholeText(this.text, {super.key, this.style, this.textAlign});

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  static final _slash = RegExp(r'(?<=\p{Lu})/(?=\p{Lu})', unicode: true);

  /// The same as a part of a longer text. A word joiner forbids the break.
  static TextSpan span(String text) => TextSpan(
      text: text.replaceAll(_slash, '/\u2060'), semanticsLabel: text);

  @override
  Widget build(BuildContext context) =>
      Text.rich(span(text), style: style, textAlign: textAlign);
}
