#!/usr/bin/env node
// @clab/node-host - a minimal MCP stdio server that boots cordis-style plugins.
//
// Framing: newline-delimited JSON-RPC 2.0 on stdin/stdout, the same protocol
// WorkspaceStdioTransport already speaks. stdout carries protocol frames only,
// so every log line (host or plugin) is redirected to stderr.
//
// Plugin contract, deliberately small so it can grow:
//
//   plugins.json
//     { "plugins": [
//         { "id": "notes", "entry": "./notes/index.mjs",
//           "enabled": true, "config": { "dir": "/root/notes" } }
//       ] }
//
//   entry module      export async function apply(ctx) { ... }
//                     (or a default-exported async function taking ctx)
//
//   ctx.plugin        { id, dir, entry, config }
//   ctx.log(...)      stderr log, prefixed with the plugin id
//   ctx.warn(...)     stderr warning, prefixed with the plugin id
//   ctx.tool(name, schema, handler)
//       name      string, unique across every loaded plugin
//       schema    JSON Schema object; type defaults to "object", and
//                 schema.description is exposed as the tool description
//       handler   async (args, call) => result
//                 args  the MCP tool arguments object (never null)
//                 call  { name, pluginId, log }
//                 result may be a string, any JSON value, or an MCP-shaped
//                 { content: [...], isError? } object
//
//   ctx.prompt.append(text)            one static system-prompt fragment
//   ctx.prompt.register(fn)            fn(ctx) -> string | string[]
//   ctx.slot.register(slotId, entry)   entry is a string or
//                                      { text, icon?, order? }, where text may be
//                                      a function of ctx returning a string
//   ctx.effect(dispose) / ctx.on('dispose', dispose)
//                                      cleanup runs when the host shuts down
//
//   The app reads those contributions through two host tools:
//     prompt_contributions { model, provider_id, assistant_id, conversation_id, user_text }
//     slots_list          { slot_id?, model, assistant_id, conversation_id }
//
//   FUTURE: ctx.llm is reserved for the model bridge. It stays undefined until
//   that lands so a plugin can detect its absence instead of crashing.
//
// One plugin failing to import, or one tool throwing, must never take the host
// down: import failures are recorded for the host_status tool and tool errors
// come back as isError results.

import { existsSync } from 'node:fs';
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { createInterface } from 'node:readline';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HOST_DIR = path.dirname(fileURLToPath(import.meta.url));
const CONFIG_PATH = process.env.CLAB_PLUGIN_HOST_CONFIG || path.join(HOST_DIR, 'plugins.json');
const SERVER_INFO = { name: '@clab/node-host', version: '0.2.0' };
const DEFAULT_PROTOCOL_VERSION = '2024-11-05';
const SUPPORTED_PROTOCOL_VERSIONS = ['2024-11-05', '2025-03-26', '2025-06-18'];

function log(level, ...args) {
  process.stderr.write('[clab-node-host] ' + level + ' ' + args.map((arg) => String(arg)).join(' ') + '\n');
}

// stdout is the JSON-RPC channel: a plugin calling console.log() would corrupt
// the stream, so every console sink is pointed at stderr before loading.
for (const level of ['log', 'info', 'debug', 'trace']) {
  console[level] = (...args) => log(level, ...args);
}

// name -> { name, description, inputSchema, handler, pluginId }
const tools = new Map();
// Manifest and plugin load failures, surfaced by the host_status tool.
const loadErrors = [];
// Prompt fragments and UI slot entries contributed by plugins, plus the
// disposers registered through ctx.effect / ctx.on.
const prompts = [];
const slots = [];
const cleanups = [];

function toolList() {
  return Array.from(tools.values(), (tool) => ({
    name: tool.name,
    description: tool.description,
    inputSchema: tool.inputSchema,
  }));
}

function toolOwners() {
  const out = {};
  for (const [name, tool] of tools) {
    if (tool.pluginId === SERVER_INFO.name) continue;
    out[name] = tool.pluginId;
  }
  return out;
}

