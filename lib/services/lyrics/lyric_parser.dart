import 'dart:convert';
import 'dart:math' as math;

import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/kuwo_lrcx_decryptor.dart';

/// 内部可变元数据构建器，避免对外暴露可变对象。
class _MetadataBuilder {
  String? title;
  String? artist;
  String? album;
  String? by;
  int offsetMs = 0;

  void applyTag(String key, String value) {
    final trimmed = value.trim();
    switch (key.toLowerCase()) {
      case 'ti':
        title = trimmed;
      case 'ar':
        artist = trimmed;
      case 'al':
        album = trimmed;
      case 'by':
        by = trimmed;
      case 'offset':
        offsetMs = int.tryParse(trimmed) ?? 0;
    }
  }

  LyricMetadata build({String? source, required LyricFormat rawFormat}) {
    return LyricMetadata(
      title: title,
      artist: artist,
      album: album,
      by: by,
      offsetMs: offsetMs,
      source: source,
      rawFormat: rawFormat,
    );
  }
}

/// 无状态多格式歌词解析与多轨道时间轴合并服务。
class LyricParser {
  LyricParser._();

  static final RegExp _lrcTimestamp = RegExp(
    r'\[(\d{1,4}):(\d{2})(?:[.:](\d{1,3}))?\]',
  );
  static final RegExp _angleTimestamp = RegExp(
    r'<(\d{1,4}):(\d{2})(?:[.:](\d{1,3}))?>',
  );
  static final RegExp _metadataTag = RegExp(
    r'^\[(ti|ar|al|by|offset):(.*)\]$',
    caseSensitive: false,
  );
  static final RegExp _ttmlParagraph = RegExp(
    r'<\s*p\b([^>]*)>([\s\S]*?)</\s*p\s*>',
    caseSensitive: false,
  );
  static final RegExp _ttmlTitle = RegExp(
    r'<\s*ttm:title\b[^>]*>([\s\S]*?)</\s*ttm:title\s*>',
    caseSensitive: false,
  );
  static final RegExp _xmlAttributes = RegExp(
    r'''([\w:.-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''',
  );
  static final RegExp _xmlEntity = RegExp(
    r'&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);',
  );
  static final RegExp _xmlComment = RegExp(r'<!--[\s\S]*?-->');
  static final RegExp _xmlTag = RegExp(r'<[^>]*>');
  static final RegExp _timedLine = RegExp(
    r'^\[(\d+),(\d+)\](.*)$',
    dotAll: true,
  );
  static final RegExp _yrcTiming = RegExp(r'\((\d+),(\d+),(\d+)\)');
  static final RegExp _qrcTiming = RegExp(r'\((\d+),(\d+)\)');
  static final RegExp _krcTiming = RegExp(r'<(\d+),(\d+),(\d+)>');
  static final RegExp _languageTag = RegExp(
    r'^\[language:([^\]]*)\]$',
    caseSensitive: false,
  );
  static final RegExp _xmlLyricContent = RegExp(
    r'''LyricContent\s*=\s*(?:"([^"]*)"|'([^']*)')''',
    caseSensitive: false,
  );
  static final RegExp _inlineTranslationTail = RegExp(r'^\s*/\s+(.+)$');
  static final RegExp _ttmlDetect = RegExp(
    r'<tt\b|<p\s[^>]*\bbegin\s*=',
    caseSensitive: false,
  );
  static final RegExp _yrcDetect = RegExp(
    r'^\s*\[\d+,\d+\]\(\d+,\d+,\d+\)',
    multiLine: true,
  );
  static final RegExp _krcDetect = RegExp(
    r'^\s*\[\d+,\d+\].*<\d+,\d+,\d+>',
    multiLine: true,
  );
  static final RegExp _qrcDetect = RegExp(
    r'^\s*\[\d+,\d+\].*\(\d+,\d+\)',
    multiLine: true,
  );
  static final RegExp _enhancedLrcDetect = RegExp(
    r'^\s*\[\d{1,4}:\d{2}(?:[.:]\d{1,3})?\].*<\d{1,4}:\d{2}(?:[.:]\d{1,3})?>',
    multiLine: true,
  );
  static final RegExp _kuwoLrcxDetect = RegExp(
    r'^\s*\[kuwo:[^\]]*\][\s\S]*?^\s*\[\d{1,4}:\d{2}[^\]]*\].*<(-?\d+),(-?\d+)>',
    multiLine: true,
    caseSensitive: false,
  );
  static final RegExp _lineLrcDetect = RegExp(
    r'^\s*\[\d{1,4}:\d{2}(?:[.:]\d{1,3})?\]',
    multiLine: true,
  );

