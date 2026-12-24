import 'city.dart';

/// The step the new-player guide is waiting on, and what its arrow should point at.
class GuideStep {
  const GuideStep._(this.key, this.hint, this.ready);

  /// Null when the guide is finished, skipped or not sent by the server.
  static GuideStep? of(City? city) {
    final tutorial = city?.tutorial;
    if (tutorial == null || tutorial['active'] != true) return null;
    final step = tutorial['current_step'];
    if (step is! Map) return null;
    return GuideStep._(
      '${step['key']}',
      '${step['target_hint']}',
      step['ready'] == true,
    );
  }

  /// True while the player still has to do the step that lives at [hint].
  static bool waitsAt(City? city, String hint) {
    final step = of(city);
    return step != null && !step.ready && step.hint == hint;
  }

  final String key;

  /// Place named by the server: a building, `army`, `heroes`, `research`, `map`, `mail`, `tasks`.
  final String hint;

  /// Done and waiting to be claimed.
  final bool ready;

  /// The building to mark on the city view, if this step happens at one.
  String? get building => ready
      ? null
      : switch (hint) {
          'palace' || 'warehouse' || 'hero_hall' || 'hospital' => hint,
          'research' => 'house_of_wisdom',
          _ => null,
        };
}
