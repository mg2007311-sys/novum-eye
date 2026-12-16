import 'dart:math';

/// Identifiers are generated on the device, never guessed and never derived
/// from a user's name or email.
class IdGenerator {
  IdGenerator({Random? random}) : _random = random ?? Random.secure();

  final Random _random;
  static const String _alphabet = '0123456789abcdefghijklmnopqrstuvwxyz';

  /// A time-ordered identifier: milliseconds since the epoch, then randomness.
  /// Sortable, unique in practice, and free of personal data.
  String next() {
    final timestamp = DateTime.now().toUtc().millisecondsSinceEpoch.toRadixString(36);
    final buffer = StringBuffer(timestamp);
    buffer.write('-');
    for (var index = 0; index < 10; index++) {
      buffer.write(_alphabet[_random.nextInt(_alphabet.length)]);
    }
    return buffer.toString();
  }
}