  static String _normalize(String raw) {
    return raw
        .replaceFirst('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
  }

  /// 检测原始歌词文本格式。
  static LyricFormat detectFormat(String raw) {
    final normalized = _normalize(raw);
    if (normalized.trim().isEmpty) return LyricFormat.unknown;
    if (_ttmlDetect.hasMatch(normalized)) return LyricFormat.ttml;
    if (normalized.contains('<Lyric_1') ||
        normalized.contains('LyricContent=')) {
      return LyricFormat.qrc;
    }
    if (_kuwoLrcxDetect.hasMatch(normalized)) return LyricFormat.lrcx;
    if (normalized.toLowerCase().contains('[language:') ||
        _krcDetect.hasMatch(normalized)) {
      return LyricFormat.krc;
    }
    if (_yrcDetect.hasMatch(normalized)) return LyricFormat.yrc;
    if (_qrcDetect.hasMatch(normalized)) return LyricFormat.qrc;
    if (_enhancedLrcDetect.hasMatch(normalized)) return LyricFormat.enhancedLrc;

    for (final rawLine in normalized.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final leadingEnd = _leadingLrcTimestampsEnd(line);
      if (leadingEnd == 0) continue;
      final remainder = line.substring(leadingEnd);
      if (_lrcTimestamp.hasMatch(remainder)) {
        return LyricFormat.verbatimLrc;
      }
    }

    if (_lineLrcDetect.hasMatch(normalized)) return LyricFormat.lineLrc;
    return LyricFormat.plain;
  }

  /// 判定歌词文本的同步级别（无歌词 / 纯文本 / 行级 / 逐字）。
  static LyricSyncType classifySyncType(String? raw) {
    if (raw == null || raw.trim().isEmpty) return LyricSyncType.none;
    return parse(raw).syncType;
  }

  /// 清洗翻译/罗马音文本，过滤空白与网易云/QQ 常见的 `"//"` 占位符。
  static String? cleanTranslationText(String? text) {
    if (text == null) return null;
    final cleaned = text.trim();
    if (cleaned.isEmpty || cleaned == '//') return null;
    return cleaned;
  }

  /// 解析任意支持格式的歌词为统一 [LyricDocument]。
  static LyricDocument parse(
    String raw, {
    LyricFormat? formatHint,
    String? source,
    bool splitInlineTranslation = true,
  }) {
    final normalized = _normalize(raw);
    if (normalized.trim().isEmpty) return LyricDocument.empty;
    final detected = formatHint ?? detectFormat(normalized);
    final document = switch (detected) {
      LyricFormat.lineLrc ||
      LyricFormat.verbatimLrc ||
      LyricFormat.enhancedLrc => _parseLrc(
        normalized,
        detected: detected,
        source: source,
        splitInlineTranslation: splitInlineTranslation,
      ),
      LyricFormat.yrc => _parseYrc(normalized, source: source),
      LyricFormat.qrc => _parseQrc(normalized, source: source),
      LyricFormat.krc => _parseKrc(normalized, source: source),
      LyricFormat.lrcx => KuwoLrcxDecryptor.parseLrcx(
        normalized,
        source: source,
      ),
      LyricFormat.ttml => _parseTtml(normalized, source: source),
      LyricFormat.plain => LyricDocument(
        metadata: LyricMetadata(source: source, rawFormat: LyricFormat.plain),
        lines: _parsePlainLines(normalized),
      ),
      LyricFormat.unknown => LyricDocument.empty,
    };
    return document;
  }

  /// 将独立的翻译/罗马音文档按时间轴容差合并至原文文档。
  static LyricDocument mergeTracks({
    required LyricDocument original,
    LyricDocument? translation,
    LyricDocument? romanization,
    int toleranceMs = AppConstants.lyricTrackMergeToleranceMs,
  }) {
    if (original.isEmpty) return original;
    final merged = List<LyricLine>.of(original.lines);
    _mergeTrack(
      merged,
      translation,
      toleranceMs: toleranceMs,
      isTranslation: true,
    );
    _mergeTrack(
      merged,
      romanization,
      toleranceMs: toleranceMs,
      isTranslation: false,
    );
    return original.copyWith(lines: List<LyricLine>.unmodifiable(merged));
  }

  static void _mergeTrack(
    List<LyricLine> originals,
    LyricDocument? track, {
    required int toleranceMs,
    required bool isTranslation,
  }) {
    if (track == null || track.isEmpty) return;
    final usedOrigIndices = <int>{};
    final matchedTrackIndices = <int>{};

    void assign(int origIndex, String text) {
      usedOrigIndices.add(origIndex);
      final current = originals[origIndex];
      originals[origIndex] = isTranslation
          ? current.copyWith(
              translationText:
                  cleanTranslationText(current.translationText) ?? text,
            )
          : current.copyWith(
              romanizationText:
                  cleanTranslationText(current.romanizationText) ?? text,
            );
    }

    // Pass 1: exact-timestamp matches first so nearby lines cannot steal them.
    for (var t = 0; t < track.lines.length; t++) {
      final trackLine = track.lines[t];
      if (!trackLine.isSynced) continue;
      final text = cleanTranslationText(trackLine.originalText);
      if (text == null) continue;
      for (var i = 0; i < originals.length; i++) {
        if (usedOrigIndices.contains(i)) continue;
        final orig = originals[i];
        if (!orig.isSynced || orig.originalText.trim().isEmpty) continue;
        if (orig.startMs == trackLine.startMs) {
          assign(i, text);
          matchedTrackIndices.add(t);
          break;
        }
      }
    }

    // Pass 2: nearest remaining original within toleranceMs.
    for (var t = 0; t < track.lines.length; t++) {
      if (matchedTrackIndices.contains(t)) continue;
      final trackLine = track.lines[t];
      if (!trackLine.isSynced) continue;
      final text = cleanTranslationText(trackLine.originalText);
      if (text == null) continue;
      var bestIndex = -1;
      var bestDistance = toleranceMs + 1;
      for (var i = 0; i < originals.length; i++) {
        if (usedOrigIndices.contains(i)) continue;
        final orig = originals[i];
        if (!orig.isSynced || orig.originalText.trim().isEmpty) continue;
        final distance = (orig.startMs - trackLine.startMs).abs();
        if (distance < bestDistance) {
          bestDistance = distance;
          bestIndex = i;
        }
      }
      if (bestIndex == -1) continue;
      assign(bestIndex, text);
    }
  }

  static int _leadingLrcTimestampsEnd(String line) {
    var cursor = 0;
    while (cursor < line.length) {
      final match = _lrcTimestamp.matchAsPrefix(line, cursor);
      if (match == null) break;
      cursor = match.end;
    }
    return cursor;
  }

  static LyricDocument _parseLrc(
    String raw, {
    required LyricFormat detected,
    String? source,
    required bool splitInlineTranslation,
  }) {
    final metadata = _MetadataBuilder();
    final lines = <LyricLine>[];

    for (final rawLine in raw.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final tag = _metadataTag.firstMatch(line);
      if (tag != null) {
        metadata.applyTag(tag.group(1)!, tag.group(2)!);
        continue;
      }
      lines.addAll(
        _parseLrcLine(line, splitInlineTranslation: splitInlineTranslation),
      );
    }

    _stableSort(lines);
    _mergeSameTimestampLrcLines(lines);

    return LyricDocument(
      metadata: metadata.build(source: source, rawFormat: detected),
      lines: List<LyricLine>.unmodifiable(lines),
    );
  }

  static List<LyricLine> _parseLrcLine(
    String line, {
    required bool splitInlineTranslation,
  }) {
    final leadingEnd = _leadingLrcTimestampsEnd(line);
    if (leadingEnd == 0) return const [];

    final leadingMatches = _lrcTimestamp
        .allMatches(line.substring(0, leadingEnd))
        .toList();
    final leadingTimes = leadingMatches.map(_parseLrcMatch).toList();
    final body = line.substring(leadingEnd);

    final baseStartMs = leadingTimes.first;

    // 1. 尖括号增强 LRC: [00:12.00]<00:12.00>Hel<00:12.40>lo<00:12.90>
    final angleMatches = _angleTimestamp.allMatches(body).toList();
    if (angleMatches.isNotEmpty) {
      return [
        for (final startMs in leadingTimes)
          _parseEnhancedLrcLine(
            startMs,
            body,
            angleMatches,
            timestampDeltaMs: startMs - baseStartMs,
            splitInlineTranslation: splitInlineTranslation,
          ),
      ];
    }

    // 2. 方括号逐字 LRC: body 中仍存在 [mm:ss.xx]
    final bodyBracketMatches = _lrcTimestamp.allMatches(body).toList();
    if (bodyBracketMatches.isNotEmpty) {
      return [
        for (final startMs in leadingTimes)
          _parseBracketVerbatimLine(
            startMs,
            body,
            bodyBracketMatches,
            timestampDeltaMs: startMs - baseStartMs,
            splitInlineTranslation: splitInlineTranslation,
          ),
      ];
    }

    // 3. 标准行级 LRC（支持 [00:12.00][01:12.00]副歌 多时间戳展开）
    return [
      for (final startMs in leadingTimes)
        _buildStandardLrcLine(
          startMs,
          body,
          splitInlineTranslation: splitInlineTranslation,
        ),
    ];
  }

  static LyricLine _parseEnhancedLrcLine(
    int lineStartMs,
    String body,
    List<RegExpMatch> angleMatches, {
    int timestampDeltaMs = 0,
    required bool splitInlineTranslation,
  }) {
    final syllables = <LyricSyllable>[];
    var lastTimeMs = lineStartMs;
    String? translation;
    int? lineEndMs;

    // 处理首字未带尖括号的情况: [00:12.00]Hel<00:12.40>lo<00:12.90>
    final prefix = body.substring(0, angleMatches.first.start);
    if (prefix.trim().isNotEmpty) {
      final firstAngleMs = math.max(
        0,
        _parseLrcMatch(angleMatches.first) + timestampDeltaMs,
      );
      final clampedEnd = math.max(lineStartMs, firstAngleMs);
      syllables.add(
        LyricSyllable(startMs: lineStartMs, endMs: clampedEnd, text: prefix),
      );
      lastTimeMs = clampedEnd;
    }

    for (var i = 0; i < angleMatches.length; i++) {
      final match = angleMatches[i];
      final rawTs = math.max(0, _parseLrcMatch(match) + timestampDeltaMs);
      final segStart = match.end;
      final segEnd = i + 1 < angleMatches.length
          ? angleMatches[i + 1].start
          : body.length;
      final segText = body.substring(segStart, segEnd);

      if (i == angleMatches.length - 1) {
        if (segText.isEmpty) {
          final closed = math.max(lastTimeMs, rawTs);
          _closeLastSyllable(syllables, closed);
          lineEndMs = closed;
          continue;
        }
        final tailMatch = splitInlineTranslation
            ? _inlineTranslationTail.firstMatch(segText)
            : null;
        if (tailMatch != null && syllables.isNotEmpty) {
          final closed = math.max(lastTimeMs, rawTs);
          _closeLastSyllable(syllables, closed);
          lineEndMs = closed;
          translation = cleanTranslationText(tailMatch.group(1));
          continue;
        }
      }

      if (segText.isEmpty) {
        final closed = math.max(lastTimeMs, rawTs);
        _closeLastSyllable(syllables, closed);
        lastTimeMs = closed;
        continue;
      }

      final start = math.max(lastTimeMs, rawTs);
      _closeLastSyllableIfOpen(syllables, start);
      syllables.add(LyricSyllable(startMs: start, text: segText));
      lastTimeMs = start;
    }

    final originalText = syllables.map((s) => s.text).join().trim();
    return LyricLine(
      startMs: lineStartMs,
      endMs: lineEndMs ?? (syllables.isNotEmpty ? syllables.last.endMs : null),
      originalText: originalText,
      syllables: List<LyricSyllable>.unmodifiable(syllables),
      translationText: translation,
    );
  }

  static LyricLine _parseBracketVerbatimLine(
    int lineStartMs,
    String body,
    List<RegExpMatch> matches, {
    int timestampDeltaMs = 0,
    required bool splitInlineTranslation,
  }) {
    final syllables = <LyricSyllable>[];
    var lastTimeMs = lineStartMs;
    int? lineEndMs;
    String? translation;

    final prefix = body.substring(0, matches.first.start);
    if (prefix.trim().isNotEmpty) {
      final firstInlineMs = math.max(
        0,
        _parseLrcMatch(matches.first) + timestampDeltaMs,
      );
      final clampedEnd = math.max(lineStartMs, firstInlineMs);
      syllables.add(
        LyricSyllable(startMs: lineStartMs, endMs: clampedEnd, text: prefix),
      );
      lastTimeMs = clampedEnd;
    }

    for (var i = 0; i < matches.length; i++) {
      final rawTs = math.max(0, _parseLrcMatch(matches[i]) + timestampDeltaMs);
      final segStart = matches[i].end;
      final segEnd = i + 1 < matches.length
          ? matches[i + 1].start
          : body.length;
      final segText = body.substring(segStart, segEnd);
      final isLast = i == matches.length - 1;

      if (isLast) {
        if (segText.isEmpty) {
          final closed = math.max(lastTimeMs, rawTs);
          _closeLastSyllable(syllables, closed);
          lineEndMs = closed;
          continue;
        }
        final tailMatch = splitInlineTranslation
            ? _inlineTranslationTail.firstMatch(segText)
            : null;
        if (tailMatch != null && syllables.isNotEmpty) {
          final closed = math.max(lastTimeMs, rawTs);
          _closeLastSyllable(syllables, closed);
          lineEndMs = closed;
          translation = cleanTranslationText(tailMatch.group(1));
          continue;
        }
      }

      if (segText.isEmpty) {
        // 相邻闭合时间戳 [end][start] 中的 end：闭合前一个音节，不产生空音节
        if (syllables.isNotEmpty) {
          final closed = math.max(lastTimeMs, rawTs);
          _closeLastSyllable(syllables, closed);
          lastTimeMs = closed;
        } else {
          lastTimeMs = math.max(lastTimeMs, rawTs);
        }
        continue;
      }

      final start = math.max(lastTimeMs, rawTs);
      _closeLastSyllableIfOpen(syllables, start);
      syllables.add(LyricSyllable(startMs: start, text: segText));
      lastTimeMs = start;
    }

    if (syllables.isEmpty) {
      return LyricLine(
        startMs: lineStartMs,
        endMs: lineEndMs,
        originalText: '',
        translationText: translation,
      );
    }

    final originalText = syllables.map((s) => s.text).join().trim();
    return LyricLine(
      startMs: lineStartMs,
      endMs: lineEndMs ?? syllables.last.endMs,
      originalText: originalText,
      syllables: List<LyricSyllable>.unmodifiable(syllables),
      translationText: translation,
    );
  }

  static void _closeLastSyllable(List<LyricSyllable> syllables, int endMs) {
    if (syllables.isEmpty) return;
    final last = syllables.last;
    syllables[syllables.length - 1] = last.copyWith(
      endMs: math.max(last.startMs, endMs),
    );
  }

  static void _closeLastSyllableIfOpen(
    List<LyricSyllable> syllables,
    int endMs,
  ) {
    if (syllables.isEmpty || syllables.last.endMs != null) return;
    _closeLastSyllable(syllables, endMs);
  }

  static LyricLine _buildStandardLrcLine(
    int startMs,
    String body, {
    required bool splitInlineTranslation,
  }) {
    var text = body.trim();
    String? translation;
    if (splitInlineTranslation &&
        startMs > 0 &&
        text.contains(AppConstants.lyricInlineTranslationSeparator)) {
      final index = text.indexOf(AppConstants.lyricInlineTranslationSeparator);
      final left = text.substring(0, index).trimRight();
      final right = cleanTranslationText(
        text.substring(
          index + AppConstants.lyricInlineTranslationSeparator.length,
        ),
      );
      if (left.isNotEmpty) {
        text = left;
        translation = right;
      }
    }
    return LyricLine(
      startMs: startMs,
      originalText: text,
      translationText: translation,
    );
  }

  static void _mergeSameTimestampLrcLines(List<LyricLine> lines) {
    var i = 0;
    while (i + 1 < lines.length) {
      final first = lines[i];
      final second = lines[i + 1];
      if (first.startMs > 0 &&
          first.startMs == second.startMs &&
          !second.hasVerbatimTiming) {
        final secondText = cleanTranslationText(second.originalText);
        var updated = first;
        if (cleanTranslationText(updated.translationText) == null) {
          updated = updated.copyWith(translationText: secondText);
        } else if (cleanTranslationText(updated.romanizationText) == null) {
          updated = updated.copyWith(romanizationText: secondText);
        }
        lines[i] = updated;
        lines.removeAt(i + 1);
      } else {
        i++;
      }
    }
  }

  static List<LyricLine> _parsePlainLines(String raw) {
    return List<LyricLine>.unmodifiable(
      raw
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .map((line) => LyricLine(startMs: -1, originalText: line)),
    );
  }

  static LyricDocument _parseYrc(String raw, {String? source}) {
    final lines = <LyricLine>[];
    for (final rawLine in raw.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('{')) {
        final credit = _parseYrcCredit(line);
        if (credit != null) lines.add(credit);
        continue;
      }
      final match = _timedLine.firstMatch(line);
      if (match == null) continue;
      final startMs = int.tryParse(match.group(1)!);
      final durationMs = int.tryParse(match.group(2)!);
      if (startMs == null || durationMs == null) continue;
      final body = match.group(3)!;
      final timings = _yrcTiming.allMatches(body).toList();
      if (timings.isEmpty) {
        lines.add(
          LyricLine(
            startMs: startMs,
            endMs: startMs + durationMs,
            originalText: body.trim(),
          ),
        );
        continue;
      }
      final syllables = <LyricSyllable>[];
      final pieces = StringBuffer();
      for (var i = 0; i < timings.length; i++) {
        final timing = timings[i];
        final wordStart = int.tryParse(timing.group(1)!);
        final wordDuration = int.tryParse(timing.group(2)!);
        if (wordStart == null || wordDuration == null) continue;
        final textStart = timing.end;
        final textEnd = i + 1 < timings.length
            ? timings[i + 1].start
            : body.length;
        final text = body.substring(textStart, textEnd);
        syllables.add(
          LyricSyllable(
            startMs: wordStart,
            endMs: wordStart + wordDuration,
            text: text,
          ),
        );
        pieces.write(text);
      }
      lines.add(
        LyricLine(
          startMs: startMs,
          endMs: startMs + durationMs,
          originalText: pieces.toString().trim(),
          syllables: List<LyricSyllable>.unmodifiable(syllables),
        ),
      );
    }
    _stableSort(lines);
    return LyricDocument(
      metadata: LyricMetadata(source: source, rawFormat: LyricFormat.yrc),
      lines: List<LyricLine>.unmodifiable(lines),
    );
  }

