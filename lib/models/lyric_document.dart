import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:bragimint/constants.dart';

/// 歌词行中的单个逐字/音节片段。
@immutable
class LyricSyllable {
  const LyricSyllable({required this.startMs, this.endMs, required this.text});

  final int startMs;
  final int? endMs;
  final String text;

  bool get isValid => startMs >= 0 && (endMs == null || endMs! >= startMs);

  LyricSyllable copyWith({
    int? startMs,
    int? endMs,
    bool clearEndMs = false,
    String? text,
  }) {
    return LyricSyllable(
      startMs: startMs ?? this.startMs,
      endMs: clearEndMs ? null : (endMs ?? this.endMs),
      text: text ?? this.text,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is LyricSyllable &&
            other.startMs == startMs &&
            other.endMs == endMs &&
            other.text == text;
  }

  @override
  int get hashCode => Object.hash(startMs, endMs, text);

  @override
  String toString() =>
      'LyricSyllable(startMs: $startMs, endMs: $endMs, text: $text)';
}

/// 统一歌词中间表示中的单行歌词。
@immutable
class LyricLine {
  const LyricLine({
    required this.startMs,
    this.endMs,
    required this.originalText,
    this.syllables = const [],
    this.translationText,
    this.romanizationText,
    this.isBackgroundVocal = false,
  });

  final int startMs;
  final int? endMs;
  final String originalText;
  final List<LyricSyllable> syllables;
  final String? translationText;
  final String? romanizationText;
  final bool isBackgroundVocal;

  bool get hasVerbatimTiming => syllables.isNotEmpty;

  bool get isSynced => startMs >= 0;

  bool get isEmpty =>
      originalText.trim().isEmpty &&
      (translationText?.trim().isEmpty ?? true) &&
      (romanizationText?.trim().isEmpty ?? true);

  LyricLine copyWith({
    int? startMs,
    int? endMs,
    bool clearEndMs = false,
    String? originalText,
    List<LyricSyllable>? syllables,
    String? translationText,
    bool clearTranslationText = false,
    String? romanizationText,
    bool clearRomanizationText = false,
    bool? isBackgroundVocal,
  }) {
    return LyricLine(
      startMs: startMs ?? this.startMs,
      endMs: clearEndMs ? null : (endMs ?? this.endMs),
      originalText: originalText ?? this.originalText,
      syllables: syllables ?? this.syllables,
      translationText: clearTranslationText
          ? null
          : (translationText ?? this.translationText),
      romanizationText: clearRomanizationText
          ? null
          : (romanizationText ?? this.romanizationText),
      isBackgroundVocal: isBackgroundVocal ?? this.isBackgroundVocal,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is LyricLine &&
            other.startMs == startMs &&
            other.endMs == endMs &&
            other.originalText == originalText &&
            other.isBackgroundVocal == isBackgroundVocal &&
            other.translationText == translationText &&
            other.romanizationText == romanizationText &&
            listEquals(other.syllables, syllables);
  }

  @override
  int get hashCode => Object.hash(
    startMs,
    endMs,
    originalText,
    Object.hashAll(syllables),
    translationText,
    romanizationText,
    isBackgroundVocal,
  );

  @override
  String toString() =>
      'LyricLine(startMs: $startMs, endMs: $endMs, '
      'originalText: $originalText, syllables: $syllables, '
      'translationText: $translationText, '
      'romanizationText: $romanizationText, '
      'isBackgroundVocal: $isBackgroundVocal)';
}

/// 歌词文档元数据。
@immutable
class LyricMetadata {
  const LyricMetadata({
    this.title,
    this.artist,
    this.album,
    this.by,
    this.offsetMs = 0,
    this.source,
    this.rawFormat = LyricFormat.unknown,
  });

  final String? title;
  final String? artist;
  final String? album;
  final String? by;
  final int offsetMs;
  final String? source;
  final LyricFormat rawFormat;

