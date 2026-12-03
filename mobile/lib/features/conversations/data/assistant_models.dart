// Immutable models for Phase 5B AI Conversation Assistant responses.

class AssistantKeyPhrase {
  const AssistantKeyPhrase({
    required this.phrase,
    required this.meaning,
  });

  final String phrase;
  final String meaning;

  factory AssistantKeyPhrase.fromJson(Map<String, dynamic> json) {
    return AssistantKeyPhrase(
      phrase: json['phrase']?.toString().trim() ?? '',
      meaning: json['meaning']?.toString().trim() ?? '',
    );
  }
}

class AssistantExplainResult {
  const AssistantExplainResult({
    required this.explanation,
    required this.keyPhrases,
    required this.mode,
    required this.targetLanguage,
    required this.model,
  });

  final String explanation;
  final List<AssistantKeyPhrase> keyPhrases;
  final String mode;
  final String targetLanguage;
  final String model;

  factory AssistantExplainResult.fromJson(Map<String, dynamic> json) {
    final rawPhrases = json['key_phrases'];
    final phrases = <AssistantKeyPhrase>[];
    if (rawPhrases is List) {
      for (final item in rawPhrases) {
        if (item is Map<String, dynamic>) {
          final parsed = AssistantKeyPhrase.fromJson(item);
          if (parsed.phrase.isNotEmpty || parsed.meaning.isNotEmpty) {
            phrases.add(parsed);
          }
        } else if (item is Map) {
          final parsed = AssistantKeyPhrase.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (parsed.phrase.isNotEmpty || parsed.meaning.isNotEmpty) {
            phrases.add(parsed);
          }
        }
      }
    }

    return AssistantExplainResult(
      explanation: json['explanation']?.toString().trim() ?? '',
      keyPhrases: phrases,
      mode: json['mode']?.toString() ?? 'simpler',
      targetLanguage: json['target_language']?.toString() ?? 'en',
      model: json['model']?.toString() ?? '',
    );
  }
}

class AssistantReplySuggestion {
  const AssistantReplySuggestion({
    required this.reply,
    required this.tone,
  });

  final String reply;
  final String tone;

  factory AssistantReplySuggestion.fromJson(Map<String, dynamic> json) {
    return AssistantReplySuggestion(
      reply: json['reply']?.toString().trim() ?? '',
      tone: json['tone']?.toString().trim() ?? 'warm',
    );
  }
}

class AssistantSuggestRepliesResult {
  const AssistantSuggestRepliesResult({
    required this.suggestions,
    required this.targetLanguage,
    required this.model,
  });

  final List<AssistantReplySuggestion> suggestions;
  final String targetLanguage;
  final String model;

  factory AssistantSuggestRepliesResult.fromJson(Map<String, dynamic> json) {
    final raw = json['suggestions'];
    final list = <AssistantReplySuggestion>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map<String, dynamic>) {
          final parsed = AssistantReplySuggestion.fromJson(item);
          if (parsed.reply.isNotEmpty) {
            list.add(parsed);
          }
        } else if (item is Map) {
          final parsed = AssistantReplySuggestion.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (parsed.reply.isNotEmpty) {
            list.add(parsed);
          }
        }
      }
    }

    return AssistantSuggestRepliesResult(
      suggestions: list,
      targetLanguage: json['target_language']?.toString() ?? 'en',
      model: json['model']?.toString() ?? '',
    );
  }
}

class AssistantRewriteResult {
  const AssistantRewriteResult({
    required this.rewrittenText,
    required this.tone,
    required this.targetLanguage,
    required this.model,
  });

  final String rewrittenText;
  final String tone;
  final String targetLanguage;
  final String model;

  factory AssistantRewriteResult.fromJson(Map<String, dynamic> json) {
    return AssistantRewriteResult(
      rewrittenText: json['rewritten_text']?.toString().trim() ?? '',
      tone: json['tone']?.toString() ?? 'natural',
      targetLanguage: json['target_language']?.toString() ?? 'en',
      model: json['model']?.toString() ?? '',
    );
  }
}
