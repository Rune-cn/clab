# Plugins

clab plugins are packages, not scripts pasted into settings. A package owns its
manifest, its translations, its icon, its detail document and its optional
tools and slot contributions; the app installs it, the user enables it per
assistant, and two runtimes execute the parts that need code.

## 1. Two runtimes

| Runtime | What runs | Where it lives | Needs |
| --- | --- | --- | --- |
| Lua (in-app) | `main.lua` with `on_request` | app memory, sandboxed isolate | nothing |
| JavaScript (workspace node host) | `index.js` with `apply(ctx, config)` | the workspace rootfs | the workspace Node runtime plus the `@clab/node-host` MCP server |

Both kinds share the same package format, activation rules and settings UI.
`PluginRecord.runsInNodeHost` is true when the package ships a `.js`, `.mjs`
or `.cjs` entry; the Plugins page shows a banner when such a package is
enabled but the runtime or the `@clab/node-host` server is missing, and the
banner's button turns the server on or starts the runtime install.

## 2. Package layout

```
my-plugin/
  plugin.json          # clab manifest (optional when package.json exists)
  package.json         # DSH-style bundle manifest
  main.lua             # Lua entry (default entry when none is declared)
  index.js             # JavaScript entry for the node host
  locale/en.json       # meta.title / meta.description / meta.detail
  locale/zh.json
  icon.svg             # or icon.png / .jpeg / .webp
  docs/DETAIL.md       # detail document (exactly one image line)
  docs/preview.svg
  LICENSE
```

A `.clabplugin` file is a zip of this directory; the same zip is what the
registry serves and what export writes.

### package.json

```json
{
  "name": "my-plugin",
  "version": "1.0.0",
  "description": "...",
  "icon": "icon.svg",
  "exports": {
    ".": "./index.js",
    "./icon": "./icon.svg",
    "./locale/*.json": "./locale/*.json"
  },
  "clab": {
    "permissions": ["network"],
    "allowedHosts": ["api.example.com", ".example.org"],
    "settings": [
      { "key": "endpoint", "type": "text", "label": "Endpoint",
        "default": "https://api.example.com/v1" }
    ]
  },
  "files": ["index.js", "locale/en.json", "locale/zh.json", "icon.svg"]
}
```

`dsh.bundle` is accepted as an alias of `clab.bundle`. A top-level `icon`
wins over `exports["./icon"]`. `exports["*"]` style wildcards are matched the
same way DSH matches them (`./locale/*.json`).

### plugin.json

```json
{
  "schemaVersion": 1,
  "id": "my-plugin",
  "name": "My plugin",
  "version": "1.0.0",
  "description": "Adds a clock line to the prompt.",
  "author": "you",
  "entry": "main.lua",
  "permissions": ["network"],
  "allowedHosts": ["api.example.com"],
  "disabledByDefault": false,
  "settings": [ ... ],
  "locales": { "en": { "title": "My plugin", "description": "..." } }
}
```

`id` must match `^[A-Za-z0-9][A-Za-z0-9._-]*$` and is the stable identity: it
names the storage record, the assistant activation list, the tool prefix and
the host directory `plugins/<id>/`.

## 3. Settings fields

`settings` entries render in the plugin detail page and reach the script as
`clab.settings.<key>` (Lua) or `config.<key>` (JS); `clab.ctx` mirrors the
`ctx` table below.

| type | value in scripts | notes |
| --- | --- | --- |
| `text` | string | single line |
| `textarea` | string | multi line |
| `toggle` | boolean | |
| `select` | string | requires `options: [{value,label}]` |
| `number` | number | |
| `slider` | number | `min`/`max` (defaults 0..1), 1-100 divisions in the UI |

Every field needs a unique `key`; `label` falls back to the key, `default`
is used until the user edits the field.

## 4. Localization and the detail document

`locale/<lang>.json` carries `meta.title`, `meta.description` and optionally
`meta.detail`. Lookup walks `languageChain`: exact tag (`zh-Hant`), the same
tag with `-`/`_` swapped, the base language (`zh`), then `en`; finally the
manifest `name`/`description`.

`meta.detail` is a package-relative path, `/`-separated, ending in `.md` or
`.markdown`. Rules copied from DSH because they keep store pages honest:

- the document contains **exactly one image line** (`![alt](preview.svg)`);
- the image sits next to the document and may be svg/png/jpeg/webp;
- language variants are mutually exclusive (one document per language);
- a declared but missing document is an error, not a fallback to README;
- without `meta.detail`, `README.md` is shown;
- detail document ≤ 1 MiB, image ≤ 5 MiB, icon ≤ 256 KiB.

