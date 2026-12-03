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

  static ParsedEkaResponse parse(String response) {
    final matches = _completeAction
        .allMatches(response)
        .toList(growable: false);
    final visibleText = visibleTextForStreaming(response);

    if (matches.isEmpty) {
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
