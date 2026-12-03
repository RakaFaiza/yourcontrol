import 'dart:convert';

class ParsedEkaResponse {
  const ParsedEkaResponse({required this.visibleText, this.action, this.error});

  final String visibleText;
  final Map<String, Object?>? action;
  final String? error;
}

abstract final class EkaActionParser {
  static final RegExp _completeAction = RegExp(
    r'<action>\s*(.*?)\s*</action>',
    dotAll: true,
    caseSensitive: false,
  );
  static final RegExp _actionStart = RegExp(r'<action\b', caseSensitive: false);
  static final RegExp _actionEnd = RegExp(
    r'</action\s*>',
    caseSensitive: false,
  );
  static final RegExp _actionTag = RegExp(
    r'</?action[^>]*>',
    caseSensitive: false,
  );
  static final RegExp _habitIntent = RegExp(
    r'\b(?:absen|catat)\s+habit\s+(.+)$',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _habitReason = RegExp(
    r'\s+(?:karena|dengan\s+alasan|alasan)\s+(.+)$',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _todoIntent = RegExp(
    r'^\s*(?:tolong\s+)?(?:tambah(?:kan)?|buat|catat)\s+'
    r'(?:ke\s+)?(?:to\s+do\s+list|todolist|todo(?:\s+list)?)\s+(.+)$',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _todoDate = RegExp(
    r'\b(?:hari\s+ini|besok|esok|\d{4}-\d{2}-\d{2})\b',
    caseSensitive: false,
  );

  static ParsedEkaResponse parse(String response, {String? userMessage}) {
    final matches = _completeAction
        .allMatches(response)
        .toList(growable: false);
    final visibleText = visibleTextForStreaming(response);

    if (matches.isEmpty) {
      final fallbackAction = _actionStart.hasMatch(response)
          ? null
          : _habitFallback(userMessage) ?? _todoFallback(userMessage);
      if (fallbackAction != null) {
        return ParsedEkaResponse(
            visibleText: _limitFallbackText(visibleText),
          action: fallbackAction,
        );
      }
      return ParsedEkaResponse(
        visibleText: visibleText,
        error: _actionStart.hasMatch(response)
            ? 'Format perintah Eka tidak lengkap. Tidak ada perubahan data.'
            : null,
      );
    }
    if (matches.length != 1 ||
        _actionStart.allMatches(response).length != matches.length ||
        _actionEnd.allMatches(response).length != matches.length) {
      return ParsedEkaResponse(
        visibleText: visibleText,
        error:
            'Eka mengeluarkan lebih dari satu aksi sekaligus. '
            'Tidak ada perubahan data.',
      );
    }

    final finalVisibleText = response
        .replaceAll(_completeAction, '')
        .replaceAll(_actionTag, '');
    try {
      final decoded = jsonDecode(matches.single.group(1)!);
      if (decoded is! Map) {
        return ParsedEkaResponse(
          visibleText: finalVisibleText,
          error: 'Format perintah Eka tidak valid. Tidak ada perubahan data.',
        );
      }
      return ParsedEkaResponse(
        visibleText: finalVisibleText,
        action: Map<String, Object?>.from(decoded),
      );
    } on FormatException {
      return ParsedEkaResponse(
        visibleText: finalVisibleText,
        error: 'Format perintah Eka tidak valid. Tidak ada perubahan data.',
      );
    } on TypeError {
      return ParsedEkaResponse(
        visibleText: finalVisibleText,
        error: 'Format perintah Eka tidak valid. Tidak ada perubahan data.',
      );
    }
  }

  static Map<String, Object?>? _habitFallback(String? userMessage) {
    if (userMessage == null) return null;
    final match = _habitIntent.firstMatch(userMessage.trim());
    if (match == null) return null;

    final habitAndReason = match.group(1)!.trim();
    final reasonMatch = _habitReason.firstMatch(habitAndReason);
    final habitName = (reasonMatch == null
            ? habitAndReason
            : habitAndReason.substring(0, reasonMatch.start))
        .trim()
        .replaceAll(RegExp(r'[.!?,;:]+$'), '');
    if (habitName.isEmpty) return null;

    final reason = reasonMatch?.group(1)?.trim();
    return <String, Object?>{
      'tool': 'log_habit',
      'habit_name': habitName,
      'reason': reason == null || reason.isEmpty ? 'Catatan via Eka' : reason,
    };
  }

  static Map<String, Object?>? _todoFallback(String? userMessage) {
    if (userMessage == null) return null;
    final match = _todoIntent.firstMatch(userMessage);
    if (match == null) return null;

    final content = match.group(1)!.trim();
    final dateMatch = _todoDate.firstMatch(content);
    final dueDate = dateMatch == null
        ? _formatDate(DateTime.now())
        : _normalizeDate(dateMatch.group(0)!);
    final title = (dateMatch == null
            ? content
            : content.replaceRange(dateMatch.start, dateMatch.end, ' '))
        .replaceAll(RegExp(r'\b(?:untuk|pada|tanggal)\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceAll(RegExp(r'^[,.:;!?-]+|[,.:;!?-]+$'), '');
    if (title.isEmpty) return null;

    return <String, Object?>{
      'tool': 'add_todo',
      'title': title,
      'due_date': dueDate,
    };
  }

  static String _normalizeDate(String value) {
    final normalized = value.toLowerCase();
    final today = DateTime.now();
    if (normalized == 'besok' || normalized == 'esok') {
      return _formatDate(today.add(const Duration(days: 1)));
    }
    if (normalized == 'hari ini') return _formatDate(today);
    return value;
  }

  static String _formatDate(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    final year = normalized.year.toString().padLeft(4, '0');
    final month = normalized.month.toString().padLeft(2, '0');
    final day = normalized.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  static String _limitFallbackText(String text) {
    final paragraphs = text
        .split(RegExp(r'\n\s*\n'))
        .map((paragraph) => paragraph.trim())
        .where((paragraph) => paragraph.isNotEmpty)
        .toList(growable: false);
    final uniqueParagraphs = <String>[];
    final seen = <String>{};
    for (final paragraph in paragraphs) {
      if (seen.add(paragraph.toLowerCase())) {
        uniqueParagraphs.add(paragraph);
      }
    }

    final sentences = RegExp(r'[^.!?]+[.!?]?')
        .allMatches(uniqueParagraphs.join(' '))
        .map((match) => match.group(0)!.trim())
        .where((sentence) => sentence.isNotEmpty);
    final uniqueSentences = <String>[];
    final seenSentences = <String>{};
    for (final sentence in sentences) {
      if (seenSentences.add(sentence.toLowerCase())) {
        uniqueSentences.add(sentence);
      }
      if (uniqueSentences.length == 2) break;
    }
    return uniqueSentences.join(' ');
  }

  static String visibleTextForStreaming(String response) {
    final match = _actionStart.firstMatch(response);
    var visible = response;
    if (match != null) {
      visible = visible.substring(0, match.start);
    }

    final lowered = visible.toLowerCase();
    const openingTag = '<action';
    for (var length = 1; length < openingTag.length; length++) {
      if (lowered.endsWith(openingTag.substring(0, length))) {
        visible = visible.substring(0, visible.length - length);
        break;
      }
    }
    return visible.replaceAll(_actionTag, '');
  }
}
