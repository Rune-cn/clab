import 'package:flutter_test/flutter_test.dart';
import 'package:mcp_client/mcp_client.dart' as mcp;

import 'package:Kelivo/core/services/node/plugin_host_bridge.dart';

mcp.CallToolResult _text(String body) {
  return mcp.CallToolResult([mcp.TextContent(text: body)]);
}

PluginHostBridge _bridge(
  Future<mcp.CallToolResult?> Function(
    String serverId,
    String tool,
    Map<String, dynamic> args,
  ) invoke, {
  bool available = true,
}) {
  return PluginHostBridge(
    invoke: invoke,
    isAvailable: (_) => available,
  );
}

void main() {
  group('tool owners', () {
    test('prompt contributions carry the host tool owners', () async {
      final bridge = _bridge((serverId, tool, args) async {
        return _text(
          '{"system_append":"x","items":[],"tool_owners":{"search":"js-search","echo":"demo"}}',
        );
      });

      await bridge.promptContributions(userText: 'hello');

      expect(PluginHostBridge.toolOwners, <String, String>{
        'search': 'js-search',
        'echo': 'demo',
      });
    });

    test('an unreachable host clears the owners instead of keeping them', () async {
      final first = _bridge((serverId, tool, args) async {
        return _text('{"tool_owners":{"search":"js-search"}}');
      });
      await first.promptContributions(userText: 'hello');
      expect(PluginHostBridge.toolOwners, isNotEmpty);

      final gone = _bridge((serverId, tool, args) async => null);
      expect(await gone.promptContributions(userText: 'hello'), '');
      expect(PluginHostBridge.toolOwners, isEmpty);
    });
  });

  group('prompt contributions', () {
    test('returns the trimmed system append sent by the host', () async {
      String? seenTool;
      Map<String, dynamic>? seenArgs;
      final bridge = _bridge((serverId, tool, args) async {
        seenTool = tool;
        seenArgs = args;
        return _text('{"system_append":"  Always answer in Chinese.  ","items":[]}');
      });

      final text = await bridge.promptContributions(
        userText: 'hello',
        model: 'deepseek-chat',
        assistantId: 'a1',
      );

      expect(text, 'Always answer in Chinese.');
      expect(seenTool, PluginHostBridge.promptTool);
      expect(seenArgs?['user_text'], 'hello');
      expect(seenArgs?['model'], 'deepseek-chat');
      expect(seenArgs?['assistant_id'], 'a1');
    });

    test('stays empty when the host is not available', () async {
      var calls = 0;
      final bridge = _bridge((serverId, tool, args) async {
        calls++;
        return _text('{"system_append":"ignored"}');
      }, available: false);

      expect(await bridge.promptContributions(userText: 'x'), '');
      expect(calls, 0);
    });

    test('stays empty on an error result or malformed payload', () async {
      final failing = _bridge((serverId, tool, args) async {
        return mcp.CallToolResult(
          [const mcp.TextContent(text: '{"system_append":"ignored"}')],
          isError: true,
        );
      });
      expect(await failing.promptContributions(userText: 'x'), '');

      final malformed = _bridge((serverId, tool, args) async {
        return _text('not json');
      });
      expect(await malformed.promptContributions(userText: 'x'), '');
    });
  });

  group('slot entries', () {
    test('parses entries and drops malformed rows', () async {
      final bridge = _bridge((serverId, tool, args) async {
        expect(tool, PluginHostBridge.slotsTool);
        expect(args['slot_id'], 'conversation.composer.dock');
        return _text(
          '{"slots":['
          '{"plugin_id":"p1","slot_id":"conversation.composer.dock","text":" draft helper ","order":2,"icon":"*"},'
          '{"plugin_id":"p2","slot_id":"conversation.composer.dock","text":"","order":1},'
          '{"plugin_id":"p3","text":"missing slot"},'
          '{"slot_id":"x","text":"missing plugin"},'
          '"garbage"'
          '],"errors":[]}',
        );
      });

      final slots = await bridge.slots(slotId: 'conversation.composer.dock');

      expect(slots, hasLength(1));
      expect(slots.single.pluginId, 'p1');
      expect(slots.single.text, 'draft helper');
      expect(slots.single.icon, '*');
      expect(slots.single.order, 2);
    });

    test('keeps the card descriptor a plugin composes', () async {
      final bridge = _bridge((serverId, tool, args) async {
        return _text(
          '{"slots":['
          '{"plugin_id":"p1","slot_id":"s","kind":"card","text":"Limit reached",'
          '"title":"Limit reached","subtitle":"Three of three drafts used.",'
          '"tone":"warning","icon":"!","order":1},'
          '{"plugin_id":"p2","slot_id":"s","title":"Title only","tone":"chartreuse"},'
          '{"plugin_id":"p3","slot_id":"s","kind":"card","subtitle":"Subtitle only"}'
          '],"errors":[]}',
        );
      });

      final slots = await bridge.slots(slotId: 's');

      expect(slots, hasLength(3));
      expect(slots[0].isCard, isTrue);
      expect(slots[0].title, 'Limit reached');
      expect(slots[0].subtitle, 'Three of three drafts used.');
      expect(slots[0].tone, HostSlotEntry.toneWarning);
      expect(slots[0].icon, '!');
      // A card without a body still needs a line to show.
      expect(slots[1].text, 'Title only');
      expect(slots[1].isCard, isFalse);
      expect(slots[1].tone, HostSlotEntry.toneNeutral);
      expect(slots[2].text, 'Subtitle only');
    });

    test('returns an empty list when the payload has no slots', () async {
      final bridge = _bridge((serverId, tool, args) async {
        return _text('{"slots":"nope"}');
      });
      expect(await bridge.slots(), isEmpty);
    });
  });
}
