import 'dart:async';
import 'dart:collection';

import '../../models/reasoning_request.dart';
import '../../models/usage_event.dart';
import '../../providers/settings_provider.dart';
import '../api/chat_api_service.dart';
import 'subagent_definition.dart';

/// One completion handed to a [SubagentCompleter].
final class SubagentCompletionRequest {
  const SubagentCompletionRequest({
    required this.providerKey,
    required this.modelId,
    required this.systemPrompt,
    required this.prompt,
  });

  final String providerKey;
  final String modelId;
  final String systemPrompt;
  final String prompt;
}

/// What a completer returns: final text plus whatever usage was reported.
final class SubagentCompletionResponse {
  const SubagentCompletionResponse({
    required this.text,
    this.inputTokens,
    this.outputTokens,
  });

  final String text;
  final int? inputTokens;
  final int? outputTokens;
}

/// Performs exactly one completion. Injectable so tests never touch the
/// network.
typedef SubagentCompleter =
    Future<SubagentCompletionResponse> Function(SubagentCompletionRequest);

/// Bounds how many subagent completions run at once.
///
/// Waiting callers are queued, never rejected: the limit shapes load, it is not
/// an error condition.
final class SubagentConcurrencyLimiter {
  SubagentConcurrencyLimiter({
    this.maxConcurrent = SubagentLimits.maxConcurrent,
  }) : assert(maxConcurrent > 0, 'maxConcurrent must be positive');

  final int maxConcurrent;

  int _active = 0;
  final Queue<Completer<void>> _waiting = Queue<Completer<void>>();

  /// Completions currently holding a slot.
  int get active => _active;

  /// Callers queued for a slot.
  int get waiting => _waiting.length;

  /// Runs [action] once a slot is free.
  Future<T> run<T>(Future<T> Function() action) async {
    if (_active >= maxConcurrent) {
      final waiter = Completer<void>();
      _waiting.add(waiter);
      await waiter.future;
    } else {
      _active++;
    }
    try {
      return await action();
    } finally {
      _release();
    }
  }

  void _release() {
    if (_waiting.isEmpty) {
      _active--;
      return;
    }
    // Hand the slot straight to the next caller; _active never drops meanwhile.
    _waiting.removeFirst().complete();
  }
}

/// Runs subagent delegations: one completion each, bounded in depth, time and
/// concurrency, with failures mapped to [SubagentErrorCode].
final class SubagentService {
  SubagentService({
    required this.completer,
    SubagentConcurrencyLimiter? limiter,
    this.depth = 0,
    this.timeout = SubagentLimits.timeout,
    this.defaultTarget,
  }) : _limiter = limiter ?? SubagentConcurrencyLimiter();

  /// Production wiring: each delegation is one [ChatApiService.generateMessage]
  /// call with no tools, so the ordinary request pipeline is reused as-is.
  factory SubagentService.chatApi({
    required ProviderConfig Function(String providerKey) configFor,
    required ({String providerKey, String modelId})? Function() defaultTarget,
    SubagentConcurrencyLimiter? limiter,
    int depth = 0,
    Duration timeout = SubagentLimits.timeout,
    String? conversationId,
    String? assistantId,
  }) {
    return SubagentService(
      completer: _chatApiCompleter(
        configFor: configFor,
        conversationId: conversationId,
        assistantId: assistantId,
      ),
      limiter: limiter ?? sharedLimiter,
      depth: depth,
      timeout: timeout,
      defaultTarget: defaultTarget,
    );
  }

  /// One limiter for the whole app so the cap holds across conversations.
  static final SubagentConcurrencyLimiter sharedLimiter =
      SubagentConcurrencyLimiter();

  /// Zero-based nesting level of the caller; see [SubagentLimits.maxDepth].
  final int depth;

  final Duration timeout;

  /// Performs one completion; replaced in tests so no request leaves the app.
  final SubagentCompleter completer;

  /// Provider/model used when a request names neither.
  final ({String providerKey, String modelId})? Function()? defaultTarget;

  final SubagentConcurrencyLimiter _limiter;

