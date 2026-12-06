import '../models/plugin.dart';

const List<PluginRecord> builtinPlugins = <PluginRecord>[
  PluginRecord(
    builtIn: true,
    enabled: true,
    manifest: PluginManifest(
      id: 'builtin.clock',
      name: 'Time awareness',
      version: '1.0.0',
      description: 'Tells the model the current time so it can answer time-sensitive questions.',
      author: 'clab',
      icon: 'schedule',
      iconSvg: _clockIcon,
      locales: _clockLocales,
      settings: <PluginField>[
        PluginField(
          key: 'include_date',
          label: 'Include the date',
          type: PluginFieldType.toggle,
          defaultValue: true,
        ),
      ],
    ),
    script: _clockScript,
  ),
  PluginRecord(
    builtIn: true,
    enabled: true,
    manifest: PluginManifest(
      id: 'builtin.language',
      name: 'Answer language lock',
      version: '1.0.0',
      description: 'Forces every answer into one language, whatever the user writes in.',
      author: 'clab',
      icon: 'translate',
      iconSvg: _languageIcon,
      locales: _languageLocales,
      settings: <PluginField>[
        PluginField(
          key: 'language',
          label: 'Answer language',
          type: PluginFieldType.select,
          defaultValue: 'zh',
          options: <PluginOption>[
            PluginOption('zh', 'Simplified Chinese'),
            PluginOption('zh_Hant', 'Traditional Chinese'),
            PluginOption('en', 'English'),
            PluginOption('ja', 'Japanese'),
            PluginOption('ko', 'Korean'),
            PluginOption('fr', 'French'),
            PluginOption('de', 'German'),
            PluginOption('es', 'Spanish'),
            PluginOption('ru', 'Russian'),
          ],
        ),
        PluginField(
          key: 'translate_terms',
          label: 'Also translate technical terms',
          type: PluginFieldType.toggle,
          defaultValue: false,
        ),
      ],
    ),
    script: _languageScript,
  ),
  PluginRecord(
    builtIn: true,
    enabled: true,
    manifest: PluginManifest(
      id: 'builtin.style',
      name: 'Answer style',
      version: '1.0.0',
      description: 'Sets a global tone and length preference without editing the system prompt.',
      author: 'clab',
      icon: 'tune',
      iconSvg: _styleIcon,
      locales: _styleLocales,
      settings: <PluginField>[
        PluginField(
          key: 'tone',
          label: 'Tone',
          type: PluginFieldType.select,
          defaultValue: 'concise',
          options: <PluginOption>[
            PluginOption('concise', 'Concise'),
            PluginOption('detailed', 'Detailed'),
            PluginOption('friendly', 'Friendly'),
            PluginOption('formal', 'Formal'),
          ],
        ),
        PluginField(
          key: 'max_bullets',
          label: 'Prefer at most this many bullet points',
          type: PluginFieldType.slider,
          defaultValue: 5,
          min: 1,
          max: 12,
        ),
      ],
    ),
    script: _styleScript,
  ),
  PluginRecord(
    builtIn: true,
    enabled: true,
    manifest: PluginManifest(
      id: 'builtin.persona',
      name: 'Custom persona',
      version: '1.0.0',
      description: 'Prepends a persona description to the system prompt for the assistants that enable it.',
      author: 'clab',
      icon: 'badge',
      iconSvg: _personaIcon,
      locales: _personaLocales,
      docs: _personaDocs,
      settings: <PluginField>[
        PluginField(
          key: 'persona',
          label: 'Persona',
          type: PluginFieldType.textarea,
          hint: 'For example: a patient maths tutor who answers with worked examples.',
        ),
        PluginField(
          key: 'stay_in_character',
          label: 'Stay in character',
          type: PluginFieldType.toggle,
          defaultValue: true,
        ),
      ],
    ),
    script: _personaScript,
  ),
];

const String _clockScript = r'''
function on_request(ctx)
  local stamp = ctx.now or ''
  if not clab.settings.include_date then
    local _, _, clock = string.find(stamp, 'T(%d%d:%d%d)')
    if clock then stamp = clock end
  end
  return {
    system_prompt_append = '\n\n[clab] The current time is ' .. stamp ..
      '. Resolve relative dates like "today" against it.',
  }
end
''';

const String _languageScript = r'''
local names = {
  zh = 'Simplified Chinese',
  zh_Hant = 'Traditional Chinese',
  en = 'English',
  ja = 'Japanese',
  ko = 'Korean',
  fr = 'French',
  de = 'German',
  es = 'Spanish',
  ru = 'Russian',
}

function on_request(ctx)
  local code = clab.settings.language or 'zh'
  local name = names[code] or code
  local rule = '\n\n[clab] Always answer in ' .. name ..
    '. Keep code, commands and file paths unchanged.'
  if clab.settings.translate_terms then
    rule = rule .. ' Translate technical terms into ' .. name .. ' on first use.'
  end
  return { system_prompt_append = rule }
end
''';

