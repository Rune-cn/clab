/// Value types shared by the built-in `subagent` tool and its service.
///
/// A subagent is one non-streaming completion with its own message context: it
/// never sees the caller's history and never runs the caller's tool loop, so a
/// call is a single round trip whose only product is final text.
library;

/// Hard limits for one subagent delegation.
///
/// Every bound is a constant so the tool layer, the service and tests cannot
/// drift apart.
abstract final class SubagentLimits {
  SubagentLimits._();

  /// Zero-based nesting level of the caller. A call made at this level is
  /// refused with [SubagentErrorCode.depthExceeded], so at most [maxDepth]
  /// subagent layers can exist in one chain.
  static const int maxDepth = 2;

  /// One delegation is one completion; there is no inner tool loop to grow.
  static const int maxTurns = 1;

  /// Wall-clock budget of a single delegation, measured around the completion
  /// itself (queueing for a slot is not charged to it).
  static const Duration timeout = Duration(seconds: 120);

  /// Subagent completions allowed in flight at once across the whole app.
  static const int maxConcurrent = 3;
}

/// Failure codes a delegation can end with.
enum SubagentErrorCode {
  timeout('timeout'),
  providerFailed('provider_failed'),
  emptyResponse('empty_response'),
  depthExceeded('depth_exceeded');

  const SubagentErrorCode(this.wireName);

  /// Value written into the tool result JSON.
  final String wireName;

  /// Parses a [wireName] back into a code, or null when unknown.
  static SubagentErrorCode? parse(String name) {
    for (final code in values) {
      if (code.wireName == name) return code;
    }
    return null;
  }
}

/// Default system prompt of a delegated subagent.
abstract final class SubagentPrompts {
  SubagentPrompts._();

  static const String system =
      'You are a subagent working for another assistant. You only see the task '
      'you are given, not the caller\'s conversation. Work it out on your own '
      'and reply with the final answer only: no preamble, no questions back, '
      'no offer to continue. Keep the answer as short as the task allows, but '
      'include every detail the caller needs to act without asking again.';
}

/// What the caller asks a subagent to do.
final class SubagentRequest {
  const SubagentRequest({
    required this.prompt,
    this.systemPrompt,
    this.providerId,
    this.modelId,
    this.maxTurns = SubagentLimits.maxTurns,
  });

  /// The task handed to the subagent.
  final String prompt;

  /// Overrides [SubagentPrompts.system] when non-empty.
  final String? systemPrompt;

  /// Provider key; null inherits the caller's selected provider.
  final String? providerId;

  /// Model id; null inherits the caller's selected model.
  final String? modelId;

  /// Turn budget a caller may reason about. A subagent completion is a single
  /// round trip, so the service never exceeds [SubagentLimits.maxTurns].
  final int maxTurns;
}

/// Token counters reported by the subagent's single completion.
final class SubagentUsage {
  const SubagentUsage({this.inputTokens, this.outputTokens});

  final int? inputTokens;
  final int? outputTokens;

  bool get isEmpty => inputTokens == null && outputTokens == null;

  Map<String, dynamic> toJson() => {
    if (inputTokens != null) 'input_tokens': inputTokens,
    if (outputTokens != null) 'output_tokens': outputTokens,
  };
}

/// Outcome of one delegation: final text on success, a code plus a diagnostic
/// message on failure.
///
/// Failures are values rather than exceptions, so the tool layer never has to
/// translate exception types.
final class SubagentResult {
  const SubagentResult({
    this.text = '',
    this.error,
    this.message,
    this.usage,
    this.elapsed,
  });

  const SubagentResult.failure(
    SubagentErrorCode code, {
    this.message,
    this.elapsed,
  }) : text = '',
       error = code,
       usage = null;

  /// Final answer of the subagent; empty on failure.
  final String text;

  /// Null on success.
  final SubagentErrorCode? error;

  /// Diagnostic detail for [error]; never returned as the subagent's answer.
  final String? message;

  final SubagentUsage? usage;

  /// Wall-clock time of the delegation, excluding queueing for a slot.
  final Duration? elapsed;

  bool get isSuccess => error == null;
}