  /// Runs one delegation. Never throws: every failure becomes a
  /// [SubagentResult] carrying its [SubagentErrorCode].
  Future<SubagentResult> run(SubagentRequest request) async {
    if (depth >= SubagentLimits.maxDepth) {
      return SubagentResult.failure(
        SubagentErrorCode.depthExceeded,
        message:
            'Subagents cannot nest deeper than ${SubagentLimits.maxDepth} levels.',
      );
    }
    final prompt = request.prompt.trim();
    if (prompt.isEmpty) {
      return const SubagentResult.failure(
        SubagentErrorCode.providerFailed,
        message: 'The subagent prompt is empty.',
      );
    }
    final target = _resolveTarget(request);
    if (target == null) {
      return const SubagentResult.failure(
        SubagentErrorCode.providerFailed,
        message: 'No provider and model are selected for the subagent.',
      );
    }
    final systemPrompt = request.systemPrompt?.trim();
    final completion = SubagentCompletionRequest(
      providerKey: target.providerKey,
      modelId: target.modelId,
      systemPrompt: systemPrompt == null || systemPrompt.isEmpty
          ? SubagentPrompts.system
          : systemPrompt,
      prompt: prompt,
    );

    final stopwatch = Stopwatch()..start();
    try {
      final response = await _limiter.run(
        () => completer(completion).timeout(timeout),
      );
      final elapsed = stopwatch.elapsed;
      final text = response.text.trim();
      if (text.isEmpty) {
        return SubagentResult.failure(
          SubagentErrorCode.emptyResponse,
          message: 'The subagent returned no text.',
          elapsed: elapsed,
        );
      }
      final usage = SubagentUsage(
        inputTokens: response.inputTokens,
        outputTokens: response.outputTokens,
      );
      return SubagentResult(
        text: text,
        usage: usage.isEmpty ? null : usage,
        elapsed: elapsed,
      );
    } on TimeoutException {
      return SubagentResult.failure(
        SubagentErrorCode.timeout,
        message: 'The subagent did not finish within '
            '${_describeDuration(timeout)}.',
        elapsed: stopwatch.elapsed,
      );
    } catch (error) {
      return SubagentResult.failure(
        SubagentErrorCode.providerFailed,
        message: error.toString(),
        elapsed: stopwatch.elapsed,
      );
    }
  }

  ({String providerKey, String modelId})? _resolveTarget(
    SubagentRequest request,
  ) {
    final fallback = defaultTarget?.call();
    final provider =
        _nullableTrim(request.providerId) ?? _nullableTrim(fallback?.providerKey);
    final model = _nullableTrim(request.modelId) ?? _nullableTrim(fallback?.modelId);
    if (provider == null || model == null) return null;
    return (providerKey: provider, modelId: model);
  }

  static String? _nullableTrim(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  static SubagentCompleter _chatApiCompleter({
    required ProviderConfig Function(String providerKey) configFor,
    required String? conversationId,
    required String? assistantId,
  }) {
    return (request) async {
      final result = await ChatApiService.generateMessage(
        attribution: UsageAttribution(
          UsagePurpose.other,
          conversationId: conversationId,
          assistantId: assistantId,
        ),
        config: configFor(
          request.providerKey,
        ).forModelProtocol(request.modelId),
        modelId: request.modelId,
        conversationId: conversationId,
        messages: [
          {'role': 'system', 'content': request.systemPrompt},
          {'role': 'user', 'content': request.prompt},
        ],
        reasoning: ReasoningRequest.auto,
        // A subagent is plain text: no built-in tools, no image handling.
        builtInToolMode: BuiltInToolMode.none,
        textOnly: true,
        skipImageParsing: true,
        parseMarkdownImageLinks: false,
      );
      final usage = result.usage;
      return SubagentCompletionResponse(
        text: result.text,
        inputTokens: usage?.promptTokens,
        outputTokens: usage?.completionTokens,
      );
    };
  }
}

/// Renders [duration] with the unit that keeps a timeout message truthful.
String _describeDuration(Duration duration) {
  if (duration.inMilliseconds < 1000) {
    return '${duration.inMilliseconds} ms';
  }
  if (duration.inSeconds < 60) {
    return '${duration.inSeconds} seconds';
  }
  final minutes = duration.inMinutes;
  final seconds = duration.inSeconds % 60;
  return seconds == 0
      ? '$minutes minutes'
      : '$minutes minutes $seconds seconds';
}
