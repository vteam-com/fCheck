import 'dart:math';

import 'package:fcheck/src/analyzers/secrets/secret_issue.dart';
import 'package:fcheck/src/models/ignore_config.dart';

/// Code units below this are ASCII, the only ones folded for case.
const int _asciiLimit = 128;

/// Bit that turns an ASCII uppercase letter into its lowercase form.
const int _asciiLowercaseBit = 0x20;

/// Code unit of `A`, the first ASCII uppercase letter.
const int _upperA = 0x41;

/// Code unit of `Z`, the last ASCII uppercase letter.
const int _upperZ = 0x5A;

/// Shared scanner for secret detection across analyzers and delegates.
class SecretScanner {
  /// Number of leading lines checked for `// ignore: fcheck_secrets`.
  static const int ignoreDirectiveScanLines = 10;

  /// Expected length of AWS access key candidates.
  static const int awsAccessKeyLength = 20;

  /// Minimum entropy required to consider an AWS access key valid.
  static const double awsEntropyThreshold = 3.5;

  /// Minimum value length for generic secret detection.
  static const int genericSecretValueMinLength = 20;

  /// Minimum entropy required to consider a generic secret valid.
  static const double genericSecretEntropyThreshold = 4.0;

  /// Match group index for extracted generic secret values.
  static const int genericSecretValueGroupIndex = 3;

  /// Minimum bearer token length to consider for detection.
  static const int bearerTokenMinLength = 20;

  /// Minimum entropy required to consider a bearer token valid.
  static const double bearerTokenEntropyThreshold = 3.8;

  /// Minimum length for GitHub PAT candidates.
  static const int githubPatMinLength = 40;

  /// Minimum entropy required to consider a high-entropy string valid.
  static const double highEntropyThreshold = 4.5;

  /// Minimum run length of base64-like characters for high-entropy detection.
  static const int highEntropyMinLength = 32;

  /// Line flag: may hold an AWS access key.
  static const int _awsAccessKeyFlag = 1 << 0;

  /// Line flag: may hold a generic secret keyword.
  static const int _genericSecretFlag = 1 << 1;

  /// Line flag: may hold a bearer token.
  static const int _bearerTokenFlag = 1 << 2;

  /// Line flag: may hold a PEM private key header.
  static const int _privateKeyFlag = 1 << 3;

  /// Line flag: may hold an email address.
  static const int _emailFlag = 1 << 4;

  /// Line flag: may hold a Stripe live key.
  static const int _stripeKeyFlag = 1 << 5;

  /// Line flag: may hold a GitHub personal access token.
  static const int _gitHubPatFlag = 1 << 6;

  /// Line flag: holds a high-entropy string (found by a scan, not a
  /// literal).
  static const int _highEntropyFlag = 1 << 7;

  /// Literals that every match of a detector's pattern contains, as
  /// `(text, ignoreCase, flag)`: a line holding none of a detector's
  /// literals is never run through that detector's regexes.
  ///
  /// Keep in step with the patterns below.
  static const List<(String, bool, int)> _lineNeedles = [
    ('AKIA', false, _awsAccessKeyFlag),
    ('apikey', true, _genericSecretFlag),
    ('api_key', true, _genericSecretFlag),
    ('api-key', true, _genericSecretFlag),
    ('token', true, _genericSecretFlag),
    ('secret', true, _genericSecretFlag),
    ('password', true, _genericSecretFlag),
    ('private_key', true, _genericSecretFlag),
    ('bearer', true, _bearerTokenFlag),
    ('-----', false, _privateKeyFlag),
    ('@', false, _emailFlag),
    ('_live_', false, _stripeKeyFlag),
    ('ghp_', false, _gitHubPatFlag),
    ('ghs_', false, _gitHubPatFlag),
    ('gho_', false, _gitHubPatFlag),
    ('ghu_', false, _gitHubPatFlag),
    ('ghl_', false, _gitHubPatFlag),
    ('gh|_', false, _gitHubPatFlag),
    ('ithub_pat_', false, _gitHubPatFlag),
  ];

  /// [_lineNeedles] by the lowercase form of their first code unit.
  static final List<List<(String, bool, int)>?> _needlesByFirstCodeUnit =
      _indexNeedles();

  static final RegExp _awsAccessKeyRegex = RegExp(r'AKIA[0-9A-Z]{16}');

  static final RegExp _genericSecretKeywordRegex = RegExp(
    r'api[_-]?key|token|secret|password|private_key',
    caseSensitive: false,
  );

  static final RegExp _genericSecretAssignmentRegex = RegExp(
    "([\\w\$\"'.-]+)\\s*[:=]\\s*r?(['\"])([^'\"]+)\\2",
    caseSensitive: false,
  );

  static final RegExp _genericSecretTripleQuoteRegex = RegExp(
    "([\\w\$\"'.-]+)\\s*[:=]\\s*r?('''|\"\"\")(.+?)\\2",
    caseSensitive: false,
  );

  static final RegExp _bearerTokenRegex = RegExp(
    'Bearer\\s+[a-zA-Z0-9_\\-]{${SecretScanner.bearerTokenMinLength},}',
    caseSensitive: false,
  );

