import 'package:mcp_client/mcp_client.dart' as mcp;

import 'clab_fetch_server.dart';

/// Build a function-call-friendly tool name (similar to Cherry Studio strategy)
String buildFunctionCallToolName(String serverName, String toolName) {
  String sanitizedServer = serverName.trim().replaceAll('-', '_');
  String sanitizedTool = toolName.trim().replaceAll('-', '_');
  String name = sanitizedTool;
  if (!sanitizedTool.contains(
    sanitizedServer.substring(0, sanitizedServer.length.clamp(0, 7)),
  )) {
    final head = sanitizedServer.length >= 7
        ? sanitizedServer.substring(0, 7)
        : sanitizedServer;
    name =
        '${head.isNotEmpty ? head : ''}-${sanitizedTool.isNotEmpty ? sanitizedTool : ''}';
  }
  name = name.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  if (!RegExp(r'^[a-zA-Z]').hasMatch(name)) {
    name = 'tool-$name';
  }
  name = name.replaceAll(RegExp(r'[_-]{2,}'), '_');
  if (name.length > 63) {
    name = name.substring(0, 63);
  }
  if (name.endsWith('_') || name.endsWith('-')) {
    name = name.substring(0, name.length - 1);
  }
  return name;
}

/// Start the in-memory @clab/fetch MCP server and connect a client to it.
/// Returns the connected client and a stop() to dispose both ends.
Future<({mcp.Client client, Future<void> Function() stop})>
startClabFetchMcpInMemory() async {
  final server = ClabFetchServerEngine();
  final transport = ClabInMemoryClientTransport(server);

  final client = mcp.McpClient.createClient(
    mcp.McpClient.simpleConfig(name: 'clab App', version: '1.0.0'),
  );
  await client.connect(transport);

  return (
    client: client,
    stop: () async {
      try {
        client.disconnect();
      } catch (_) {}
      try {
        transport.close();
      } catch (_) {}
    },
  );
}

/// List tools from the connected in-memory client and optionally map to stable ids.
Future<List<(mcp.Tool tool, String id)>> listClabFetchTools(
  mcp.Client client,
) async {
  final tools = await client.listTools();
  const serverName = '@clab/fetch';
  return tools
      .map((t) => (t, buildFunctionCallToolName(serverName, t.name)))
      .toList(growable: false);
}

/// Fetch a URL through the in-memory tool with bounded output.
Future<mcp.CallToolResult> callClabFetchTool(
  mcp.Client client, {
  required String url,
  String? method,
  Object? body,
  Map<String, String>? headers,
  int? maxLength,
  int? startIndex,
  bool raw = false,
}) async {
  final result = await client.callTool('clab_fetch', {
    'url': url,
    if (method != null && method.isNotEmpty) 'method': method,
    if (body != null) 'body': body,
    if (headers != null && headers.isNotEmpty) 'headers': headers,
    if (maxLength != null) 'max_length': maxLength,
    if (startIndex != null) 'start_index': startIndex,
    if (raw) 'raw': true,
  });
  return result;
}