  static LyricLine? _parseYrcCredit(String line) {
    try {
      final decoded = jsonDecode(line);
      if (decoded case {'t': final int start, 'c': final List<dynamic> items}) {
        final buffer = StringBuffer();
        for (final item in items) {
          if (item case {'tx': final String text}) {
            buffer.write(text);
          }
        }
        final text = buffer.toString().trim();
        if (text.isEmpty) return null;
        return LyricLine(startMs: start, originalText: text);
      }
      return null;
    } on FormatException {
      return null;
    }
  }

  static LyricDocument _parseQrc(String raw, {String? source}) {
    var content = raw;
    final attribute = _xmlLyricContent.firstMatch(raw);
    final alreadyUnescaped = attribute != null;
    if (attribute != null) {
      content = _normalize(
        _xmlUnescape(attribute.group(1) ?? attribute.group(2) ?? ''),
      );
    }
    final metadata = _MetadataBuilder();
    final lines = <LyricLine>[];
    for (final rawLine in content.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final tag = _metadataTag.firstMatch(line);
      if (tag != null) {
        metadata.applyTag(tag.group(1)!, tag.group(2)!);
        continue;
      }
      final match = _timedLine.firstMatch(line);
      if (match == null) continue;
      final startMs = int.tryParse(match.group(1)!);
      final durationMs = int.tryParse(match.group(2)!);
      if (startMs == null || durationMs == null) continue;
      final body = match.group(3)!;
      final timings = _qrcTiming.allMatches(body).toList();
      if (timings.isEmpty) {
        lines.add(
          LyricLine(
            startMs: startMs,
            endMs: startMs + durationMs,
            originalText: (alreadyUnescaped ? body : _xmlUnescape(body)).trim(),
          ),
        );
        continue;
      }
      final syllables = <LyricSyllable>[];
      final pieces = StringBuffer();
      var previousEnd = 0;
      for (final timing in timings) {
        final segment = body.substring(previousEnd, timing.start);
        final text = alreadyUnescaped ? segment : _xmlUnescape(segment);
        final syllableStart = int.tryParse(timing.group(1)!);
        final syllableDuration = int.tryParse(timing.group(2)!);
        previousEnd = timing.end;
        if (syllableStart == null || syllableDuration == null) continue;
        syllables.add(
          LyricSyllable(
            startMs: syllableStart,
            endMs: syllableStart + syllableDuration,
            text: text,
          ),
        );
        pieces.write(text);
      }
      lines.add(
        LyricLine(
          startMs: startMs,
          endMs: startMs + durationMs,
          originalText: pieces.toString().trim(),
          syllables: List<LyricSyllable>.unmodifiable(syllables),
        ),
      );
    }
    _stableSort(lines);
    return LyricDocument(
      metadata: metadata.build(source: source, rawFormat: LyricFormat.qrc),
      lines: List<LyricLine>.unmodifiable(lines),
    );
  }