Detail images may be inline SVG (`width="640" height="300"
viewBox="0 0 640 300"`, no `font`/`script`/`text`/`style`/`foreignObject`, no
external references) or a base64 raster; both must stay readable in light and
dark themes.

## 5. Lua runtime

```lua
function on_request(ctx)
  return {
    system_prompt_append = 'Today is ' .. ctx.now,
    user_prefix = '[persona] ',
    user_suffix = '',
  }
end
```

`ctx` exposes `model`, `provider_id`, `assistant_id`, `conversation_id`,
`user_text`, `now`. The returned table may also set:

| key | effect |
| --- | --- |
| `system_prompt_append` | appended to the system message |
| `system_prompt_replace` | replaces the system message entirely |
| `user_prefix` / `user_suffix` | wrap the last user message |
| `params` | parsed (temperature/top_p/max_tokens), **not applied yet** |
| `requests` | host I/O, see below |

Globals `os`, `io`, `package`, `debug`, `require`, `dofile`, `loadfile` and
`load` are nil inside the sandbox; `clab.log`, `clab.json_decode`,
`clab.settings` and `clab.ctx` replace them. Evaluation runs in its own
isolate with a 1800 ms budget; a loop that never returns yields the error
`timeout`.

### Host I/O uses two passes

Lua cannot await, so a plugin that needs the network or a file returns
requests instead of performing them:

```lua
function on_request(ctx)
  local previous = clab.results and clab.results.price
  if not previous then
    return { requests = {
      { id = 'price', kind = 'http', url = 'https://api.example.com/price', method = 'GET' },
    } }
  end
  return { system_prompt_append = 'price: ' .. tostring(previous.body) }
end
```

The host runs the requests, then evaluates the script a second time with
`clab.results[<id>]` = `{status, body}` (http) or `{status, body}`/`{error}`
(file). Limits: 8 s per http request, 256 KiB response body, 1 MiB file
read; files resolve under the app documents directory only, and
`../` escapes answer `path_outside_root`.

## 6. JavaScript runtime

```js
export default function apply(ctx, config) {
  ctx.prompt.append('Answer in ' + (config.language || 'English'));
  ctx.slot.register('conversation.composer.dock', () => 'clab is ready');
  ctx.tool('lookup', {
    description: 'Look up a value',
    properties: { key: { type: 'string' } },
  }, async ({ key }) => ({ content: String(key) }));
  ctx.effect(() => () => { /* released on unload */ });
}
```

`ctx` provides `plugin {id, dir, entry, config}`, `log`, `warn`, `prompt.append`,
`prompt.register(fn)`, `slot.register(id, fn)`, `tool(name, schema, handler)`,
`effect(fn)` and `on(event, fn)`; disposers run when the host unloads the
plugin. Registered tools appear as `plugin_<pluginId>_<tool>` and are served
by the `@clab/node-host` MCP server; Lua packages that declare `tools` are
served by `@clab/plugin-tools`.

Known slot ids: `conversation.composer.dock`, `conversation.message.footer`,
`home.banner`. A registration returns one value or an array of them, and a
function receives the request context (`model`, `providerId`, `assistantId`,
`conversationId`, `userText`). A value is either a string, which is one line of
text, or an object:

| field | meaning |
| --- | --- |
| `text` | the line to show; a card uses it as its headline when `title` is absent |
| `title` | headline of a card |
| `subtitle` | second line of a card |
| `kind` | `text` (default) or `card` |
| `tone` | `neutral` (default), `info`, `success`, `warning`, `danger` — tints a card |
| `icon` | a two-character glyph; anything longer falls back to the package icon |
| `order` | lower numbers render first |

A card is the closest thing to DSH's component factory that survives the
process boundary: the plugin describes the row, the app draws it with the
current theme. Shipping Flutter widgets from JavaScript is still out of scope.
The app re-reads the rows when the open conversation or its message list
changes, so a card can reflect the turn that just finished.

## 7. Permissions

`network` gates `requests` with `kind = 'http'` and the host's HTTP helpers,
`files` gates `kind = 'file'`. Declaring a permission only asks; the user
grants it in the detail page, and evaluation checks **granted**, not declared
— revoking a permission stops the plugin on the next message. `allowedHosts`
is a required second gate for http: an entry starting with `.` matches any
subdomain of the suffix.

## 8. Activation

`enabled` is the global switch on the Plugins page. Switching a package on
there also puts it in the global activation list, because a record that is
enabled but activated nowhere would never run; a package that already runs
for one assistant keeps that narrower scope.

