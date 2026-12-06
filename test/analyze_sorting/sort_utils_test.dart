import 'dart:math';

import 'package:fcheck/src/analyzers/sorted/sort_utils.dart';
import 'package:test/test.dart';

/// Reference copy of the regex-based comparison [SortUtils.bodiesDiffer]
/// replaced: both must agree on every input.
bool _referenceBodiesDiffer(String sorted, String original) {
  final whitespace = RegExp(r'\s+');
  return sorted.trim().replaceAll(whitespace, ' ') !=
      original.trim().replaceAll(whitespace, ' ');
}

void main() {
  group('SortUtils.bodiesDiffer', () {
    test('ignores whitespace amount but not its presence', () {
      expect(SortUtils.bodiesDiffer('a  b\n\tc', ' a b c '), isFalse);
      expect(SortUtils.bodiesDiffer('ab', 'a b'), isTrue);
      expect(SortUtils.bodiesDiffer('a b', 'a b c'), isTrue);
      expect(SortUtils.bodiesDiffer('', '  \n '), isFalse);
    });

    test('matches the regex reference on every code unit in the Basic Multilingual Plane', () {
      const lastCodeUnit = 0xFFFF;
      for (var codeUnit = 0; codeUnit <= lastCodeUnit; codeUnit++) {
        final char = String.fromCharCode(codeUnit);
        for (final (sorted, original) in [
          ('a${char}b', 'a b'),
          ('a${char}b', 'ab'),
          ('${char}a', 'a'),
          ('a$char', 'a'),
          ('a $char b', 'a b'),
        ]) {
          expect(
            SortUtils.bodiesDiffer(sorted, original),
            _referenceBodiesDiffer(sorted, original),
            reason: 'U+${codeUnit.toRadixString(16)} in "$sorted"',
          );
        }
      }
    });

    test('matches the regex reference on seeded fuzz pairs', () {
      const seed = 7;
      const pairCount = 20000;
      const maxLength = 12;
      const alphabet = [
        'a',
        'b',
        ' ',
        '\t',
        '\n',
        '\r',
        '\v',
        '\f',
        '\u0085',
        ' ',
        ' ',
        ' ',
        ' ',
        '​',
        ' ',
        ' ',
        ' ',
        ' ',
        '　',
        '﻿',
        '{',
        '}',
      ];
      final random = Random(seed);
      String randomText() => List.generate(
        random.nextInt(maxLength),
        (_) => alphabet[random.nextInt(alphabet.length)],
      ).join();
      for (var i = 0; i < pairCount; i++) {
        final sorted = randomText();
        final original = randomText();
        expect(
          SortUtils.bodiesDiffer(sorted, original),
          _referenceBodiesDiffer(sorted, original),
          reason: '${sorted.codeUnits} vs ${original.codeUnits}',
        );
      }
    });
  });
}
