import 'package:flutter/material.dart';

/// Time-of-day aware greeting shown at the top of the Home screen.
enum DayPart { morning, afternoon, evening, night }

/// A greeting bundle: the English salutation, its Sanskrit companion, and an
/// icon. Kept as a value type so the Home header can be rendered from a single
/// pure function and unit tested without a clock.
@immutable
class Greeting {
  const Greeting({
    required this.part,
    required this.english,
    required this.sanskrit,
    required this.icon,
  });

  final DayPart part;
  final String english;

  /// A traditional greeting appropriate to the hour, in Devanagari.
  final String sanskrit;
  final IconData icon;
}

abstract final class GreetingHelper {
  /// Returns the greeting for [now]. Pass a fixed [DateTime] in tests.
  static Greeting of(DateTime now) {
    final int hour = now.hour;

    if (hour >= 4 && hour < 12) {
      return const Greeting(
        part: DayPart.morning,
        english: 'Good Morning',
        sanskrit: 'सुप्रभातम्',
        icon: Icons.wb_twilight_rounded,
      );
    }
    if (hour >= 12 && hour < 17) {
      return const Greeting(
        part: DayPart.afternoon,
        english: 'Good Afternoon',
        sanskrit: 'शुभ मध्याह्नम्',
        icon: Icons.light_mode_rounded,
      );
    }
    if (hour >= 17 && hour < 21) {
      return const Greeting(
        part: DayPart.evening,
        english: 'Good Evening',
        sanskrit: 'शुभ सायंकालम्',
        icon: Icons.wb_twilight_rounded,
      );
    }
    return const Greeting(
      part: DayPart.night,
      english: 'Good Night',
      sanskrit: 'शुभ रात्रि',
      icon: Icons.nightlight_round,
    );
  }
}