  static LyricDocument _parseKrc(String raw, {String? source}) {
    final metadata = _MetadataBuilder();
    final lines = <LyricLine>[];
    String? language;

    for (final rawLine in raw.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final languageMatch = _languageTag.firstMatch(line);
      if (languageMatch != null) {
        language = languageMatch.group(1);
        continue;
      }
      final tag = _metadataTag.firstMatch(line);
      if (tag != null) {
        metadata.applyTag(tag.group(1)!, tag.group(2)!);
        continue;
      }
      final match = _timedLine.firstMatch(line);
      if (match == null) continue;
      final startMs = int.tryParse(match.group(1)!);
      final durationMs = int.tryParse(match.group(2)!);
      if (startMs == null || durationMs == null) continue;
      final body = match.group(3)!;
      final timings = _krcTiming.allMatches(body).toList();
      if (timings.isEmpty) {
        lines.add(
          LyricLine(
            startMs: startMs,
            endMs: startMs + durationMs,
            originalText: body.trim(),
          ),
        );
        continue;
      }
      final syllables = <LyricSyllable>[];
      final pieces = StringBuffer();
      for (var i = 0; i < timings.length; i++) {
        final timing = timings[i];
        final relStart = int.tryParse(timing.group(1)!);
        final wordDuration = int.tryParse(timing.group(2)!);
        if (relStart == null || wordDuration == null) continue;
        final textStart = timing.end;
        final textEnd = i + 1 < timings.length
            ? timings[i + 1].start
            : body.length;
        final text = body.substring(textStart, textEnd);
        final syllableStart = startMs + relStart;
        syllables.add(
          LyricSyllable(
            startMs: syllableStart,
            endMs: syllableStart + wordDuration,
            text: text,
          ),
        );
        pieces.write(text);
      }
      lines.add(
        LyricLine(
          startMs: startMs,
          endMs: startMs + durationMs,
          originalText: pieces.toString().trim(),
          syllables: List<LyricSyllable>.unmodifiable(syllables),
        ),
      );
    }

    _applyKrcLanguage(lines, language);
    _stableSort(lines);
    return LyricDocument(
      metadata: metadata.build(source: source, rawFormat: LyricFormat.krc),
      lines: List<LyricLine>.unmodifiable(lines),
    );
  }

