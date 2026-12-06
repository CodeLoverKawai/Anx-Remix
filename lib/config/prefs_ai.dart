part of 'shared_preference_provider.dart';

extension PrefsAi on Prefs {
  void saveAiConfig(String identifier, Map<String, String> config) {
    prefs.setString('aiConfig_$identifier', jsonEncode(config));
    notifyListeners();
  }

  Map<String, String> getAiConfig(String identifier) {
    String? aiConfigJson = prefs.getString('aiConfig_$identifier');
    if (aiConfigJson == null) {
      return {};
    }
    Map<String, dynamic> decoded = jsonDecode(aiConfigJson);
    return decoded.map((key, value) => MapEntry(key, value.toString()));
  }

  set selectedAiService(String identifier) {
    prefs.setString('selectedAiService', identifier);
    notifyListeners();
  }

  String get selectedAiService {
    return prefs.getString('selectedAiService') ?? 'openai';
  }

  void deleteAiConfig(String identifier) {
    prefs.remove('aiConfig_$identifier');
    notifyListeners();
  }

  void saveAiProviders(List<dynamic> providers) {
    final jsonList = providers.map((p) {
      // Handle both AiProvider objects and already-serialized maps
      if (p is Map<String, dynamic>) {
        return p;
      } else {
        return p.toJson();
      }
    }).toList();
    prefs.setString('aiProviders', jsonEncode(jsonList));
    notifyListeners();
  }

  List<dynamic> getAiProviders() {
    String? jsonString = prefs.getString('aiProviders');
    if (jsonString == null) {
      return [];
    }
    try {
      final List<dynamic> decoded = jsonDecode(jsonString);
      // Import will be handled in ai_providers.dart to avoid circular dependency
      return decoded;
    } catch (e) {
      return [];
    }
  }

  void saveAiPrompt(AiPrompts identifier, String prompt) {
    prefs.setString('aiPrompt_${identifier.name}', prompt);
    notifyListeners();
  }

  String getAiPrompt(AiPrompts identifier) {
    String? aiPrompt = prefs.getString('aiPrompt_${identifier.name}');
    if (aiPrompt == null) {
      return identifier.getPrompt();
    }
    return aiPrompt;
  }

  void deleteAiPrompt(AiPrompts identifier) {
    prefs.remove('aiPrompt_${identifier.name}');
    notifyListeners();
  }

  List<String> get enabledAiToolIds {
    final stored = prefs.getStringList(Prefs._enabledAiToolsKey);
    if (stored == null) {
      return AiToolRegistry.defaultEnabledToolIds();
    }
    if (stored.isEmpty) {
      return const [];
    }
    final sanitized = AiToolRegistry.sanitizeIds(stored);
    if (sanitized.isEmpty && stored.isNotEmpty) {
      return AiToolRegistry.defaultEnabledToolIds();
    }
    return sanitized;
  }

  set enabledAiToolIds(List<String> ids) {
    prefs.setStringList(
      Prefs._enabledAiToolsKey,
      AiToolRegistry.sanitizeIds(ids),
    );
    notifyListeners();
  }

  bool isAiToolEnabled(String id) {
    return enabledAiToolIds.contains(id);
  }

  void resetEnabledAiTools() {
    prefs.remove(Prefs._enabledAiToolsKey);
    notifyListeners();
  }

  // User prompts - simple read/write methods
  List<UserPrompt> get userPrompts {
    final jsonString = prefs.getString(Prefs._userPromptsKey);
    if (jsonString == null || jsonString.isEmpty) return [];

    try {
      final List<dynamic> jsonList = jsonDecode(jsonString);
      return jsonList
          .map((json) => UserPrompt.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      AnxLog.severe('Error loading user prompts: $e');
      return [];
    }
  }

  set userPrompts(List<UserPrompt> prompts) {
    final jsonList = prompts.map((p) => p.toJson()).toList();
    prefs.setString(Prefs._userPromptsKey, jsonEncode(jsonList));
    notifyListeners();
  }

  set maxAiCacheCount(int count) {
    prefs.setInt('maxAiCacheCount', count);
    notifyListeners();
  }

  int get maxAiCacheCount {
    return prefs.getInt('maxAiCacheCount') ?? 300;
  }

  set aiChatFontSize(double size) {
    prefs.setDouble('aiChatFontSize', size);
    notifyListeners();
  }

  double get aiChatFontSize {
    return prefs.getDouble('aiChatFontSize') ?? 14.0;
  }
}
