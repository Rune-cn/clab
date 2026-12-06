import 'dart:convert';

import 'package:Kelivo/core/services/subagent/subagent_definition.dart';
import 'package:Kelivo/core/services/subagent/subagent_service.dart';
import 'package:Kelivo/core/services/subagent/subagent_tool.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> decode(String raw) => jsonDecode(raw) as Map<String, dynamic>;

SubagentService serviceReturning(String text) => SubagentService(
  completer: (request) async => SubagentCompletionResponse(text: text),
  defaultTarget: () => (providerKey: 'openai', modelId: 'gpt-4o-mini'),
);

SubagentService serviceFailing(Object error, {int depth = 0}) =>
    SubagentService(
      completer: (request) async => throw error,
      depth: depth,
      defaultTarget: () => (providerKey: 'openai', modelId: 'gpt-4o-mini'),
    );

void main() {
  group('SubagentTool.definition', () {
    Map<String, dynamic> function() =>
        SubagentTool.definition()['function'] as Map<String, dynamic>;

    test('describes a single-shot delegation', () {
      expect(SubagentTool.definition()['type'], 'function');
      expect(function()['name'], 'subagent');
      expect(
        function()['description'],
        contains('own message context'),
      );
      expect(function()['description'], contains('final answer'));
    });

    test('requires only prompt and offers system and model', () {
      final parameters = function()['parameters'] as Map<String, dynamic>;
      final properties = parameters['properties'] as Map<String, dynamic>;

      expect(parameters['type'], 'object');
      expect(parameters['required'], <String>['prompt']);
      expect(properties.keys.toSet(), <String>{'prompt', 'system', 'model'});
      for (final property in properties.values) {
        expect((property as Map<String, dynamic>)['type'], 'string');
      }
    });
  });

  group('SubagentTool.isAvailable', () {
    test('needs tool support and a conversation', () {
      expect(
        SubagentTool.isAvailable(supportsTools: true, conversationId: 'c1'),
        isTrue,
      );
      expect(
        SubagentTool.isAvailable(supportsTools: false, conversationId: 'c1'),
        isFalse,
      );
      expect(
        SubagentTool.isAvailable(supportsTools: true, conversationId: null),
        isFalse,
      );
    });
  });

  group('SubagentTool.run', () {
    test('returns the subagent text unchanged', () async {
      final output = await SubagentTool.run(
        serviceReturning('42'),
        const <String, dynamic>{'prompt': 'what is the answer'},
      );

      expect(output, '42');
    });

    test('forwards system and model, and echoes each call independently',
        () async {
      final requests = <SubagentCompletionRequest>[];
      final service = SubagentService(
        completer: (request) async {
          requests.add(request);
          return SubagentCompletionResponse(text: 'echo:${request.prompt}');
        },
        defaultTarget: () => (providerKey: 'openai', modelId: 'gpt-4o-mini'),
      );

      final results = await Future.wait([
        SubagentTool.run(
          service,
          const <String, dynamic>{'prompt': 'first'},
        ),
        SubagentTool.run(
          service,
          const <String, dynamic>{
            'prompt': 'second',
            'system': 'You are terse.',
            'model': 'gpt-4.1-mini',
          },
        ),
      ]);

      expect(results, <String>['echo:first', 'echo:second']);
      expect(requests.map((request) => request.prompt).toList(), <String>[
        'first',
        'second',
      ]);
      expect(requests.first.systemPrompt, SubagentPrompts.system);
      expect(requests.last.systemPrompt, 'You are terse.');
      expect(requests.last.modelId, 'gpt-4.1-mini');
    });

    test('reports a missing prompt as invalid_arguments', () async {
      final output = await SubagentTool.run(
        serviceReturning('never'),
        const <String, dynamic>{'prompt': '   '},
      );
      final payload = decode(output);

      expect(payload['type'], 'tool_error');
      expect(payload['error'], 'invalid_arguments');
      expect(payload['tool'], 'subagent');
      expect(payload['message'], isA<String>());
    });

    test('reports provider failures with the service error code', () async {
      final output = await SubagentTool.run(
        serviceFailing(StateError('upstream down')),
        const <String, dynamic>{'prompt': 'task'},
      );
      final payload = decode(output);

      expect(payload['type'], 'tool_error');
      expect(payload['error'], SubagentErrorCode.providerFailed.wireName);
      expect(payload['tool'], 'subagent');
      expect(payload['message'], contains('upstream down'));
    });

    test('reports depth_exceeded verbatim', () async {
      final output = await SubagentTool.run(
        serviceFailing(StateError('unused'), depth: SubagentLimits.maxDepth),
        const <String, dynamic>{'prompt': 'task'},
      );
      final payload = decode(output);

      expect(payload['error'], 'depth_exceeded');
    });

    test('reports an empty answer as empty_response', () async {
      final output = await SubagentTool.run(
        serviceReturning('   '),
        const <String, dynamic>{'prompt': 'task'},
      );
      final payload = decode(output);

      expect(payload['error'], SubagentErrorCode.emptyResponse.wireName);
    });
  });
}
