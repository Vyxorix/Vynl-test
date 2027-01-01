/// Strictly in-memory local ring buffer for manual bug-report diagnostics.
/// Never transmitted over any network and never persisted with user secrets.
abstract final class VynlLocalLog {
  static const int _maxEntries = 100;
  static final List<String> _entries = <String>[];

  static List<String> get entries => List<String>.unmodifiable(_entries);

  static void record(String category, String message) {
    final ts = DateTime.now().toIso8601String();
    _entries.add('[$ts] [$category] $message');
    if (_entries.length > _maxEntries) {
      _entries.removeAt(0);
    }
  }

  static void clear() => _entries.clear();

  static String formatAll() => _entries.join('\n');
}
