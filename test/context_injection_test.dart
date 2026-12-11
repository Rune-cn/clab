import 'dart:convert';

import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/context_injection.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/services/logging/context_log_models.dart';
import 'package:flutter_test/flutter_test.dart';

ContextInjection _row(String source, String text, {int tokens = 1}) =>
    ContextInjection(source: source, label: source, tokens: tokens, text: text);

void main() {
  group('extras encoding', () {
    test('round trips rows through JSON', () {
      final rows = [
        _row('worldBook', 'entry text', tokens: 12),
        _row('plugin', 'plugin text', tokens: 3),
      ];
      final decoded = jsonDecode(jsonEncode(encodeContextInjections(rows)));
      expect(decoded, isA<Map>());
      expect((decoded as Map)['version'], contextInjectionsVersion);

      final restored = decodeContextInjections(decoded);
      expect(restored.map((row) => row.source), ['worldBook', 'plugin']);
      expect(restored.map((row) => row.text), ['entry text', 'plugin text']);
      expect(restored.map((row) => row.tokens), [12, 3]);
      expect(restored.first.label, 'worldBook');
    });

    test('absent or empty payload decodes to no rows', () {
      expect(decodeContextInjections(null), isEmpty);
      expect(decodeContextInjections(const <String, dynamic>{}), isEmpty);
      expect(
        decodeContextInjections(const <String, dynamic>{'rows': <Object?>[]}),
        isEmpty,
      );
      expect(
        decodeContextInjections({
          'version': 1,
          'rows': [
            {'source': 'plugin', 'label': 'plugin', 'tokens': 0, 'text': '  '},
          ],
        }),
        isEmpty,
      );
    });
  });

  group('segments to rows', () {
    test('skips the baseline system prompt and empty segments', () {
      final rows = contextInjectionsFromSegments(const [
        ContextSegment(
          source: ContextSource.systemPrompt,
          text: 'You are a helpful assistant.',
          tokens: 8,
        ),
        ContextSegment(
          source: ContextSource.worldBook,
          text: '   ',
          tokens: 0,
        ),
        ContextSegment(
          source: ContextSource.plugin,
          text: 'Plugin prompt.',
          tokens: 3,
        ),
      ]);
      expect(rows, hasLength(1));
      expect(rows.single.source, 'plugin');
      expect(rows.single.label, 'plugin');
      expect(rows.single.tokens, 3);
      expect(rows.single.text, 'Plugin prompt.');
    });

    test('truncates a long segment without splitting a surrogate pair', () {
      final rows = contextInjectionsFromSegments([
        ContextSegment(
          source: ContextSource.skills,
          text: '😀' * 3000,
          tokens: 9000,
        ),
      ]);
      final text = rows.single.text;
      expect(text.length, lessThanOrEqualTo(contextInjectionMaxRowChars + 1));
      expect(text, endsWith(contextInjectionTruncationMarker));
      expect(rows.single.tokens, 9000);
      expect(() => jsonEncode(text), returnsNormally);
    });

    test('keeps the payload under the byte cap by dropping trailing rows', () {
      final rows = contextInjectionsFromSegments([
        for (var i = 0; i < 40; i++)
          ContextSegment(
            source: ContextSource.worldBook,
            text: 'a' * 4000,
            tokens: i,
          ),
      ]);
      expect(rows.length, lessThan(40));
      final encoded = jsonEncode(encodeContextInjections(rows));
      expect(
        utf8.encode(encoded).length,
        lessThanOrEqualTo(contextInjectionMaxPayloadBytes),
      );
      expect(rows.last.text, endsWith(contextInjectionTruncationMarker));
    });
  });

  group('message hydration', () {
    test('carried rows survive a body rewrite and follow the message id', () {
      final message = ChatMessage(
        role: 'assistant',
        parts: const [TextPart('hello')],
        conversationId: 'conversation-1',
      );
      expect(message.contextInjections, isEmpty);

      message.hydrateContextInjections([_row('plugin', 'injected')]);
      final rewritten = message.copyWith(content: 'hello again');
      expect(
        rewritten.contextInjections.map((row) => row.text),
        ['injected'],
      );

      final other = message.copyWith(id: 'other-id');
      expect(other.contextInjections, isEmpty);

      message.hydrateContextInjections(const []);
      expect(message.contextInjections, isEmpty);
    });
  });
}
