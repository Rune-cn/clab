import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:lua_dardo_plus/lua.dart';

import '../models/plugin.dart';

class PluginFetchRequest {
  const PluginFetchRequest({
    required this.id,
    required this.kind,
    this.url,
    this.path,
    this.method = 'GET',
  });

  final String id;
  final String kind;
  final String? url;
  final String? path;
  final String method;

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind,
    if (url != null) 'url': url,
    if (path != null) 'path': path,
    'method': method,
  };
}

class PluginEvalContext {
  const PluginEvalContext({
    required this.model,
    required this.providerId,
    required this.assistantId,
    required this.conversationId,
    required this.userText,
    required this.now,
    this.results = const <String, dynamic>{},
  });

  final String model;
  final String providerId;
  final String assistantId;
  final String conversationId;
  final String userText;
  final DateTime now;
  final Map<String, dynamic> results;

  PluginEvalContext withResults(Map<String, dynamic> next) => PluginEvalContext(
    model: model,
    providerId: providerId,
    assistantId: assistantId,
    conversationId: conversationId,
    userText: userText,
    now: now,
    results: next,
  );
}

class PluginEvalResult {
  const PluginEvalResult({
    this.systemAppend,
    this.systemReplace,
    this.userPrefix,
    this.userSuffix,
    this.params = const <String, double>{},
    this.requests = const <PluginFetchRequest>[],
    this.error,
  });

  final String? systemAppend;
  final String? systemReplace;
  final String? userPrefix;
  final String? userSuffix;
  final Map<String, double> params;
  final List<PluginFetchRequest> requests;
  final String? error;

  static const PluginEvalResult failed = PluginEvalResult(error: 'unknown');
}

class LuaPluginRuntime {
  const LuaPluginRuntime();

  static const Duration timeout = Duration(milliseconds: 1800);

  Future<PluginEvalResult> evaluate({
    required PluginRecord plugin,
    required PluginEvalContext context,
  }) async {
    final payload = <String, dynamic>{
      'script': plugin.script,
      'settings': <String, dynamic>{
        for (final field in plugin.manifest.settings)
          field.key: plugin.valueFor(field.key),
      },
      'ctx': <String, dynamic>{
        'model': context.model,
        'provider_id': context.providerId,
        'assistant_id': context.assistantId,
        'conversation_id': context.conversationId,
        'user_text': context.userText,
        'now': context.now.toIso8601String(),
      },
      'results': context.results,
    };

    final port = ReceivePort();
    final done = Completer<PluginEvalResult>();
    Isolate? isolate;
    try {
      isolate = await Isolate.spawn(
        _evaluateEntry,
        <String, dynamic>{'payload': payload, 'port': port.sendPort},
        onError: port.sendPort,
        onExit: port.sendPort,
        debugName: 'plugin_eval',
      );
      final isolateRef = isolate;
      final subscription = port.listen((message) {
        if (done.isCompleted) return;
        if (message is Map && message['type'] == 'result') {
          done.complete(_decodeResult(message['data']));
          isolateRef.kill(priority: Isolate.immediate);
        } else if (message is Map && message['type'] == 'error') {
          done.complete(
            PluginEvalResult(error: message['message']?.toString() ?? 'error'),
          );
          isolateRef.kill(priority: Isolate.immediate);
        }
      });
      done.future.whenComplete(() {
        subscription.cancel();
        port.close();
      });
      return await done.future.timeout(
        timeout,
        onTimeout: () {
          isolateRef.kill(priority: Isolate.immediate);
          return const PluginEvalResult(error: 'timeout');
        },
      );
    } catch (e) {
      isolate?.kill(priority: Isolate.immediate);
      port.close();
      return PluginEvalResult(error: e.toString());
    }
  }

  static PluginEvalResult _decodeResult(Object? raw) {
    if (raw is! Map) return const PluginEvalResult(error: 'bad_result');
    final params = <String, double>{};
    final rawParams = raw['params'];
    if (rawParams is Map) {
      rawParams.forEach((key, value) {
        if (value is num) params[key.toString()] = value.toDouble();
      });
    }
    final requests = <PluginFetchRequest>[];
    final rawRequests = raw['requests'];
    if (rawRequests is List) {
      for (final entry in rawRequests) {
        if (entry is! Map) continue;
        final id = entry['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        requests.add(
          PluginFetchRequest(
            id: id,
            kind: entry['kind']?.toString() ?? 'http',
            url: entry['url']?.toString(),
            path: entry['path']?.toString(),
            method: (entry['method']?.toString() ?? 'GET').toUpperCase(),
          ),
        );
      }
    }
    return PluginEvalResult(
      systemAppend: raw['system_prompt_append']?.toString(),
      systemReplace: raw['system_prompt_replace']?.toString(),
      userPrefix: raw['user_prefix']?.toString(),
      userSuffix: raw['user_suffix']?.toString(),
      params: params,
      requests: requests,
    );
  }
}

void _evaluateEntry(Map<String, dynamic> message) {
  final port = message['port'] as SendPort;
  final payload = (message['payload'] as Map).cast<String, dynamic>();
  try {
    final result = _runPlugin(payload);
    port.send(<String, dynamic>{'type': 'result', 'data': result});
  } catch (e) {
    port.send(<String, dynamic>{'type': 'error', 'message': e.toString()});
  }
}

