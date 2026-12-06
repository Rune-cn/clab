import 'package:Kelivo/core/models/plugin.dart';
import 'package:Kelivo/core/plugins/lua_plugin_runtime.dart';
import 'package:Kelivo/core/plugins/plugin_request_executor.dart';
import 'package:flutter_test/flutter_test.dart';

const manifest = PluginManifest(
  id: 'test',
  name: 'Test',
  permissions: [PluginPermission.network, PluginPermission.files],
  allowedHosts: ['api.example.org', '.example.net'],
);

void main() {
  test('network requests are denied without the user grant', () async {
    final results = await PluginRequestExecutor.run(
      manifest: manifest,
      granted: const <PluginPermission>{},
      requests: const [
        PluginFetchRequest(id: 'r', kind: 'http', url: 'https://api.example.org/x'),
      ],
    );
    expect(results['r']['error'], 'permission_denied');
  });

  test('file reads are denied without the user grant', () async {
    final results = await PluginRequestExecutor.run(
      manifest: manifest,
      granted: const <PluginPermission>{},
      requests: const [PluginFetchRequest(id: 'f', kind: 'file', path: 'a.txt')],
    );
    expect(results['f']['error'], 'permission_denied');
  });

  test('hosts outside the allow list never leave the device', () async {
    final results = await PluginRequestExecutor.run(
      manifest: manifest,
      granted: const {PluginPermission.network},
      requests: const [
        PluginFetchRequest(id: 'r', kind: 'http', url: 'https://evil.example.com/x'),
      ],
    );
    expect(results['r']['error'], 'host_not_allowed');
  });

  test('non-http schemes are rejected', () async {
    final results = await PluginRequestExecutor.run(
      manifest: manifest,
      granted: const {PluginPermission.network},
      requests: const [
        PluginFetchRequest(id: 'r', kind: 'http', url: 'ftp://api.example.org/x'),
      ],
    );
    expect(results['r']['error'], 'bad_url');
  });

  test('empty file paths are rejected before touching the sandbox root', () async {
    final results = await PluginRequestExecutor.run(
      manifest: manifest,
      granted: const {PluginPermission.files},
      requests: const [PluginFetchRequest(id: 'f', kind: 'file', path: '   ')],
    );
    expect(results['f']['error'], 'bad_path');
  });
}
