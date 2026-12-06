/// Shared sorting helpers for source sorting analysis.
class SortUtils {
  /// Space, the most common whitespace code unit.
  static const int _space = 0x20;

  /// Tab, the first of the contiguous ASCII control whitespace code units.
  static const int _tab = 0x09;

  /// Carriage return, the last of the contiguous ASCII control whitespace.
  static const int _carriageReturn = 0x0D;

  /// Code units below this are never whitespace beyond the ASCII ones.
  static const int _noBreakSpace = 0xA0;

  /// First of the contiguous Unicode spaces (en quad to hair space).
  static const int _enQuad = 0x2000;

  /// Last of the contiguous Unicode spaces (en quad to hair space).
  static const int _hairSpace = 0x200A;

  /// The other non-ASCII code units a regex `\s` matches.
  static const Set<int> _otherUnicodeWhitespace = {
    _noBreakSpace,
    0x1680,
    0x2028,
    0x2029,
    0x202F,
    0x205F,
    0x3000,
    0xFEFF,
  };

  /// Returns true when the normalized class bodies differ.
  ///
  /// Bodies are compared trimmed, with every whitespace run counted as one
  /// space: whitespace being what a regex `\s` matches.
  static bool bodiesDiffer(String sorted, String original) {
    final left = sorted.trim();
    final right = original.trim();
    var leftIndex = 0;
    var rightIndex = 0;
    while (leftIndex < left.length && rightIndex < right.length) {
      final leftUnit = left.codeUnitAt(leftIndex);
      final rightUnit = right.codeUnitAt(rightIndex);
      final leftIsSpace = _isWhitespace(leftUnit);
      if (leftIsSpace != _isWhitespace(rightUnit)) {
        return true;
      }
      if (leftIsSpace) {
        leftIndex = _skipWhitespace(left, leftIndex);
        rightIndex = _skipWhitespace(right, rightIndex);
        continue;
      }
      if (leftUnit != rightUnit) {
        return true;
      }
      leftIndex++;
      rightIndex++;
    }
    return leftIndex < left.length || rightIndex < right.length;
  }

  /// The index of the first non-whitespace code unit of [text] from [index].
  static int _skipWhitespace(String text, int index) {
    var next = index;
    while (next < text.length && _isWhitespace(text.codeUnitAt(next))) {
      next++;
    }
    return next;
  }

  /// Whether a regex `\s` matches [codeUnit].
  static bool _isWhitespace(int codeUnit) {
    if (codeUnit == _space ||
        (codeUnit >= _tab && codeUnit <= _carriageReturn)) {
      return true;
    }
    if (codeUnit < _noBreakSpace) {
      return false;
    }
    return (codeUnit >= _enQuad && codeUnit <= _hairSpace) ||
        _otherUnicodeWhitespace.contains(codeUnit);
  }
}
