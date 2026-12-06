import 'dart:async';

import 'package:Kelivo/core/services/subagent/subagent_definition.dart';
import 'package:Kelivo/core/services/subagent/subagent_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<SubagentCompletionRequest> calls;

  SubagentService buildService({
    required Future<SubagentCompletionResponse> Function(
      SubagentCompletionRequest request,
    )
    completer,
    SubagentConcurrencyLimiter? limiter,
    int depth = 0,
    Duration timeout = const Duration(seconds: 5),
    bool withTarget = true,
  }) {
    return SubagentService(
      completer: (request) {
        calls.add(request);
        return completer(request);
      },
      limiter: limiter,
      depth: depth,
      timeout: timeout,
      defaultTarget: withTarget
          ? () => (providerKey: 'openai', modelId: 'gpt-4o-mini')
          : null,
    );
  }

  setUp(() => calls = <SubagentCompletionRequest>[]);

  group('SubagentService.run', () {
    test('returns the trimmed final text with usage', () async {
      final service = buildService(
        completer: (request) async => const SubagentCompletionResponse(
          text: '  the answer \n',
          inputTokens: 11,
          outputTokens: 5,
        ),
      );

      final result = await service.run(
        const SubagentRequest(prompt: '  do the thing  '),
      );

      expect(result.isSuccess, isTrue);
      expect(result.error, isNull);
      expect(result.text, 'the answer');
      expect(result.usage?.inputTokens, 11);
      expect(result.usage?.outputTokens, 5);
      expect(result.elapsed, isNotNull);
      expect(calls.single.prompt, 'do the thing');
      expect(calls.single.systemPrompt, SubagentPrompts.system);
      expect(calls.single.providerKey, 'openai');
      expect(calls.single.modelId, 'gpt-4o-mini');
    });

    test('forwards a custom system prompt and model override', () async {
      final service = buildService(
        completer: (request) async =>
            SubagentCompletionResponse(text: 'ok', inputTokens: null),
      );

      await service.run(
        const SubagentRequest(
          prompt: 'task',
          systemPrompt: 'You are a SQL reviewer.',
          modelId: 'gpt-4.1',
        ),
      );

      expect(calls.single.systemPrompt, 'You are a SQL reviewer.');
      expect(calls.single.modelId, 'gpt-4.1');
    });

    test('maps a slow completion to timeout', () async {
      final service = buildService(
        timeout: const Duration(milliseconds: 20),
        completer: (request) => Completer<SubagentCompletionResponse>().future,
      );

      final result = await service.run(const SubagentRequest(prompt: 'slow'));

      expect(result.error, SubagentErrorCode.timeout);
      expect(result.isSuccess, isFalse);
      expect(result.text, isEmpty);
      expect(result.message, contains('20'));
    });

    test('maps a thrown provider error to provider_failed', () async {
      final service = buildService(
        completer: (request) async => throw StateError('boom'),
      );

      final result = await service.run(const SubagentRequest(prompt: 'task'));

      expect(result.error, SubagentErrorCode.providerFailed);
      expect(result.message, contains('boom'));
      expect(result.text, isEmpty);
    });

    test('maps blank text to empty_response', () async {
      final service = buildService(
        completer: (request) async => const SubagentCompletionResponse(
          text: '   \n  ',
        ),
      );

      final result = await service.run(const SubagentRequest(prompt: 'task'));

      expect(result.error, SubagentErrorCode.emptyResponse);
      expect(result.text, isEmpty);
    });

    test('refuses to nest past the depth limit without calling out', () async {
      final service = buildService(
        depth: SubagentLimits.maxDepth,
        completer: (request) async =>
            const SubagentCompletionResponse(text: 'never'),
      );

      final result = await service.run(const SubagentRequest(prompt: 'task'));

      expect(result.error, SubagentErrorCode.depthExceeded);
      expect(result.isSuccess, isFalse);
      expect(calls, isEmpty);
    });

    test('fails when no provider and model resolve', () async {
      final service = buildService(
        withTarget: false,
        completer: (request) async =>
            const SubagentCompletionResponse(text: 'never'),
      );

      final result = await service.run(const SubagentRequest(prompt: 'task'));

      expect(result.error, SubagentErrorCode.providerFailed);
      expect(calls, isEmpty);
    });

    test('rejects an empty prompt without calling out', () async {
      final service = buildService(
        completer: (request) async =>
            const SubagentCompletionResponse(text: 'never'),
      );

      final result = await service.run(const SubagentRequest(prompt: '   '));

      expect(result.isSuccess, isFalse);
      expect(calls, isEmpty);
    });
  });

  group('SubagentConcurrencyLimiter', () {
    test('keeps at most maxConcurrent completions in flight', () async {
      final limiter = SubagentConcurrencyLimiter(maxConcurrent: 2);
      final gates = <Completer<void>>[];
      var inFlight = 0;
      var peak = 0;

      final futures = <Future<void>>[];
      for (var i = 0; i < 5; i++) {
        final gate = Completer<void>();
        gates.add(gate);
        futures.add(
          limiter.run(() async {
            inFlight++;
            if (inFlight > peak) peak = inFlight;
            await gate.future;
            inFlight--;
          }),
        );
      }

      await Future<void>.delayed(Duration.zero);
      expect(limiter.active, 2);
      expect(limiter.waiting, 3);

      for (final gate in gates) {
        gate.complete();
        await Future<void>.delayed(Duration.zero);
      }
      await Future.wait(futures);

      expect(peak, 2);
      expect(peak, lessThanOrEqualTo(SubagentLimits.maxConcurrent));
      expect(limiter.active, 0);
      expect(limiter.waiting, 0);
    });
  });
}