  static void _applyKrcLanguage(List<LyricLine> lines, String? encoded) {
    if (encoded == null || encoded.trim().isEmpty) return;
    try {
      final decoded = jsonDecode(
        utf8.decode(
          base64.decode(base64.normalize(encoded.trim())),
          allowMalformed: true,
        ),
      );
      if (decoded is! Map<String, dynamic> || decoded['content'] is! List) {
        return;
      }
      List<String>? translations;
      List<String>? romanizations;
      for (final track in decoded['content'] as List) {
        if (track case {
          'type': final int type,
          'lyricContent': final List<dynamic> rows,
        }) {
          if (type == 1 && translations != null) continue;
          if (type == 0 && romanizations != null) continue;
          if (type != 0 && type != 1) continue;
          final values = <String>[];
          for (final row in rows) {
            if (row is! List) {
              values.add('');
              continue;
            }
            if (type == 0) {
              values.add(
                row
                    .where((v) => v != null)
                    .map((v) => v.toString().trim())
                    .where((value) => value.isNotEmpty)
                    .join(' '),
              );
            } else {
              values.add(
                row
                    .where((v) => v != null)
                    .map((v) => v.toString())
                    .join()
                    .trim(),
              );
            }
          }
          final hasContent = values.any((v) => v.isNotEmpty);
          if (!hasContent) continue;
          if (type == 1) {
            translations = values;
          } else {
            romanizations = values;
          }
        }
      }
      for (var i = 0; i < lines.length; i++) {
        lines[i] = lines[i].copyWith(
          translationText: translations != null && i < translations.length
              ? cleanTranslationText(translations[i])
              : lines[i].translationText,
          romanizationText: romanizations != null && i < romanizations.length
              ? cleanTranslationText(romanizations[i])
              : lines[i].romanizationText,
        );
      }
    } on FormatException {
      // 非法 language 载荷不应丢弃有效原文歌词
    } on ArgumentError {
      // 非法 base64 同理静默忽略
    }
  }

