/// Compares two names in the order of the Turkish alphabet, without regard to
/// case. By code units `Ç` would come after `Z`.
library;

/// With the foreign letters q, w and x where they are usually put.
const _letters = 'aâbcçdefgğhıiîjklmnoöpqrsştuûüvwxyz';

int compareTurkish(String a, String b) {
  final (x, y) = (_lower(a), _lower(b));
  for (var i = 0; i < x.length && i < y.length; i++) {
    final order = _rank(x, i).compareTo(_rank(y, i));
    if (order != 0) return order;
  }
  return x.length.compareTo(y.length);
}

String _lower(String s) =>
    s.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();

/// Spaces, digits and signs come before the letters.
int _rank(String s, int i) {
  final letter = _letters.indexOf(s[i]);
  return letter < 0 ? s.codeUnitAt(i) - 0x10000 : letter;
}
