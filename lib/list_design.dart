import 'package:flutter/material.dart';

/// Shared color tokens for data-list screens.
///
/// Revenue and receivables established the visual pattern: a quiet neutral
/// canvas, white surface cards, subtle separators, and a restrained blue
/// accent. Keeping the tokens in one place prevents individual list pages from
/// slowly drifting to different greys and card colors.
@immutable
class ListDesign extends ThemeExtension<ListDesign> {
  const ListDesign({
    required this.background,
    required this.card,
    required this.cardBorder,
    required this.mutedText,
    required this.accentWash,
  });

  final Color background;
  final Color card;
  final Color cardBorder;
  final Color mutedText;
  final Color accentWash;

  static const light = ListDesign(
    background: Color(0xFFF5F5F5),
    card: Colors.white,
    cardBorder: Color(0xFFE4E7EB),
    mutedText: Color(0xFF667085),
    accentWash: Color(0xFFEAF2F8),
  );

  static const dark = ListDesign(
    background: Color(0xFF121212),
    card: Color(0xFF1E1E1E),
    cardBorder: Color(0xFF343434),
    mutedText: Color(0xFFB7BCC5),
    accentWash: Color(0xFF18354A),
  );

  static ListDesign of(BuildContext context) =>
      Theme.of(context).extension<ListDesign>()!;

  @override
  ListDesign copyWith({
    Color? background,
    Color? card,
    Color? cardBorder,
    Color? mutedText,
    Color? accentWash,
  }) {
    return ListDesign(
      background: background ?? this.background,
      card: card ?? this.card,
      cardBorder: cardBorder ?? this.cardBorder,
      mutedText: mutedText ?? this.mutedText,
      accentWash: accentWash ?? this.accentWash,
    );
  }

  @override
  ListDesign lerp(covariant ListDesign? other, double t) {
    if (other == null) return this;
    return ListDesign(
      background: Color.lerp(background, other.background, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      mutedText: Color.lerp(mutedText, other.mutedText, t)!,
      accentWash: Color.lerp(accentWash, other.accentWash, t)!,
    );
  }
}
