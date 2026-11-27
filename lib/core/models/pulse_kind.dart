/// "Seni düşünüyorum" sinyalinin türü: kalp ya da hazır sinyaller.
/// `couples/{id}.lastThinkingOfYou.kind` alanına yazılır; sunucu bildirim
/// metnini buna göre seçer (`functions/lib/helpers.js` → PULSE_MESSAGE_KEYS).
enum PulseKind {
  heart('heart', '💗'),
  morning('morning', '☀️'),
  night('night', '🌙'),
  miss('miss', '🥺'),
  hug('hug', '🤗');

  const PulseKind(this.id, this.emoji);

  final String id;
  final String emoji;

  /// Hazır sinyaller (kalbin altında gösterilenler).
  static const quick = [morning, night, miss, hug];

  /// Çeviri anahtarı: `pulse_kind_<id>`.
  String get labelKey => 'pulse_kind_$id';

  static PulseKind fromId(Object? id) {
    for (final k in values) {
      if (k.id == id) return k;
    }
    return heart;
  }
}