  static LyricDocument _parseTtml(String raw, {String? source}) {
    final withoutComments = raw.replaceAll(_xmlComment, '');
    final lines = <LyricLine>[];
    for (final match in _ttmlParagraph.allMatches(withoutComments)) {
      final attributes = _readXmlAttributes(match.group(1)!);
      final begin = _parseTtmlTime(attributes['begin']);
      if (begin == null) continue;
      final end = _parseTtmlTime(attributes['end']);
      final duration = _parseTtmlTime(attributes['dur']);
      final inner = match.group(2)!;
      if (attributes['ttm:role'] == 'x-bg') {
        lines.add(
          _parseTtmlContent(
            inner,
            begin: begin,
            end: end ?? (duration == null ? null : begin + duration),
            isBackgroundVocal: true,
          ),
        );
        continue;
      }
      final backgrounds = _extractBackgroundSpans(inner);
      if (backgrounds.isEmpty) {
        lines.add(
          _parseTtmlContent(
            inner,
            begin: begin,
            end: end ?? (duration == null ? null : begin + duration),
            isBackgroundVocal: false,
          ),
        );
        continue;
      }
      final paragraphEnd = end ?? (duration == null ? null : begin + duration);
      lines.add(
        _parseTtmlContent(
          _removeXmlRanges(inner, backgrounds),
          begin: begin,
          end: paragraphEnd,
          isBackgroundVocal: false,
        ),
      );
      for (final background in backgrounds) {
        final backgroundAttributes = _readXmlAttributes(
          inner.substring(background.start, background.openEnd),
        );
        final backgroundContent = inner.substring(
          background.contentStart,
          background.contentEnd,
        );
        final backgroundLine = _parseTtmlContent(
          backgroundContent,
          begin: _parseTtmlTime(backgroundAttributes['begin']) ?? begin,
          end: null,
          isBackgroundVocal: true,
        );
        final inferredBegin = backgroundLine.syllables.isNotEmpty
            ? backgroundLine.syllables.first.startMs
            : backgroundLine.startMs;
        final inferredEnd = backgroundLine.syllables.isNotEmpty
            ? backgroundLine.syllables.last.endMs
            : _parseTtmlTime(backgroundAttributes['end']) ??
                  (_parseTtmlTime(backgroundAttributes['dur']) == null
                      ? paragraphEnd
                      : inferredBegin +
                            _parseTtmlTime(backgroundAttributes['dur'])!);
        final finalBegin =
            _parseTtmlTime(backgroundAttributes['begin']) ?? inferredBegin;
        lines.add(
          backgroundLine.copyWith(
            startMs: finalBegin,
            endMs:
                _parseTtmlTime(backgroundAttributes['end']) ??
                (_parseTtmlTime(backgroundAttributes['dur']) == null
                    ? inferredEnd
                    : finalBegin +
                          _parseTtmlTime(backgroundAttributes['dur'])!),
            isBackgroundVocal: true,
          ),
        );
      }
    }
    _stableSort(lines);
    final titleMatch = _ttmlTitle.firstMatch(withoutComments);
    final rawTitle = titleMatch == null
        ? null
        : _stripXmlTags(titleMatch.group(1)!).trim();
    return LyricDocument(
      metadata: LyricMetadata(
        title: rawTitle != null && rawTitle.isNotEmpty ? rawTitle : null,
        source: source,
        rawFormat: LyricFormat.ttml,
      ),
      lines: List<LyricLine>.unmodifiable(lines),
    );
  }

  static final RegExp _ttmlSpanOpen = RegExp(
    r'<\s*span\b([^>]*)>',
    caseSensitive: false,
  );
  static final RegExp _ttmlSpanClose = RegExp(
    r'<\s*/\s*span\s*>',
    caseSensitive: false,
  );