Map<String, dynamic> _runPlugin(Map<String, dynamic> payload) {
  final state = LuaState.newState();
  state.openLibs();
  for (final name in const <String>[
    'os',
    'package',
    'io',
    'debug',
    'dofile',
    'loadfile',
    'loadstring',
    'load',
    'require',
  ]) {
    state.getGlobal(name);
    if (state.type(-1) != LuaType.luaNil) {
      state.pushNil();
      state.setGlobal(name);
    }
    state.pop(1);
  }

  state.newTable();
  state.pushString('log');
  state.pushDartFunction((ls) {
    debugPrint('[plugin] ${ls.toStr(1) ?? ''}');
    return 0;
  });
  state.setTable(-3);

  state.pushString('json_decode');
  state.pushDartFunction((ls) {
    final raw = ls.toStr(1);
    if (raw == null) {
      ls.pushNil();
      return 1;
    }
    try {
      _pushValue(ls, jsonDecode(raw));
    } catch (_) {
      ls.pushNil();
    }
    return 1;
  });
  state.setTable(-3);

  state.pushString('settings');
  _pushValue(state, payload['settings']);
  state.setTable(-3);

  state.pushString('ctx');
  _pushValue(state, payload['ctx']);
  state.setTable(-3);

  state.pushString('results');
  _pushValue(state, payload['results']);
  state.setTable(-3);
  state.setGlobal('clab');

  final script = payload['script'] as String? ?? '';
  final status = state.loadString(script);
  if (status != ThreadStatus.luaOk) {
    final message = state.toStr(-1) ?? 'load_failed';
    state.pop(1);
    throw StateError('lua_load_failed: $message');
  }
  final callStatus = state.pCall(0, 0, 0);
  if (callStatus != ThreadStatus.luaOk) {
    final message = state.toStr(-1) ?? 'runtime_error';
    state.pop(1);
    throw StateError('lua_error: $message');
  }

  state.getGlobal('on_request');
  if (state.type(-1) != LuaType.luaFunction) {
    state.pop(1);
    throw StateError('missing_on_request');
  }
  state.newTable();
  final ctx = (payload['ctx'] as Map?) ?? const <String, dynamic>{};
  _setField(state, 'model', ctx['model']);
  _setField(state, 'provider_id', ctx['provider_id']);
  _setField(state, 'assistant_id', ctx['assistant_id']);
  _setField(state, 'conversation_id', ctx['conversation_id']);
  _setField(state, 'user_text', ctx['user_text']);
  _setField(state, 'now', ctx['now']);
  final callResult = state.pCall(1, 1, 0);
  if (callResult != ThreadStatus.luaOk) {
    final message = state.toStr(-1) ?? 'runtime_error';
    state.pop(1);
    throw StateError('lua_error: $message');
  }
  if (state.type(-1) != LuaType.luaTable) {
    state.pop(1);
    throw StateError('on_request_must_return_table');
  }

  final result = <String, dynamic>{};
  result['system_prompt_append'] = _readString(state, 'system_prompt_append');
  result['system_prompt_replace'] = _readString(state, 'system_prompt_replace');
  result['user_prefix'] = _readString(state, 'user_prefix');
  result['user_suffix'] = _readString(state, 'user_suffix');
  result['params'] = _readParams(state);
  result['requests'] = _readRequests(state);
  state.pop(1);
  return result;
}

String? _readString(LuaState state, String key) {
  state.pushString(key);
  state.getTable(-2);
  final value = state.toStr(-1);
  state.pop(1);
  if (value == null || value.trim().isEmpty) return null;
  return value;
}

Map<String, double> _readParams(LuaState state) {
  final params = <String, double>{};
  state.pushString('params');
  state.getTable(-2);
  if (state.type(-1) == LuaType.luaTable) {
    for (final key in const <String>['temperature', 'top_p', 'max_tokens']) {
      state.pushString(key);
      state.getTable(-2);
      if (state.type(-1) == LuaType.luaNumber) {
        params[key] = state.toNumber(-1);
      }
      state.pop(1);
    }
  }
  state.pop(1);
  return params;
}

List<Map<String, dynamic>> _readRequests(LuaState state) {
  final requests = <Map<String, dynamic>>[];
  state.pushString('requests');
  state.getTable(-2);
  if (state.type(-1) == LuaType.luaTable) {
    for (var index = 1; index <= 8; index++) {
      state.pushInteger(index);
      state.getTable(-2);
      if (state.type(-1) != LuaType.luaTable) {
        state.pop(1);
        break;
      }
      final entry = <String, dynamic>{};
      entry['id'] = _readField(state, 'id');
      entry['kind'] = _readField(state, 'kind') ?? 'http';
      entry['url'] = _readField(state, 'url');
      entry['path'] = _readField(state, 'path');
      entry['method'] = _readField(state, 'method');
      state.pop(1);
      requests.add(entry);
    }
  }
  state.pop(1);
  return requests;
}

String? _readField(LuaState state, String key) {
  state.pushString(key);
  state.getTable(-2);
  final value = state.toStr(-1);
  state.pop(1);
  return value;
}

void _setField(LuaState state, String key, Object? value) {
  state.pushString(key);
  _pushValue(state, value);
  state.setTable(-3);
}

void _pushValue(LuaState state, Object? value) {
  if (value == null) {
    state.pushNil();
  } else if (value is bool) {
    state.pushBoolean(value);
  } else if (value is int) {
    state.pushInteger(value);
  } else if (value is num) {
    state.pushNumber(value.toDouble());
  } else if (value is Map) {
    state.newTable();
    value.forEach((key, entry) {
      state.pushString(key.toString());
      _pushValue(state, entry);
      state.setTable(-3);
    });
  } else if (value is List) {
    state.newTable();
    for (var index = 0; index < value.length; index++) {
      state.pushInteger(index + 1);
      _pushValue(state, value[index]);
      state.setTable(-3);
    }
  } else {
    state.pushString(value.toString());
  }
}
