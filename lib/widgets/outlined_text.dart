import 'package:flutter/material.dart';

/// Text with a thin solid rim behind every glyph.
///
/// Two identical texts are stacked: the lower one is only stroked with
/// [outlineColor], the upper one is filled normally. That gives a crisp
/// hairline outline, the same idea as the black rim on the search cards,
/// without the blur of a shadow.
class OutlinedText extends StatelessWidget {
  const OutlinedText(
    this.text, {
    super.key,
    required this.style,
    this.textAlign,
    this.outlineColor = Colors.black,
    this.strokeWidth = 3,
  });

  final String text;
  final TextStyle style;
  final TextAlign? textAlign;
  final Color outlineColor;
  final double strokeWidth;

  /// Same text style without its colour: a style can carry either a colour or
  /// a foreground paint, never both.
  TextStyle _strokeStyle() {
    return TextStyle(
      inherit: style.inherit,
      fontFamily: style.fontFamily,
      fontFamilyFallback: style.fontFamilyFallback,
      fontSize: style.fontSize,
      fontWeight: style.fontWeight,
      fontStyle: style.fontStyle,
      letterSpacing: style.letterSpacing,
      wordSpacing: style.wordSpacing,
      height: style.height,
      decoration: style.decoration,
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeJoin = StrokeJoin.round
        ..color = outlineColor,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: <Widget>[
        ExcludeSemantics(
          child: Text(text, textAlign: textAlign, style: _strokeStyle()),
        ),
        Text(text, textAlign: textAlign, style: style),
      ],
    );
  }
}