const String _styleScript = r'''
local tones = {
  concise = 'Answer as briefly as possible while staying complete.',
  detailed = 'Answer thoroughly and explain the reasoning behind each step.',
  friendly = 'Use a warm, conversational tone.',
  formal = 'Use a neutral, professional tone.',
}

function on_request(ctx)
  local tone = tones[clab.settings.tone or 'concise'] or ''
  local bullets = clab.settings.max_bullets or 5
  return {
    system_prompt_append = '\n\n[clab] ' .. tone ..
      ' Use at most ' .. tostring(bullets) .. ' bullet points when listing.',
  }
end
''';

const String _personaScript = r'''
function on_request(ctx)
  local persona = clab.settings.persona or ''
  if persona == '' then return {} end
  local rule = '\n\n[clab] Persona: ' .. persona
  if clab.settings.stay_in_character then
    rule = rule .. ' Stay in character for the whole conversation.'
  end
  return { system_prompt_append = rule }
end
''';

const String _clockIcon = r'''
<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#000000" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="12" r="9"/>
  <path d="M12 7v5.2l3.4 2"/>
</svg>
''';

const String _languageIcon = r'''
<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#000000" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="12" r="9"/>
  <path d="M3 12h18"/>
  <path d="M12 3c2.6 2.7 4 5.7 4 9s-1.4 6.3-4 9c-2.6-2.7-4-5.7-4-9s1.4-6.3 4-9z"/>
</svg>
''';

const String _styleIcon = r'''
<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#000000" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">
  <path d="M4 7h16M4 12h16M4 17h16"/>
  <circle cx="9" cy="7" r="2" fill="#ffffff"/>
  <circle cx="15" cy="12" r="2" fill="#ffffff"/>
  <circle cx="8" cy="17" r="2" fill="#ffffff"/>
</svg>
''';

const String _personaIcon = r'''
<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#000000" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="8.5" r="3.6"/>
  <path d="M4.8 20c.6-3.9 3.6-6.1 7.2-6.1s6.6 2.2 7.2 6.1"/>
</svg>
''';

const Map<String, PluginLocale> _clockLocales = <String, PluginLocale>{
  'en': PluginLocale(
    title: 'Time awareness',
    description:
        'Tells the model the current time so relative dates resolve correctly.',
  ),
  'zh': PluginLocale(
    title: '时间感知',
    description: '把当前时间注入系统提示，让“今天”“下周”这类相对日期有确定的参照。',
  ),
};

const Map<String, PluginLocale> _languageLocales = <String, PluginLocale>{
  'en': PluginLocale(
    title: 'Answer language lock',
    description:
        'Keeps every answer in one language even when you paste text in another.',
  ),
  'zh': PluginLocale(
    title: '回答语言锁定',
    description: '无论提问用什么语言，回答都固定为你选定的语言。',
  ),
};

const Map<String, PluginLocale> _styleLocales = <String, PluginLocale>{
  'en': PluginLocale(
    title: 'Answer style',
    description:
        'Sets a global tone and a bullet-point budget without editing the system prompt.',
  ),
  'zh': PluginLocale(
    title: '回答风格',
    description: '统一设定语气与要点数量上限，不改动助手的系统提示。',
  ),
};

const Map<String, PluginLocale> _personaLocales = <String, PluginLocale>{
  'en': PluginLocale(
    title: 'Custom persona',
    description:
        'Prepends a persona to the system prompt for the assistants that enable it.',
    detail: 'docs/DETAIL.md',
  ),
  'zh': PluginLocale(
    title: '自定义人格',
    description: '为启用了它的助手在系统提示前追加一段人格设定。',
    detail: 'docs/DETAIL.zh.md',
  ),
};

const Map<String, String> _personaDocs = <String, String>{
  'en': '''
Give the assistant a stable character. The text you type in Persona is prepended
to the system prompt of every request, so the model keeps the voice across turns.

- Leave Persona empty to switch the plugin off without disabling it.
- Stay in character adds a rule that forbids stepping out of the role.
- The block is inserted before your own system prompt, so explicit instructions
  still win when they conflict.
''',
  'zh': '''
给助手一个稳定的人格。人格文本会被追加到每条请求的系统提示最前面，模型在整个对话里都会保持这个语气。

- 人格留空时插件不生效，不必关掉开关。
- “保持角色”会额外要求模型不得跳出角色。
- 插入位置在你自己的系统提示之前，冲突时以你的显式指令为准。
''',
};