The two built-in runtimes ship off and switch themselves on when a package
needs them: `@clab/plugin-tools` as soon as an enabled Lua package declares a
tool, `@clab/node-host` as soon as an enabled JavaScript package exists *and*
the workspace Node runtime reports ready. A server you turned off by hand is
remembered and left alone (`mcp_builtin_auto_enable_blocked`).

The per-assistant list
decides which enabled plugins apply to one assistant; the assistant's tool
panel opens the same list mid-conversation. Packages marked
`disabledByDefault` (the built-in tool servers) stay off until enabled.
Activation gates three surfaces together: the prompt contribution, the UI
slot entries, and the tools a package declares in its manifest. A tool of a
plugin that is not switched on for the current assistant is dropped from the
request, even though `@clab/plugin-tools` still lists it — the tool name
`plugin_<id>_<tool>` is mapped back to its package before the request goes
out. Tools registered by `@clab/node-host` are gated the same way: the host
reports a tool -> plugin map (`tool_owners`) with every prompt-contribution
reply, and a tool whose package is off for this assistant is dropped too.

## 9. Distribution

- **Export** in the detail page writes `<id>.clabplugin` (the same zip).
- **Import** accepts a file or a registry link.
- A registry is one JSON document:

```json
{ "plugins": [ { "id": "my-plugin", "name": "My plugin",
  "version": "1.0.0", "description": "...",
  "url": "https://example.com/my-plugin.clabplugin",
  "sha256": "<hex>" } ] }
```

Downloads are verified against `sha256` when present and rejected with
`checksum_mismatch` otherwise; the index itself must answer within 15 s.

## 10. Validation and diagnostics

The importer never trusts a path: absolute paths, drive letters, URLs, `..`
escapes and symlinks leaving the package are dropped and reported as
warnings. Warnings surface as a diagnostic strip on the detail page; the
package still installs when the damage is recoverable.

| Symptom | Meaning |
| --- | --- |
| `missing_on_request` | the Lua entry defines no `on_request` |
| `timeout` | the script exceeded 1800 ms |
| `permission_denied` | the request kind is not granted |
| `host_not_allowed` | the URL host is not in `allowedHosts` |
| `bad_url` / `bad_path` | non-http scheme or empty path |
| `path_outside_root` | the file path escapes the documents root |
| `file_too_large` | the file exceeds 1 MiB |
| `checksum_mismatch` | the registry download does not match `sha256` |

## 11. Where the code lives

| Path | Role |
| --- | --- |
| `lib/core/models/plugin.dart` | manifest, record, bundle, locale and detail types |
| `lib/core/plugins/plugin_bundle_codec.dart` | zip/JSON import and export, path safety, migration |
| `lib/core/plugins/lua_plugin_runtime.dart` | sandboxed Lua evaluation, two-pass requests |
| `lib/core/plugins/plugin_request_executor.dart` | http and file requests with permission gates |
| `lib/core/plugins/plugin_slots.dart` | declared slot contributions |
| `lib/core/plugins/builtin_plugins.dart` | the four bundled Lua plugins |
| `lib/core/plugins/plugin_registry_service.dart` | registry index and download |
| `lib/core/services/plugin_store.dart` | persisted records and per-assistant activation |
| `lib/core/services/mcp/plugin_tools/plugin_tools_server.dart` | Lua tools as an MCP server |
| `lib/core/services/node/node_runtime.dart` | Node runtime install and plugin sync |
| `lib/features/plugins/` | list, detail, editor, market and slot host widgets |
| `assets/plugin_host/host.mjs` | the JavaScript host that loads packages |

## 12. Testing a package locally

1. Export or zip the directory, import it from the Plugins page, and check the
   diagnostics strip for warnings.
2. Open the detail page: the localized title, description, settings form and
   detail document must all render, with the document image visible in light
   and dark themes.
3. Send one message with the plugin enabled for the current assistant and
   inspect Settings - Logs: the plugin contribution appears as a `Plugin`
   context source.
4. For a JavaScript package, use the button on the Plugins page banner (or
   install the runtime under Workspace - Environment and enable
   `@clab/node-host` yourself), then reopen the conversation.

Unit tests that already cover the contract: `test/core/models/plugin_test.dart`,
`test/core/plugins/plugin_bundle_dsh_test.dart`,
`test/core/plugins/lua_plugin_runtime_test.dart`,
`test/core/plugins/plugin_request_executor_test.dart`,
`test/core/plugins/plugin_slots_test.dart` and
`test/core/services/mcp/plugin_tools_server_test.dart`.
