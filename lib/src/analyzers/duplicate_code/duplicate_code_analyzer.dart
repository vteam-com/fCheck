import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fcheck/src/analyzers/duplicate_code/duplicate_code_file_data.dart';
import 'package:fcheck/src/analyzers/duplicate_code/duplicate_code_file_snippet.dart';
import 'package:fcheck/src/analyzers/duplicate_code/duplicate_code_issue.dart';

/// Analyzer for duplicate code across normalized executable snippets.
///
/// This standalone analyzer defaults to a 0.90 similarity threshold. The CLI
/// path (`AnalyzeFolder`) normally supplies a threshold from `.fcheck`
/// configuration (default 0.90).
class DuplicateCodeAnalyzer {
  /// Default similarity threshold when this analyzer is instantiated directly.
  static const double defaultSimilarityThreshold = 0.90;
  static const int _minimumSnippetsToCompare = 2;

  /// Creates a duplicate-code analyzer.
  DuplicateCodeAnalyzer({
    this.similarityThreshold = defaultSimilarityThreshold,
  });

  /// Minimum required similarity ratio (0.0 to 1.0).
  final double similarityThreshold;

  /// Returns duplicate-code issues for snippets at or above the threshold.
  List<DuplicateCodeIssue> analyze(List<DuplicateCodeFileData> fileData) {
    if (fileData.isEmpty) {
      return <DuplicateCodeIssue>[];
    }

    final snippets = <DuplicateCodeSnippet>[];
    for (final data in fileData) {
      snippets.addAll(data.snippets);
    }

    if (snippets.length < _minimumSnippetsToCompare) {
      return <DuplicateCodeIssue>[];
    }

    snippets.sort((left, right) {
      final pathCompare = left.filePath.compareTo(right.filePath);
      if (pathCompare != 0) {
        return pathCompare;
      }
      final lineCompare = left.lineNumber.compareTo(right.lineNumber);
      if (lineCompare != 0) {
        return lineCompare;
      }
      return left.symbol.compareTo(right.symbol);
    });

    final issues = <DuplicateCodeIssue>[];

    // Tokens become small integers once, so the many pair comparisons below
    // compare integers instead of strings.
    final vocabulary = <String, int>{};
    final encodedTokens = <Int32List>[
      for (final snippet in snippets)
        Int32List.fromList([
          for (final token in snippet.normalizedTokens)
            vocabulary.putIfAbsent(token, () => vocabulary.length),
        ]),
    ];
    final tokenCounts = Int32List(vocabulary.length);

    // Only snippets with the same parameter signature are compared, so each
    // signature bucket is matched on its own instead of every pair overall.
    final buckets = <String, List<int>>{};
    for (var index = 0; index < snippets.length; index++) {
      buckets
          .putIfAbsent(snippets[index].parameterSignature, () => <int>[])
          .add(index);
    }

    for (final bucket in buckets.values) {
      if (bucket.length < _minimumSnippetsToCompare) {
        continue;
      }
      // Ordered by token count, the min/max ratio only shrinks as the window
      // grows, so the first ratio miss ends the scan for that snippet.
      bucket.sort((left, right) {
        final countCompare = snippets[left].tokenCount.compareTo(
          snippets[right].tokenCount,
        );
        return countCompare != 0 ? countCompare : left.compareTo(right);
      });
      for (var i = 0; i < bucket.length; i++) {
        final smaller = snippets[bucket[i]];
        for (var j = i + 1; j < bucket.length; j++) {
          final larger = snippets[bucket[j]];
          if (larger.tokenCount == 0) {
            continue;
          }
          if (smaller.tokenCount / larger.tokenCount < similarityThreshold) {
            break;
          }
          final similarity = _calculateSimilarity(
            encodedTokens[bucket[i]],
            encodedTokens[bucket[j]],
            tokenCounts,
          );
          if (similarity < similarityThreshold) {
            continue;
          }
          // Report each pair in the global snippet order.
          final inOrder = bucket[i] < bucket[j];
          issues.add(
            _issueFor(
              inOrder ? smaller : larger,
              inOrder ? larger : smaller,
              similarity,
            ),
          );
        }
      }
    }

    issues.sort(_compareIssues);

    return issues;
  }

  /// The issue reporting [first] and [second] as [similarity] alike.
  DuplicateCodeIssue _issueFor(
    DuplicateCodeSnippet first,
    DuplicateCodeSnippet second,
    double similarity,
  ) {
    return DuplicateCodeIssue(
      firstFilePath: first.filePath,
      firstLineNumber: first.lineNumber,
      firstSymbol: first.symbol,
      secondFilePath: second.filePath,
      secondLineNumber: second.lineNumber,
      secondSymbol: second.symbol,
      similarity: similarity,
      lineCount: math.min(first.nonEmptyLineCount, second.nonEmptyLineCount),
    );
  }

