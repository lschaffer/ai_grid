import 'package:flutter/services.dart';

import 'env_reader_stub.dart' if (dart.library.io) 'env_reader_io.dart';

import 'package:dart_mcp_core/dart_mcp_core.dart';
import '../models/ai_grid_feature_skill.dart';

/// Loads environment variables from `.env` files or rootBundle.
class AiGridEnvLoader {
  static final Map<String, String> _env = {};
  static bool _isLoaded = false;

  /// Loads the `.env` file from the specified path or standard search locations.
  static Future<void> load({String? path}) async {
    if (_isLoaded) return;
    String content = '';
    try {
      final diskContent = await readEnvFileFromDisk(path);
      if (diskContent != null && diskContent.isNotEmpty) {
        content = diskContent;
      }
    } catch (_) {}

    if (content.trim().isEmpty) {
      try {
        content = await rootBundle.loadString('.env');
      } catch (_) {}
    }

    if (content.isNotEmpty) {
      for (var line in content.split('\n')) {
        line = line.trim();
        if (line.isEmpty || line.startsWith('#')) continue;
        final parts = line.split('=');
        if (parts.length >= 2) {
          final key = parts[0].trim();
          final val = parts.sublist(1).join('=').trim();
          _env[key] = val;
        }
      }
    }
    _isLoaded = true;
  }

  /// Gets an environment variable value by key.
  static String get(String key, {String defaultValue = ''}) {
    return _env[key] ?? defaultValue;
  }

  /// Gets the configured SerpApi key from `.env` (`SERPAPI_KEY` or `SERP_API_KEY`), if present.
  static String get serpApiKey {
    final k1 = get('SERPAPI_KEY').trim();
    if (k1.isNotEmpty) return k1;
    return get('SERP_API_KEY').trim();
  }

  /// Gets the configured Serper.dev key from `.env` (`SERPER_API_KEY` or `SERPER_KEY`), if present.
  static String get serperApiKey {
    final k1 = get('SERPER_API_KEY').trim();
    if (k1.isNotEmpty) return k1;
    return get('SERPER_KEY').trim();
  }

  /// Gets the configured web search provider preference (`WEB_SEARCH_PROVIDER`) or auto-detects from keys.
  static String get webSearchProvider {
    final explicit = get('WEB_SEARCH_PROVIDER').trim().toLowerCase();
    if (explicit.isNotEmpty) return explicit;
    if (serpApiKey.isNotEmpty) return 'serpapi';
    if (serperApiKey.isNotEmpty) return 'serper';
    return 'duckduckgo';
  }

  /// Creates a [LlmConfig] parsed from environment variables.
  static LlmConfig? createLlmConfigFromEnv() {
    var providerStr = get('LLM_PROVIDER').trim().toLowerCase();
    final model = get('LLM_MODEL').trim();
    final apiKey = get('LLM_API_KEY').trim();
    final baseUrl = get('LLM_URL').trim();

    if (providerStr.isEmpty) return null;

    // Normalize common provider aliases
    if (providerStr == 'anthropic') providerStr = 'claude';
    if (providerStr == 'openai-compatible' || providerStr == 'custom') {
      providerStr = 'openai_compatible';
    }
    if (providerStr == 'google') providerStr = 'gemini';

    final provider = LlmProvider.fromConfigKey(providerStr);
    if (provider == LlmProvider.none) return null;

    return LlmConfig(
      provider: provider,
      model: model.isNotEmpty ? model : 'gpt-4o-mini',
      apiKey: apiKey,
      baseUrl: baseUrl,
    );
  }
}

/// Configuration options for the AI assistant embedded in [AiGrid].
class AiGridConfig {
  /// LLM provider and credentials configuration.
  final LlmConfig? llmConfig;

  /// Whether the AI assistant panel and toolbar trigger are enabled.
  final bool enableAiAssistant;

  /// Whether to hide the AI assistant button entirely when no LLM is configured (if false, it is grayed out/disabled).
  final bool hideAiAssistantIfNoLlm;

  /// Optional custom system prompt overriding the default agent instructions.
  final String? systemPrompt;

  /// Optional contextual sample prompts shown as quick-action suggestion chips in the AI Assistant panel.
  final List<String>? suggestedPrompts;

  /// Optional set of feature skills enabled for this DataGrid.
  /// If omitted, all skills are active. [AiGridFeatureSkill.core] is always active.
  final Set<AiGridFeatureSkill>? enabledSkills;

  /// Whether the AI agent is allowed to dynamically activate and deactivate feature skills
  /// at runtime via MCP tools `activate_skills` and `deactivate_skills`.
  final bool enableDynamicSkillToggling;

  const AiGridConfig({
    this.llmConfig,
    this.enableAiAssistant = true,
    this.hideAiAssistantIfNoLlm = false,
    this.systemPrompt,
    this.suggestedPrompts,
    this.enabledSkills,
    this.enableDynamicSkillToggling = true,
  });

  /// Creates a copy of this [AiGridConfig] with specific fields replaced.
  AiGridConfig copyWith({
    LlmConfig? llmConfig,
    bool? enableAiAssistant,
    bool? hideAiAssistantIfNoLlm,
    String? systemPrompt,
    List<String>? suggestedPrompts,
    Set<AiGridFeatureSkill>? enabledSkills,
    bool? enableDynamicSkillToggling,
  }) {
    return AiGridConfig(
      llmConfig: llmConfig ?? this.llmConfig,
      enableAiAssistant: enableAiAssistant ?? this.enableAiAssistant,
      hideAiAssistantIfNoLlm:
          hideAiAssistantIfNoLlm ?? this.hideAiAssistantIfNoLlm,
      systemPrompt: systemPrompt ?? this.systemPrompt,
      suggestedPrompts: suggestedPrompts ?? this.suggestedPrompts,
      enabledSkills: enabledSkills ?? this.enabledSkills,
      enableDynamicSkillToggling:
          enableDynamicSkillToggling ?? this.enableDynamicSkillToggling,
    );
  }

  /// Whether a valid LLM provider and credentials are configured.
  bool get isLlmConfigured =>
      (llmConfig ?? AiGridEnvLoader.createLlmConfigFromEnv())?.isConfigured ??
      false;

  /// Automatically creates an [AiGridConfig] by reading the `.env` file.
  static Future<AiGridConfig> fromEnv({String? envPath}) async {
    await AiGridEnvLoader.load(path: envPath);
    return AiGridConfig(llmConfig: AiGridEnvLoader.createLlmConfigFromEnv());
  }
}