  /// Finds balanced background spans so nested spans cannot truncate a block.
  static List<
    ({int start, int openEnd, int contentStart, int contentEnd, int end})
  >
  _extractBackgroundSpans(String content) {
    final result =
        <
          ({int start, int openEnd, int contentStart, int contentEnd, int end})
        >[];
    final openTags =
        <({int start, int openEnd, int contentStart, String attributes})>[];
    final tags = <({int start, int end, bool closing, String attributes})>[];
    for (final match in _ttmlSpanOpen.allMatches(content)) {
      final rawAttrs = match.group(1)!;
      if (rawAttrs.trimRight().endsWith('/')) {
        // Ignore self-closing <span .../> so the open-tag stack stays balanced.
        continue;
      }
      tags.add((
        start: match.start,
        end: match.end,
        closing: false,
        attributes: rawAttrs,
      ));
    }
    for (final match in _ttmlSpanClose.allMatches(content)) {
      tags.add((
        start: match.start,
        end: match.end,
        closing: true,
        attributes: '',
      ));
    }
    tags.sort((a, b) => a.start.compareTo(b.start));
    for (final tag in tags) {
      if (!tag.closing) {
        openTags.add((
          start: tag.start,
          openEnd: tag.end,
          contentStart: tag.end,
          attributes: tag.attributes,
        ));
        continue;
      }
      if (openTags.isEmpty) continue;
      final open = openTags.removeLast();
      final attributes = _readXmlAttributes(open.attributes);
      if (attributes['ttm:role'] == 'x-bg') {
        final outerBackground = openTags.any(
          (parent) =>
              _readXmlAttributes(parent.attributes)['ttm:role'] == 'x-bg',
        );
        if (outerBackground) continue;
        result.add((
          start: open.start,
          openEnd: open.openEnd,
          contentStart: open.contentStart,
          contentEnd: tag.start,
          end: tag.end,
        ));
      }
    }
    result.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      if (byStart != 0) return byStart;
      return b.end.compareTo(a.end);
    });
    return result;
  }

  static String _removeXmlRanges(
    String content,
    List<({int start, int openEnd, int contentStart, int contentEnd, int end})>
    ranges,
  ) {
    final buffer = StringBuffer();
    var cursor = 0;
    for (final range in ranges) {
      if (range.start < cursor) continue;
      buffer.write(content.substring(cursor, range.start));
      cursor = range.end;
    }
    buffer.write(content.substring(cursor));
    return buffer.toString();
  }

  static LyricLine _parseTtmlContent(
    String content, {
    required int begin,
    int? end,
    required bool isBackgroundVocal,
  }) {
    final syllables = <LyricSyllable>[];
    String? translation;
    String? romanization;
    final original = StringBuffer();
    final hasSpanChildren = _ttmlSpanOpen.hasMatch(content);

    for (final token in _scanTopLevelTtmlTokens(content)) {
      if (token.plainText != null) {
        final unescaped = _xmlUnescape(token.plainText!);
        // 含子 span 的格式化 XML 中，忽略标签间换行缩进；行内空格附加到上一音节以保留英文词间空白
        if (hasSpanChildren && unescaped.trim().isEmpty) {
          if (!unescaped.contains('\n')) {
            if (syllables.isNotEmpty) {
              final prev = syllables.last;
              syllables[syllables.length - 1] = prev.copyWith(
                text: '${prev.text}$unescaped',
              );
            }
            original.write(unescaped);
          }
          continue;
        }
        original.write(unescaped);
        continue;
      }
      final attributes = _readXmlAttributes(token.attributes!);
      final role = attributes['ttm:role'];
      final text = _stripXmlTags(token.innerContent!);
      if (role == 'x-translation') {
        final cleaned = cleanTranslationText(text);
        if (cleaned != null) translation ??= cleaned;
      } else if (role == 'x-roman') {
        final cleaned = cleanTranslationText(text);
        if (cleaned != null) romanization ??= cleaned;
      } else {
        final spanBegin = _parseTtmlTime(attributes['begin']);
        final spanEnd = _parseTtmlTime(attributes['end']);
        final spanDuration = _parseTtmlTime(attributes['dur']);
        if (spanBegin != null) {
          final syllableEnd =
              spanEnd ??
              (spanDuration == null ? null : spanBegin + spanDuration);
          syllables.add(
            LyricSyllable(startMs: spanBegin, endMs: syllableEnd, text: text),
          );
          original.write(text);
        } else {
          original.write(text);
        }
      }
    }

    return LyricLine(
      startMs: begin,
      endMs: end,
      originalText: original.toString().trim(),
      syllables: List<LyricSyllable>.unmodifiable(syllables),
      translationText: translation,
      romanizationText: romanization,
      isBackgroundVocal: isBackgroundVocal,
    );
  }

  /// Scans top-level text segments and balanced `<span>` blocks so nested
  /// `<span>` elements (e.g., word-timed `x-roman`) and self-closing `<span/>`
  /// tags cannot split or misattribute sibling spans.
  static List<({String? plainText, String? attributes, String? innerContent})>
  _scanTopLevelTtmlTokens(String content) {
    final events =
        <
          ({
            int start,
            int end,
            bool closing,
            bool selfClosing,
            String attributes,
          })
        >[];
    for (final match in _ttmlSpanOpen.allMatches(content)) {
      final rawAttrs = match.group(1)!;
      final selfClosing = rawAttrs.trimRight().endsWith('/');
      final cleanedAttrs = selfClosing
          ? rawAttrs.trimRight().substring(0, rawAttrs.trimRight().length - 1)
          : rawAttrs;
      events.add((
        start: match.start,
        end: match.end,
        closing: false,
        selfClosing: selfClosing,
        attributes: cleanedAttrs,
      ));
    }
    for (final match in _ttmlSpanClose.allMatches(content)) {
      events.add((
        start: match.start,
        end: match.end,
        closing: true,
        selfClosing: false,
        attributes: '',
      ));
    }
    events.sort((a, b) => a.start.compareTo(b.start));

    final tokens =
        <({String? plainText, String? attributes, String? innerContent})>[];
    var cursor = 0;
    var depth = 0;
    int? topContentStart;
    String? topAttributes;

    void emitPlainText(int from, int to) {
      if (to <= from) return;
      final segment = content.substring(from, to);
      final stripped = segment.replaceAll(_xmlTag, '');
      if (stripped.isNotEmpty) {
        tokens.add((plainText: stripped, attributes: null, innerContent: null));
      }
    }

    for (final event in events) {
      if (event.selfClosing) {
        if (depth == 0) {
          emitPlainText(cursor, event.start);
          tokens.add((
            plainText: null,
            attributes: event.attributes,
            innerContent: '',
          ));
          cursor = event.end;
        }
        continue;
      }
      if (!event.closing) {
        if (depth == 0) {
          emitPlainText(cursor, event.start);
          topContentStart = event.end;
          topAttributes = event.attributes;
        }
        depth++;
        continue;
      }
      if (depth == 0) {
        emitPlainText(cursor, event.start);
        cursor = event.end;
        continue;
      }
      depth--;
      if (depth == 0 && topContentStart != null && topAttributes != null) {
        tokens.add((
          plainText: null,
          attributes: topAttributes,
          innerContent: content.substring(topContentStart, event.start),
        ));
        topContentStart = null;
        topAttributes = null;
        cursor = event.end;
      }
    }

    if (depth == 0) {
      emitPlainText(cursor, content.length);
    } else if (topContentStart != null && topAttributes != null) {
      tokens.add((
        plainText: null,
        attributes: topAttributes,
        innerContent: content.substring(topContentStart),
      ));
    }
    return tokens;
  }

  static String _stripXmlTags(String value) {
    return _xmlUnescape(value.replaceAll(_xmlTag, ''));
  }

  static Map<String, String> _readXmlAttributes(String value) {
    final result = <String, String>{};
    for (final match in _xmlAttributes.allMatches(value)) {
      result[match.group(1)!] = _xmlUnescape(
        match.group(2) ?? match.group(3) ?? '',
      );
    }
    return result;
  }

  static int? _safeRoundNonNegativeMs(double? value) {
    if (value == null || !value.isFinite || value < 0) return null;
    if (value > 0x7FFFFFFF) return null;
    return value.round();
  }

  static int? _parseTtmlTime(String? value) {
    if (value == null) return null;
    final text = value.trim().toLowerCase();
    if (text.isEmpty) return null;
    if (text.endsWith('ms')) {
      final ms = double.tryParse(text.substring(0, text.length - 2).trim());
      return _safeRoundNonNegativeMs(ms);
    }
    if (text.endsWith('s')) {
      final seconds = double.tryParse(
        text.substring(0, text.length - 1).trim(),
      );
      return _safeRoundNonNegativeMs(seconds == null ? null : seconds * 1000);
    }
    if (text.contains(':')) {
      final parts = text.split(':');
      if (parts case [final h, final m, final s]) {
        final hours = int.tryParse(h);
        final minutes = int.tryParse(m);
        final seconds = double.tryParse(s);
        if (hours == null ||
            minutes == null ||
            seconds == null ||
            hours < 0 ||
            minutes < 0 ||
            seconds < 0) {
          return null;
        }
        return _safeRoundNonNegativeMs(
          hours * 3600000.0 + minutes * 60000.0 + seconds * 1000.0,
        );
      }
      if (parts case [final m, final s]) {
        final minutes = int.tryParse(m);
        final seconds = double.tryParse(s);
        if (minutes == null || seconds == null || minutes < 0 || seconds < 0) {
          return null;
        }
        return _safeRoundNonNegativeMs(minutes * 60000.0 + seconds * 1000.0);
      }
      return null;
    }
    final seconds = double.tryParse(text);
    return _safeRoundNonNegativeMs(seconds == null ? null : seconds * 1000);
  }

  static int _parseLrcMatch(RegExpMatch match) {
    final minutes = int.parse(match.group(1)!);
    final seconds = int.parse(match.group(2)!);
    final fraction = match.group(3);
    final millis = switch (fraction) {
      null || '' => 0,
      final f when f.length == 1 => int.parse(f) * 100,
      final f when f.length == 2 => int.parse(f) * 10,
      final f => int.parse(f),
    };
    return minutes * 60000 + seconds * 1000 + millis;
  }

  static void _stableSort(List<LyricLine> lines) {
    final indexed = lines.indexed.toList();
    indexed.sort((a, b) {
      final byTime = a.$2.startMs.compareTo(b.$2.startMs);
      return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
    });
    lines
      ..clear()
      ..addAll(indexed.map((entry) => entry.$2));
  }

  static String _xmlUnescape(String value) {
    return value.replaceAllMapped(_xmlEntity, (match) {
      final entity = match.group(1)!;
      return switch (entity) {
        'amp' => '&',
        'lt' => '<',
        'gt' => '>',
        'quot' => '"',
        'apos' => "'",
        final hex when hex.startsWith('#x') || hex.startsWith('#X') =>
          _decodeCodePoint(int.tryParse(hex.substring(2), radix: 16)) ??
              match.group(0)!,
        final dec when dec.startsWith('#') =>
          _decodeCodePoint(int.tryParse(dec.substring(1))) ?? match.group(0)!,
        _ => match.group(0)!,
      };
    });
  }

  static String? _decodeCodePoint(int? codePoint) {
    if (codePoint == null || codePoint < 0 || codePoint > 0x10FFFF) {
      return null;
    }
    return String.fromCharCode(codePoint);
  }
}