function registerTool(pluginId, name, schema, handler) {
  if (typeof name !== 'string' || name.length === 0) {
    throw new TypeError('ctx.tool(name, schema, handler): name must be a non-empty string');
  }
  if (typeof handler !== 'function') {
    throw new TypeError('ctx.tool(' + name + '): handler must be a function');
  }
  const existing = tools.get(name);
  if (existing) {
    throw new Error('tool "' + name + '" is already registered by plugin ' + existing.pluginId);
  }
  const declared = schema && typeof schema === 'object' ? schema : {};
  const inputSchema = declared.type === 'object'
    ? declared
    : Object.assign({ type: 'object', properties: {} }, declared);
  tools.set(name, {
    name,
    description: typeof declared.description === 'string' ? declared.description : 'Plugin tool ' + name,
    inputSchema,
    handler,
    pluginId,
  });
}

function createContext(plugin) {
  return {
    plugin: {
      id: plugin.id,
      dir: path.dirname(plugin.entry),
      entry: plugin.entry,
      config: plugin.config,
    },
    log: (...args) => log('info', '[' + plugin.id + ']', ...args),
    warn: (...args) => log('warn', '[' + plugin.id + ']', ...args),
    tool: (name, schema, handler) => registerTool(plugin.id, name, schema, handler),
    prompt: {
      append: (text) => {
        if (typeof text !== 'string' || text.trim().length === 0) {
          throw new TypeError('ctx.prompt.append(text): text must be a non-empty string');
        }
        prompts.push({ pluginId: plugin.id, text });
      },
      register: (handler) => {
        if (typeof handler !== 'function') {
          throw new TypeError('ctx.prompt.register(fn): fn must be a function');
        }
        prompts.push({ pluginId: plugin.id, handler });
      },
    },
    slot: {
      register: (slotId, entry) => registerSlot(plugin.id, slotId, entry),
    },
    effect: (dispose) => {
      if (typeof dispose === 'function') cleanups.push(dispose);
    },
    on: (event, handler) => {
      if (event === 'dispose' && typeof handler === 'function') cleanups.push(handler);
    },
    // FUTURE: filled in by the model bridge.
    llm: undefined,
  };
}

const SLOT_TONES = new Set(['neutral', 'info', 'success', 'warning', 'danger']);

function slotTone(value) {
  return typeof value === 'string' && SLOT_TONES.has(value) ? value : 'neutral';
}

function nonEmptyText(value) {
  if (typeof value !== 'string') return undefined;
  return value.trim().length > 0 ? value : undefined;
}

function registerSlot(pluginId, slotId, entry) {
  if (typeof slotId !== 'string' || slotId.length === 0) {
    throw new TypeError('ctx.slot.register(slotId, entry): slotId must be a non-empty string');
  }
  const declared = typeof entry === 'string'
    ? { text: entry }
    : typeof entry === 'function'
      ? { text: entry }
      : entry;
  if (!declared || typeof declared !== 'object') {
    throw new TypeError('ctx.slot.register(' + slotId + '): entry must be a string, a function or an object');
  }
  const handler = typeof declared.text === 'function' ? declared.text : null;
  const text = nonEmptyText(declared.text);
  const title = nonEmptyText(declared.title);
  const subtitle = nonEmptyText(declared.subtitle);
  if (!handler && !text && !title && !subtitle) {
    throw new TypeError('ctx.slot.register(' + slotId + '): entry needs text, title or subtitle');
  }
  slots.push({
    pluginId,
    slotId,
    text,
    title,
    subtitle,
    handler,
    kind: declared.kind === 'card' ? 'card' : 'text',
    icon: nonEmptyText(declared.icon),
    tone: slotTone(declared.tone),
    order: Number.isFinite(declared.order) ? declared.order : 0,
  });
}