  LyricMetadata copyWith({
    String? title,
    bool clearTitle = false,
    String? artist,
    bool clearArtist = false,
    String? album,
    bool clearAlbum = false,
    String? by,
    bool clearBy = false,
    int? offsetMs,
    String? source,
    bool clearSource = false,
    LyricFormat? rawFormat,
  }) {
    return LyricMetadata(
      title: clearTitle ? null : (title ?? this.title),
      artist: clearArtist ? null : (artist ?? this.artist),
      album: clearAlbum ? null : (album ?? this.album),
      by: clearBy ? null : (by ?? this.by),
      offsetMs: offsetMs ?? this.offsetMs,
      source: clearSource ? null : (source ?? this.source),
      rawFormat: rawFormat ?? this.rawFormat,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is LyricMetadata &&
            other.title == title &&
            other.artist == artist &&
            other.album == album &&
            other.by == by &&
            other.offsetMs == offsetMs &&
            other.source == source &&
            other.rawFormat == rawFormat;
  }

  @override
  int get hashCode =>
      Object.hash(title, artist, album, by, offsetMs, source, rawFormat);

  @override
  String toString() =>
      'LyricMetadata(title: $title, artist: $artist, album: $album, '
      'by: $by, offsetMs: $offsetMs, source: $source, '
      'rawFormat: $rawFormat)';
}

/// 不可变、格式无关的统一歌词文档（IR）。
@immutable
class LyricDocument {
  const LyricDocument({
    this.metadata = const LyricMetadata(),
    this.lines = const [],
  });

  static const LyricDocument empty = LyricDocument();

  static final RegExp _instrumentalNoticePattern = RegExp(
    r'^(?:\[?\s*(?:instrumental|off\s*vocal|inst\.?)\s*\]?'
    r'|\(\s*(?:instrumental|off\s*vocal|inst\.?)\s*\)'
    r'|此歌曲为没有填词的纯音乐[，,\s]*请您?欣赏[。!！]?'
    r'|纯音乐(?:[，,\s]*请您?欣赏[。!！]?)?'
    r'|暂无歌词[。!！]?'
    r'|[♪♫♬\s]+)$',
    caseSensitive: false,
  );
  static final RegExp _creditHeaderLinePattern = RegExp(r'(?:\s-\s|：|:)');

  final LyricMetadata metadata;
  final List<LyricLine> lines;

  bool get isEmpty => lines.isEmpty;

  bool get isNotEmpty => lines.isNotEmpty;

  /// 判断文档是否为平台返回的纯音乐占位歌词（例如「纯音乐，请欣赏」）。
  bool get isInstrumentalPlaceholder {
    final nonEmpty = lines.where((line) => !line.isEmpty).toList();
    if (nonEmpty.isEmpty || nonEmpty.length > 2) return false;
    String primaryText(LyricLine line) {
      final orig = line.originalText.trim();
      if (orig.isNotEmpty) return orig;
      final trans = line.translationText?.trim() ?? '';
      if (trans.isNotEmpty) return trans;
      return line.romanizationText?.trim() ?? '';
    }

    final hasNotice = nonEmpty.any(
      (line) => _instrumentalNoticePattern.hasMatch(primaryText(line)),
    );
    if (!hasNotice) return false;
    return nonEmpty.every((line) {
      final text = primaryText(line);
      if (_instrumentalNoticePattern.hasMatch(text)) return true;
      return line.startMs <= 1000 && _creditHeaderLinePattern.hasMatch(text);
    });
  }

  /// 将文档中所有同步时间戳整体平移 [deltaMs] 毫秒（正数延后，负数提前，不低于 0）。
  /// 保持纯文本行不变、音节与行起止单调关系合法，并保留原有 [metadata]（含 [metadata.offsetMs]）。
  LyricDocument shiftTimestamps(int deltaMs) {
    if (deltaMs == 0 || lines.isEmpty) return this;
    final shiftedLines = lines
        .map((line) {
          if (!line.isSynced) return line;
          final shiftedSyllables = line.syllables.isEmpty
              ? const <LyricSyllable>[]
              : line.syllables
                    .map((syl) {
                      final nextStart = math.max(0, syl.startMs + deltaMs);
                      final nextEnd = syl.endMs == null
                          ? null
                          : math.max(nextStart, syl.endMs! + deltaMs);
                      return syl.copyWith(startMs: nextStart, endMs: nextEnd);
                    })
                    .toList(growable: false);

          var nextLineStart = math.max(0, line.startMs + deltaMs);
          if (shiftedSyllables.isNotEmpty &&
              shiftedSyllables.first.startMs < nextLineStart) {
            nextLineStart = shiftedSyllables.first.startMs;
          }
          int? nextLineEnd;
          if (line.endMs != null) {
            nextLineEnd = math.max(nextLineStart, line.endMs! + deltaMs);
            if (shiftedSyllables.isNotEmpty) {
              final lastSylEnd =
                  shiftedSyllables.last.endMs ?? shiftedSyllables.last.startMs;
              if (lastSylEnd > nextLineEnd) {
                nextLineEnd = lastSylEnd;
              }
            }
          }
          return line.copyWith(
            startMs: nextLineStart,
            endMs: nextLineEnd,
            syllables: shiftedSyllables,
          );
        })
        .toList(growable: false);

    return copyWith(lines: shiftedLines);
  }