  static final RegExp _privateKeyRegex = RegExp(
    r'-----BEGIN\s+(RSA|EC|DSA|OPENSSH)\s+PRIVATE\s+KEY-----',
    caseSensitive: false,
  );

  static final RegExp _emailRegex = RegExp(
    r'[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}',
    caseSensitive: false,
  );

  static final RegExp _stripeKeyRegex = RegExp(
    r'(sk_live_|pk_live_)[0-9a-zA-Z]{24}',
  );

  static final RegExp _gitHubPatRegex = RegExp(
    r'gh[p|s|o|u|l]_[0-9a-zA-Z]{36}|[gG]ithub_pat_',
  );

  /// Characters that form high-entropy (base64-like) candidate runs.
  ///
  /// Written in parts, so that it does not read as a high-entropy secret.
  static const String _highEntropyAlphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
      'abcdefghijklmnopqrstuvwxyz'
      '0123456789+/';

  /// Whether each ASCII code unit is in [_highEntropyAlphabet].
  static final List<bool> _isHighEntropyCodeUnit = List<bool>.generate(
    _asciiLimit,
    (codeUnit) => _highEntropyAlphabet.codeUnits.contains(codeUnit),
  );

  /// Scans a list of lines for secrets and returns detected issues.
  List<SecretIssue> analyzeLines({
    required String filePath,
    required List<String> lines,
  }) {
    for (final line in lines.take(ignoreDirectiveScanLines)) {
      if (line.trim().contains(IgnoreConfig.ignoreDirectiveForSecrets)) {
        return [];
      }
    }

    final issues = <SecretIssue>[];
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final flags =
          _lineFlags(line) |
          (_detectHighEntropyString(line) ? _highEntropyFlag : 0);
      if (flags == 0) {
        continue;
      }
      issues.addAll(_scanLine(line, filePath, i + 1, flags));
    }
    return issues;
  }

  /// The detector flags whose literals [line] holds, found in one pass.
  static int _lineFlags(String line) {
    var flags = 0;
    for (var index = 0; index < line.length; index++) {
      final codeUnit = line.codeUnitAt(index);
      if (codeUnit >= _asciiLimit) {
        continue;
      }
      final needles = _needlesByFirstCodeUnit[_toLowerAscii(codeUnit)];
      if (needles == null) {
        continue;
      }
      for (final (text, ignoreCase, flag) in needles) {
        if (flags & flag == 0 && _startsWithAt(line, index, text, ignoreCase)) {
          flags |= flag;
        }
      }
    }
    return flags;
  }

  /// Whether [line] holds [text] at [index], ASCII letters folded when
  /// [ignoreCase] (as the case-insensitive patterns fold them).
  static bool _startsWithAt(
    String line,
    int index,
    String text,
    bool ignoreCase,
  ) {
    if (index + text.length > line.length) {
      return false;
    }
    for (var offset = 0; offset < text.length; offset++) {
      final expected = text.codeUnitAt(offset);
      final actual = line.codeUnitAt(index + offset);
      if (actual != expected &&
          !(ignoreCase && _toLowerAscii(actual) == expected)) {
        return false;
      }
    }
    return true;
  }

  /// Lowercases ASCII letter [codeUnit]; other code units are unchanged.
  static int _toLowerAscii(int codeUnit) {
    return codeUnit >= _upperA && codeUnit <= _upperZ
        ? codeUnit | _asciiLowercaseBit
        : codeUnit;
  }

  /// Builds [_needlesByFirstCodeUnit].
  static List<List<(String, bool, int)>?> _indexNeedles() {
    final index = List<List<(String, bool, int)>?>.filled(_asciiLimit, null);
    for (final needle in _lineNeedles) {
      final firstCodeUnit = _toLowerAscii(needle.$1.codeUnitAt(0));
      (index[firstCodeUnit] ??= <(String, bool, int)>[]).add(needle);
    }
    return index;
  }

  /// Internal helper used by fcheck analysis and reporting.
  List<SecretIssue> _scanLine(
    String line,
    String filePath,
    int lineNumber,
    int flags,
  ) {
    final findings = <SecretIssue>[];

    // AWS Access Key
    if (flags & _awsAccessKeyFlag != 0 && _detectAwsAccessKey(line)) {
      findings.add(
        SecretIssue(
          filePath: filePath,
          lineNumber: lineNumber,
          secretType: 'aws_access_key',
          value: 'AWS Access Key detected',
        ),
      );
    }

    // Generic Secret
    if (flags & _genericSecretFlag != 0 && _detectGenericSecret(line)) {
      findings.add(
        SecretIssue(
          filePath: filePath,
          lineNumber: lineNumber,
          secretType: 'generic_secret',
          value: 'Generic secret detected',
        ),
      );
    }

    // Bearer Token
    if (flags & _bearerTokenFlag != 0 && _detectBearerToken(line)) {
      findings.add(
        SecretIssue(
          filePath: filePath,
          lineNumber: lineNumber,
          secretType: 'bearer_token',
          value: 'Bearer token detected',
        ),
      );
    }

    // Private Key
    if (flags & _privateKeyFlag != 0 && _privateKeyRegex.hasMatch(line)) {
      findings.add(
        SecretIssue(
          filePath: filePath,
          lineNumber: lineNumber,
          secretType: 'private_key',
          value: 'Private key detected',
        ),
      );
    }

    // Email PII
    if (flags & _emailFlag != 0 && _emailRegex.hasMatch(line)) {
      findings.add(
        SecretIssue(
          filePath: filePath,
          lineNumber: lineNumber,
          secretType: 'email_pii',
          value: 'Email address detected',
        ),
      );
    }

    // Stripe Keys
    if (flags & _stripeKeyFlag != 0 && _stripeKeyRegex.hasMatch(line)) {
      findings.add(
        SecretIssue(
          filePath: filePath,
          lineNumber: lineNumber,
          secretType: 'stripe_key',
          value: 'Stripe key detected',
        ),
      );
    }

    // GitHub PAT
    if (flags & _gitHubPatFlag != 0 && _detectGitHubPAT(line)) {
      findings.add(
        SecretIssue(
          filePath: filePath,
          lineNumber: lineNumber,
          secretType: 'github_pat',
          value: 'GitHub PAT detected',
        ),
      );
    }

    // High Entropy Strings
    if (flags & _highEntropyFlag != 0) {
      findings.add(
        SecretIssue(
          filePath: filePath,
          lineNumber: lineNumber,
          secretType: 'high_entropy',
          value: 'High entropy string detected',
        ),
      );
    }

    return findings;
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _detectAwsAccessKey(String line) {
    return _hasMatchingCandidate(
      line,
      _awsAccessKeyRegex,
      (candidate) =>
          candidate.length == awsAccessKeyLength &&
          _calculateEntropy(candidate) > awsEntropyThreshold,
    );
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _detectGenericSecret(String line) {
    final candidates = <String>[];
    for (final match in _genericSecretAssignmentRegex.allMatches(line)) {
      final lhs = match.group(1) ?? '';
      if (!_genericSecretKeywordRegex.hasMatch(lhs)) {
        continue;
      }
      final candidate = match.group(genericSecretValueGroupIndex) ?? '';
      if (candidate.isNotEmpty) {
        candidates.add(candidate);
      }
    }
    for (final match in _genericSecretTripleQuoteRegex.allMatches(line)) {
      final lhs = match.group(1) ?? '';
      if (!_genericSecretKeywordRegex.hasMatch(lhs)) {
        continue;
      }
      final candidate = match.group(genericSecretValueGroupIndex) ?? '';
      if (candidate.isNotEmpty) {
        candidates.add(candidate);
      }
    }

    for (final candidate in candidates) {
      if (candidate.length >= genericSecretValueMinLength &&
          /// Internal helper used by fcheck analysis and reporting.
          _calculateEntropy(candidate) > genericSecretEntropyThreshold) {
        return true;
      }
    }
    return false;
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _detectBearerToken(String line) {
    return _hasMatchingCandidate(
      line,
      _bearerTokenRegex,
      (candidate) => _calculateEntropy(candidate) > bearerTokenEntropyThreshold,
    );
  }

  /// Internal helper used by fcheck analysis and reporting.
  bool _detectGitHubPAT(String line) {
    return _hasMatchingCandidate(
      line,
      _gitHubPatRegex,
      (candidate) => candidate.length >= githubPatMinLength,
    );
  }

  /// Internal helper used by fcheck analysis and reporting.
  ///
  /// Candidates are maximal runs of [_highEntropyAlphabet] characters at least
  /// [highEntropyMinLength] long. A linear scan finds the same runs as the
  /// equivalent `[a-zA-Z0-9+/]{32,}` regex without its per-position retries.
  bool _detectHighEntropyString(String line) {
    var runStart = 0;
    for (var index = 0; index <= line.length; index++) {
      if (index < line.length) {
        final codeUnit = line.codeUnitAt(index);
        if (codeUnit < _asciiLimit && _isHighEntropyCodeUnit[codeUnit]) {
          continue;
        }
      }
      if (index - runStart >= highEntropyMinLength &&
          _calculateEntropy(line.substring(runStart, index)) >
              highEntropyThreshold) {
        return true;
      }
      runStart = index + 1;
    }
    return false;
  }

  /// Evaluates regex candidates and returns true when any passes [isMatch].
  bool _hasMatchingCandidate(
    String line,
    RegExp regex,
    bool Function(String) isMatch,
  ) {
    for (final match in regex.allMatches(line)) {
      final candidate = match.group(0) ?? '';
      if (isMatch(candidate)) {
        return true;
      }
    }
    return false;
  }

  /// Internal helper used by fcheck analysis and reporting.
  double _calculateEntropy(String str) {
    if (str.isEmpty) return 0.0;

    final counts = <int, int>{};
    for (final rune in str.runes) {
      counts[rune] = (counts[rune] ?? 0) + 1;
    }

    double entropy = 0.0;
    final length = str.length;

    for (final count in counts.values) {
      final probability = count / length;
      entropy -= probability * (log(probability) / ln2);
    }

    return entropy;
  }
}