// One registered entry plus one value it produced become one slot row. A
// string value is a plain text row; an object may instead describe a small
// card, which is how a JavaScript plugin composes something richer than a
// line of text without shipping Flutter code.
function slotRow(entry, value) {
  if (typeof value === 'string') {
    const text = value.trim();
    if (text.length === 0) return null;
    return {
      kind: entry.kind,
      text,
      title: entry.kind === 'card' ? text : undefined,
      subtitle: entry.kind === 'card' ? entry.subtitle : undefined,
      icon: entry.icon,
      tone: entry.tone,
      order: entry.order,
    };
  }
  if (!value || typeof value !== 'object') return null;
  const text = nonEmptyText(value.text);
  const title = nonEmptyText(value.title);
  const subtitle = nonEmptyText(value.subtitle);
  if (!text && !title && !subtitle) return null;
  const kind = value.kind === 'card' || entry.kind === 'card' || (!text && title) ? 'card' : 'text';
  return {
    kind,
    text: text ?? title,
    title: title ?? text,
    subtitle,
    icon: nonEmptyText(value.icon) ?? entry.icon,
    tone: value.tone === undefined ? entry.tone : slotTone(value.tone),
    order: Number.isFinite(value.order) ? value.order : entry.order,
  };
}

function requestContext(args) {
  const source = args && typeof args === 'object' ? args : {};
  const read = (key) => (typeof source[key] === 'string' ? source[key] : '');
  return {
    model: read('model'),
    providerId: read('provider_id'),
    assistantId: read('assistant_id'),
    conversationId: read('conversation_id'),
    userText: read('user_text'),
    now: new Date().toISOString(),
  };
}

// The manifest may carry the user's per-assistant selection; null means it does
// not, and every loaded plugin then contributes everywhere.
let activation = null;

function hasKey(object, key) {
  return Object.prototype.hasOwnProperty.call(object, key);
}

// Mirrors the app: an assistant's own selection wins, otherwise the global
// selection applies. An empty set means nothing is selected for that scope.
function activePluginIds(assistantId) {
  if (!activation) return null;
  const key = typeof assistantId === 'string' && assistantId && hasKey(activation, assistantId)
    ? assistantId
    : '__global__';
  if (!hasKey(activation, key)) return new Set();
  const ids = activation[key];
  return new Set(Array.isArray(ids) ? ids.filter((id) => typeof id === 'string') : []);
}

function collectText(value) {
  const list = Array.isArray(value) ? value : [value];
  return list.filter((each) => typeof each === 'string' && each.trim().length > 0);
}

async function promptContributions(args) {
  const ctx = requestContext(args);
  const active = activePluginIds(args && args.assistant_id);
  const items = [];
  const errors = [];
  for (const entry of prompts) {
    if (active && !active.has(entry.pluginId)) continue;
    try {
      const value = entry.text !== undefined ? entry.text : await entry.handler(ctx);
      for (const text of collectText(value)) items.push({ plugin_id: entry.pluginId, text });
    } catch (error) {
      errors.push({ plugin_id: entry.pluginId, error: describeError(error) });
      log('error', '[' + entry.pluginId + '] prompt contributor failed: ' + describeError(error));
    }
  }
  return {
    system_append: items.map((each) => each.text).join('\n\n'),
    items,
    errors,
    tool_owners: toolOwners(),
  };
}

async function slotEntries(args) {
  const ctx = requestContext(args);
  const wanted = args && typeof args.slot_id === 'string' && args.slot_id ? args.slot_id : null;
  const active = activePluginIds(args && args.assistant_id);
  const out = [];
  const errors = [];
  for (const entry of slots) {
    if (wanted && entry.slotId !== wanted) continue;
    if (active && !active.has(entry.pluginId)) continue;
    try {
      // A static entry may describe a card instead of a line of text, so the
      // declaration itself is the value when no handler produced one.
      const value = entry.handler
        ? await entry.handler(ctx)
        : entry.text !== undefined
          ? entry.text
          : entry;
      const list = Array.isArray(value) ? value : [value];
      for (const each of list) {
        const row = slotRow(entry, each);
        if (!row) continue;
        out.push({ plugin_id: entry.pluginId, slot_id: entry.slotId, ...row });
      }
    } catch (error) {
      errors.push({ plugin_id: entry.pluginId, error: describeError(error) });
      log('error', '[' + entry.pluginId + '] slot ' + entry.slotId + ' failed: ' + describeError(error));
    }
  }
  out.sort((a, b) => a.order - b.order);
  return { slots: out, errors };
}

