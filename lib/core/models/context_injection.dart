import 'dart:convert';

import '../../utils/utf16_safe_cut.dart';
import '../services/logging/context_log_models.dart';

/// Per-message extras key holding the context that was injected into the
/// request that produced this reply.
const String contextInjectionsExtraKey = 'contextInjections';

/// Payload shape version for [contextInjectionsExtraKey].
const int contextInjectionsVersion = 1;

/// A single recorded injection is stored at most this many UTF-16 code units.
const int contextInjectionMaxRowChars = 4000;

/// The encoded payload is kept below this size so one message cannot bloat
/// [MessageRows.extrasJson].
const int contextInjectionMaxPayloadBytes = 64 * 1024;

/// Appended to a body that was cut by either cap.
const String contextInjectionTruncationMarker = '…';

/// One injected block as shown by the context-injection row.
class ContextInjection {
  const ContextInjection({
    required this.source,
    required this.label,
    required this.tokens,
    required this.text,
  });

  /// [ContextSource] wire name, e.g. `worldBook`.
  final String source;

  /// Stable short label key, e.g. `worldBook`. Localized at render time;
  /// kept in the payload so an unknown source stays readable.
  final String label;

  /// Estimated tokens of the untruncated text.
  final int tokens;

  final String text;

  Map<String, dynamic> toJson() => {
    'source': source,
    'label': label,
    'tokens': tokens,
    'text': text,
  };

  static ContextInjection? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final source = (raw['source'] ?? '').toString();
    if (source.isEmpty) return null;
    return ContextInjection(
      source: source,
      label: (raw['label'] ?? source).toString(),
      tokens: (raw['tokens'] as num?)?.toInt() ?? 0,
      text: (raw['text'] ?? '').toString(),
    );
  }
}

/// Stable label key for [source]. Mirrors the l10n naming in
/// `contextInjectionSource*` / `contextLogSource*`.
String contextInjectionLabelFor(ContextSource source) => switch (source) {
  ContextSource.systemPrompt => 'systemPrompt',
  ContextSource.memoryRules => 'memoryRules',
  ContextSource.memorySnapshot => 'memorySnapshot',
  ContextSource.searchPrompt => 'searchPrompt',
  ContextSource.instructionInjection => 'instructionInjection',
  ContextSource.worldBook => 'worldBook',
  ContextSource.plugin => 'plugin',
  ContextSource.skills => 'skills',
  ContextSource.workspace => 'workspace',
  ContextSource.chatHistory => 'chatHistory',
  ContextSource.toolCall => 'toolCall',
  ContextSource.toolResult => 'toolResult',
};

/// Cuts [text] to [contextInjectionMaxRowChars] and marks the cut.
String truncateContextInjectionText(String text) {
  if (text.length <= contextInjectionMaxRowChars) return text;
  final end = utf16SafeHeadEnd(text, contextInjectionMaxRowChars);
  return '${text.substring(0, end)}$contextInjectionTruncationMarker';
}

/// Drops the baseline system prompt: it is always present rather than an
/// injection, so it would add a row to every reply without explaining anything.
/// Empty segments and the whole-message fallback slice are skipped too.
List<ContextInjection> contextInjectionsFromSegments(
  List<ContextSegment> segments,
) {
  final rows = <ContextInjection>[];
  for (final segment in segments) {
    if (segment.source == ContextSource.systemPrompt) continue;
    final text = segment.text.trim();
    if (text.isEmpty) continue;
    rows.add(
      ContextInjection(
        source: segment.source.wireName,
        label: contextInjectionLabelFor(segment.source),
        tokens: segment.tokens,
        text: truncateContextInjectionText(text),
      ),
    );
  }
  return capContextInjections(rows);
}

/// Keeps whole rows while they fit [contextInjectionMaxPayloadBytes]; the last
/// kept row is marked when later rows had to be dropped. Row-level truncation
/// already bounds a single row far below the payload cap.
List<ContextInjection> capContextInjections(List<ContextInjection> rows) {
  final kept = <ContextInjection>[];
  for (final row in rows) {
    kept.add(row);
    if (_encodedPayloadBytes(kept) > contextInjectionMaxPayloadBytes) {
      kept.removeLast();
      if (kept.isNotEmpty) {
        final last = kept.removeLast();
        kept.add(
          ContextInjection(
            source: last.source,
            label: last.label,
            tokens: last.tokens,
            text: '${last.text}$contextInjectionTruncationMarker',
          ),
        );
      }
      return kept;
    }
  }
  return kept;
}

Map<String, dynamic> encodeContextInjections(List<ContextInjection> rows) => {
  'version': contextInjectionsVersion,
  'rows': [for (final row in rows) row.toJson()],
};

List<ContextInjection> decodeContextInjections(Object? raw) {
  if (raw is! Map) return const <ContextInjection>[];
  final rows = raw['rows'];
  if (rows is! List) return const <ContextInjection>[];
  final decoded = <ContextInjection>[];
  for (final row in rows) {
    final injection = ContextInjection.fromJson(row);
    if (injection != null && injection.text.trim().isNotEmpty) {
      decoded.add(injection);
    }
  }
  return decoded;
}

int _encodedPayloadBytes(List<ContextInjection> rows) =>
    utf8.encode(jsonEncode(encodeContextInjections(rows))).length;