  /// Orders issues by descending similarity and line count, then by paths,
  /// lines and symbols.
  static int _compareIssues(DuplicateCodeIssue left, DuplicateCodeIssue right) {
    final similarityCompare = right.similarity.compareTo(left.similarity);
    if (similarityCompare != 0) {
      return similarityCompare;
    }

    final lineCountCompare = right.lineCount.compareTo(left.lineCount);
    if (lineCountCompare != 0) {
      return lineCountCompare;
    }

    final firstPathCompare = left.firstFilePath.compareTo(right.firstFilePath);
    if (firstPathCompare != 0) {
      return firstPathCompare;
    }

    final secondPathCompare = left.secondFilePath.compareTo(
      right.secondFilePath,
    );
    if (secondPathCompare != 0) {
      return secondPathCompare;
    }

    final firstLineCompare = left.firstLineNumber.compareTo(
      right.firstLineNumber,
    );
    if (firstLineCompare != 0) {
      return firstLineCompare;
    }

    final secondLineCompare = left.secondLineNumber.compareTo(
      right.secondLineNumber,
    );
    if (secondLineCompare != 0) {
      return secondLineCompare;
    }

    final firstSymbolCompare = left.firstSymbol.compareTo(right.firstSymbol);
    if (firstSymbolCompare != 0) {
      return firstSymbolCompare;
    }

    return left.secondSymbol.compareTo(right.secondSymbol);
  }

  /// Computes normalized similarity for two token streams.
  ///
  /// [tokenCounts] is all-zero scratch space with a slot per token id; it is
  /// left all-zero.
  double _calculateSimilarity(
    Int32List leftTokens,
    Int32List rightTokens,
    Int32List tokenCounts,
  ) {
    final maxLength = math.max(leftTokens.length, rightTokens.length);
    if (maxLength == 0) {
      return 1;
    }

    final maxDistance = ((1 - similarityThreshold) * maxLength).floor().clamp(
      0,
      maxLength,
    );

    // The cheap bag distance never exceeds the edit distance, so it rules
    // out most pairs before the costly edit distance is computed.
    if (_bagDistance(leftTokens, rightTokens, tokenCounts) > maxDistance) {
      return 0;
    }

    final distance = _boundedLevenshtein(leftTokens, rightTokens, maxDistance);

    if (distance > maxDistance) {
      return 0;
    }

    return 1 - (distance / maxLength);
  }

  /// The bag distance of [left] and [right]: the larger count of tokens
  /// either has beyond the other's, a lower bound of their edit distance.
  ///
  /// [tokenCounts] is all-zero scratch space and is left all-zero.
  static int _bagDistance(
    Int32List left,
    Int32List right,
    Int32List tokenCounts,
  ) {
    for (final token in left) {
      tokenCounts[token]++;
    }
    for (final token in right) {
      tokenCounts[token]--;
    }
    var leftOnly = 0;
    var rightOnly = 0;
    for (final token in left) {
      final count = tokenCounts[token];
      if (count > 0) {
        leftOnly += count;
      }
      tokenCounts[token] = 0;
    }
    for (final token in right) {
      final count = tokenCounts[token];
      if (count < 0) {
        rightOnly -= count;
      }
      tokenCounts[token] = 0;
    }
    return math.max(leftOnly, rightOnly);
  }

  /// Computes Levenshtein distance with an early-exit max-distance bound.
  int _boundedLevenshtein(Int32List left, Int32List right, int maxDistance) {
    if ((left.length - right.length).abs() > maxDistance) {
      return maxDistance + 1;
    }

    if (left.isEmpty) {
      return right.length;
    }

    if (right.isEmpty) {
      return left.length;
    }

    var source = left;
    var target = right;
    if (source.length > target.length) {
      source = right;
      target = left;
    }

    final sourceLength = source.length;
    final targetLength = target.length;
    final outOfBand = maxDistance + 1;
    // Two rows are reused; cells beside each row's band are reset to
    // [outOfBand], the value the next row reads there.
    var previous = Int32List(targetLength + 1);
    var current = Int32List(targetLength + 1);
    for (var j = 0; j <= targetLength; j++) {
      previous[j] = j;
    }

    for (var i = 1; i <= sourceLength; i++) {
      current[0] = i;

      final start = math.max(1, i - maxDistance);
      final end = math.min(targetLength, i + maxDistance);
      if (start > 1) {
        current[start - 1] = outOfBand;
      }
      if (end < targetLength) {
        current[end + 1] = outOfBand;
      }

      var rowMin = current[0];
      for (var j = start; j <= end; j++) {
        final replaceCost =
            previous[j - 1] + (source[i - 1] == target[j - 1] ? 0 : 1);
        final deleteCost = previous[j] + 1;
        final insertCost = current[j - 1] + 1;

        final nextValue = math.min(
          replaceCost,
          math.min(deleteCost, insertCost),
        );
        current[j] = nextValue;
        rowMin = math.min(rowMin, nextValue);
      }

      if (rowMin > maxDistance) {
        return outOfBand;
      }

      final swap = previous;
      previous = current;
      current = swap;
    }

    return previous[targetLength];
  }
}