async function runCleanups() {
  for (const dispose of cleanups.reverse()) {
    try {
      await dispose();
    } catch (error) {
      log('warn', 'cleanup failed: ' + describeError(error));
    }
  }
  cleanups.length = 0;
}

function describeError(error) {
  if (error && error.message) return String(error.message);
  return String(error);
}

async function loadPlugins() {
  let raw;
  try {
    raw = await readFile(CONFIG_PATH, 'utf8');
  } catch (error) {
    if (error && error.code === 'ENOENT') {
      log('info', 'no plugin manifest at ' + CONFIG_PATH + '; starting with no plugin tools');
      return;
    }
    loadErrors.push({ id: '(manifest)', error: String(error) });
    log('error', 'cannot read ' + CONFIG_PATH + ': ' + describeError(error));
    return;
  }

  let manifest;
  try {
    manifest = JSON.parse(raw);
  } catch (error) {
    loadErrors.push({ id: '(manifest)', error: String(error) });
    log('error', 'invalid JSON in ' + CONFIG_PATH + ': ' + describeError(error));
    return;
  }

  const entries = Array.isArray(manifest)
    ? manifest
    : Array.isArray(manifest && manifest.plugins)
      ? manifest.plugins
      : [];

  activation =
    manifest && !Array.isArray(manifest) && manifest.activation && typeof manifest.activation === 'object'
      ? manifest.activation
      : null;

  for (let index = 0; index < entries.length; index += 1) {
    const item = entries[index];
    const id = item && typeof item.id === 'string' && item.id ? item.id : 'plugin-' + index;
    if (item && item.enabled === false) {
      log('info', '[' + id + '] disabled in ' + CONFIG_PATH);
      continue;
    }
    try {
      const declared = typeof item === 'string' ? { entry: item } : item || {};
      if (typeof declared.entry !== 'string' || declared.entry.length === 0) {
        throw new Error('missing "entry"');
      }
      const entry = path.resolve(path.dirname(CONFIG_PATH), declared.entry);
      if (!existsSync(entry)) throw new Error('entry not found: ' + entry);
      const loaded = await import(pathToFileURL(entry).href);
      const apply = typeof loaded.apply === 'function'
        ? loaded.apply
        : typeof loaded.default === 'function'
          ? loaded.default
          : null;
      if (!apply) throw new Error('plugin must export apply(ctx)');
      await apply(createContext({ id, entry, config: declared.config || {} }));
      log('info', '[' + id + '] loaded ' + entry);
    } catch (error) {
      const detail = error && error.stack ? String(error.stack) : String(error);
      loadErrors.push({ id, error: detail });
      log('error', '[' + id + '] failed to load: ' + describeError(error));
    }
  }
}

registerTool('@clab/node-host', 'host_status', {
  type: 'object',
  properties: {},
  description: 'Report the plugin manifest path, the loaded tools and any plugin load failures.',
}, async () => ({
  host: SERVER_INFO,
  node: process.version,
  hostDir: HOST_DIR,
  configPath: CONFIG_PATH,
  tools: Array.from(tools.keys()),
  tool_owners: toolOwners(),
  prompts: prompts.length,
  slots: slots.length,
  loadErrors,
}));

registerTool('@clab/node-host', 'prompt_contributions', {
  type: 'object',
  properties: {
    model: { type: 'string' },
    provider_id: { type: 'string' },
    assistant_id: { type: 'string' },
    conversation_id: { type: 'string' },
    user_text: { type: 'string' },
  },
  description: 'Collect the system-prompt fragments that loaded plugins contribute to one request.',
}, async (args) => promptContributions(args));

registerTool('@clab/node-host', 'slots_list', {
  type: 'object',
  properties: {
    slot_id: { type: 'string' },
    model: { type: 'string' },
    assistant_id: { type: 'string' },
    conversation_id: { type: 'string' },
  },
  description: 'List the UI slot entries that loaded plugins contribute.',
}, async (args) => slotEntries(args));