  LyricSyncType get syncType {
    final nonEmpty = lines.where((line) => !line.isEmpty);
    if (nonEmpty.isEmpty) return LyricSyncType.none;
    if (nonEmpty.any((line) => line.hasVerbatimTiming)) {
      return LyricSyncType.verbatim;
    }
    if (nonEmpty.any((line) => line.isSynced)) return LyricSyncType.line;
    return LyricSyncType.plain;
  }

  LyricDocument copyWith({LyricMetadata? metadata, List<LyricLine>? lines}) {
    return LyricDocument(
      metadata: metadata ?? this.metadata,
      lines: lines ?? this.lines,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is LyricDocument &&
            other.metadata == metadata &&
            listEquals(other.lines, lines);
  }

  @override
  int get hashCode => Object.hash(metadata, Object.hashAll(lines));

  @override
  String toString() => 'LyricDocument(metadata: $metadata, lines: $lines)';
}

/// 歌词导出与排版选项。
@immutable
class LyricFormatOptions {
  const LyricFormatOptions({
    this.outputFormat = AppConstants.defaultLyricOutputFormat,
    this.translationLayout = AppConstants.defaultLyricTranslationLayout,
    this.trackOrder = AppConstants.defaultLyricTrackOrder,
    this.timestampPrecision = AppConstants.defaultLyricTimestampPrecision,
    this.includeMetadataHeaders = false,
    this.stripEmptyLines = true,
  });

  final LyricOutputFormat outputFormat;
  final LyricTranslationLayout translationLayout;
  final List<LyricTrackType> trackOrder;
  final int timestampPrecision;
  final bool includeMetadataHeaders;
  final bool stripEmptyLines;

  LyricFormatOptions copyWith({
    LyricOutputFormat? outputFormat,
    LyricTranslationLayout? translationLayout,
    List<LyricTrackType>? trackOrder,
    int? timestampPrecision,
    bool? includeMetadataHeaders,
    bool? stripEmptyLines,
  }) {
    return LyricFormatOptions(
      outputFormat: outputFormat ?? this.outputFormat,
      translationLayout: translationLayout ?? this.translationLayout,
      trackOrder: trackOrder ?? this.trackOrder,
      timestampPrecision: timestampPrecision ?? this.timestampPrecision,
      includeMetadataHeaders:
          includeMetadataHeaders ?? this.includeMetadataHeaders,
      stripEmptyLines: stripEmptyLines ?? this.stripEmptyLines,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is LyricFormatOptions &&
            other.outputFormat == outputFormat &&
            other.translationLayout == translationLayout &&
            other.timestampPrecision == timestampPrecision &&
            other.includeMetadataHeaders == includeMetadataHeaders &&
            other.stripEmptyLines == stripEmptyLines &&
            listEquals(other.trackOrder, trackOrder);
  }

  @override
  int get hashCode => Object.hash(
    outputFormat,
    translationLayout,
    Object.hashAll(trackOrder),
    timestampPrecision,
    includeMetadataHeaders,
    stripEmptyLines,
  );

  @override
  String toString() =>
      'LyricFormatOptions(outputFormat: $outputFormat, '
      'translationLayout: $translationLayout, trackOrder: $trackOrder, '
      'timestampPrecision: $timestampPrecision, '
      'includeMetadataHeaders: $includeMetadataHeaders, '
      'stripEmptyLines: $stripEmptyLines)';
}
