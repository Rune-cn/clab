import 'dart:convert';

import 'subagent_definition.dart';
import 'subagent_service.dart';

/// The built-in `subagent` tool: its schema plus argument handling.
///
/// The tool only translates — arguments in, one [SubagentResult] out — and keeps
/// no state, so repeated or concurrent calls cannot affect each other.
abstract final class SubagentTool {
  SubagentTool._();

  static const String name = 'subagent';

  /// Definition advertised to models on tool-capable requests.
  static Map<String, dynamic> definition() => {
    'type': 'function',
    'function': {
      'name': name,
      'description':
          'Spawn a subagent that works in its own message context and returns '
          'only its final answer. It cannot see this conversation and cannot '
          'ask anything back, so give it a complete, self-contained task. '
          'Delegations are independent: issue several in one turn to split a '
          'job into parallel parts (up to 3 run at once, 120 seconds each).',
      'parameters': {
        'type': 'object',
        'properties': {
          'prompt': {
            'type': 'string',
            'description':
                'The full task for the subagent. It sees nothing else, so '
                'include every fact, constraint and expected output format.',
          },
          'system': {
            'type': 'string',
            'description':
                'Optional role or instructions replacing the default subagent '
                'system prompt.',
          },
          'model': {
            'type': 'string',
            'description':
                'Optional model id for the subagent; defaults to the current '
                'model.',
          },
        },
        'required': ['prompt'],
      },
    },
  };

  /// Whether [definition] applies to one request. Subagents need a real
  /// conversation to attribute the extra request to.
  static bool isAvailable({
    required bool supportsTools,
    required String? conversationId,
  }) => supportsTools && conversationId != null;

  /// Executes one call. Never throws: failures become the JSON error envelope
  /// the built-in tools already use.
  static Future<String> run(
    SubagentService service,
    Map<String, dynamic> args,
  ) async {
    final prompt = args['prompt'];
    if (prompt is! String || prompt.trim().isEmpty) {
      return error(
        code: 'invalid_arguments',
        message: 'prompt must be a non-empty string.',
      );
    }
    final result = await service.run(
      SubagentRequest(
        prompt: prompt,
        systemPrompt: _text(args['system']),
        modelId: _text(args['model']),
      ),
    );
    if (!result.isSuccess) {
      return error(
        code: result.error!.wireName,
        message: result.message ?? 'The subagent failed.',
      );
    }
    return result.text;
  }

  /// Error result shape shared with the other built-in tools.
  static String error({required String code, required String message}) =>
      jsonEncode({
        'type': 'tool_error',
        'error': code,
        'message': message,
        'tool': name,
      });

  static String? _text(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