function toToolResult(value) {
  if (value && typeof value === 'object' && Array.isArray(value.content)) return value;
  const text = typeof value === 'string' ? value : JSON.stringify(value === undefined ? null : value, null, 2);
  return { content: [{ type: 'text', text }] };
}

async function callTool(params) {
  const name = params && typeof params.name === 'string' ? params.name : '';
  const tool = tools.get(name);
  if (!tool) {
    return { content: [{ type: 'text', text: 'Unknown tool: ' + name }], isError: true };
  }
  const args = params && params.arguments && typeof params.arguments === 'object' ? params.arguments : {};
  try {
    const result = await tool.handler(args, {
      name,
      pluginId: tool.pluginId,
      log: (...rest) => log('info', '[' + tool.pluginId + ']', ...rest),
    });
    return toToolResult(result);
  } catch (error) {
    // The stack stays in the host log; the model only needs the message.
    log('error', 'tool ' + name + ' failed: ' + (error && error.stack ? String(error.stack) : String(error)));
    return { content: [{ type: 'text', text: 'Tool ' + name + ' failed: ' + describeError(error) }], isError: true };
  }
}

function respond(id, result) {
  return { jsonrpc: '2.0', id, result };
}

function fail(id, code, message) {
  return { jsonrpc: '2.0', id: id === undefined ? null : id, error: { code, message } };
}

function negotiateProtocolVersion(requested) {
  return SUPPORTED_PROTOCOL_VERSIONS.includes(requested) ? requested : DEFAULT_PROTOCOL_VERSION;
}

async function handle(message) {
  if (!message || typeof message !== 'object' || typeof message.method !== 'string') {
    return fail(message && message.id, -32600, 'Invalid Request');
  }
  const { id, method, params } = message;
  const notification = id === undefined || id === null;
  try {
    switch (method) {
      case 'initialize':
        return respond(id, {
          protocolVersion: negotiateProtocolVersion(params && params.protocolVersion),
          capabilities: { tools: { listChanged: false } },
          serverInfo: SERVER_INFO,
          instructions: 'Tools contributed by clab workspace plugins.',
        });
      case 'ping':
        return respond(id, {});
      case 'tools/list':
        return respond(id, { tools: toolList() });
      case 'tools/call':
        return respond(id, await callTool(params));
      case 'resources/list':
        return respond(id, { resources: [], resourceTemplates: [] });
      case 'prompts/list':
        return respond(id, { prompts: [] });
      case 'shutdown':
        await runCleanups();
        return respond(id, null);
      default:
        if (method.startsWith('notifications/')) {
          return null;
        }
        if (notification) {
          log('warn', 'ignoring unknown notification ' + method);
          return null;
        }
        return fail(id, -32601, 'Method not found: ' + method);
    }
  } catch (error) {
    if (notification) {
      log('error', method + ' notification failed: ' + describeError(error));
      return null;
    }
    return fail(id, -32603, describeError(error));
  }
}

function write(message) {
  process.stdout.write(JSON.stringify(message) + '\n');
}

async function main() {
  await loadPlugins();
  const lines = createInterface({ input: process.stdin, crlfDelay: Infinity });
  let queue = Promise.resolve();
  lines.on('line', (line) => {
    const trimmed = line.trim();
    if (trimmed.length === 0) return;
    queue = queue.then(async () => {
      let message;
      try {
        message = JSON.parse(trimmed);
      } catch (error) {
        write(fail(null, -32700, 'Parse error: ' + describeError(error)));
        return;
      }
      if (Array.isArray(message)) {
        const replies = [];
        for (const each of message) {
          const reply = await handle(each);
          if (reply) replies.push(reply);
        }
        if (replies.length > 0) write(replies);
        return;
      }
      const reply = await handle(message);
      if (reply) write(reply);
    }).catch((error) => {
      log('error', 'dispatch failed: ' + describeError(error));
    });
  });
  lines.on('close', () => {
    queue.then(() => process.exit(0), () => process.exit(0));
  });
}

main().catch((error) => {
  log('error', 'fatal: ' + describeError(error));
  process.exit(1);
});
