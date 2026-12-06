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
