import 'dart:math' as math;

import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/lyric_parser.dart';

/// 无状态多格式歌词序列化器。
class LyricFormatter {
  LyricFormatter._();

  /// 格式化 LRC 时间戳（`precision == 2` 输出 `mm:ss.xx`，`precision == 3` 输出 `mm:ss.xxx`）。
  /// 正确处理百分秒四舍五入进位（如 `59995ms` → `01:00.00`）。
  static String formatTimestamp(
    int ms, {
    int precision = AppConstants.defaultLyricTimestampPrecision,
  }) {
    final safeMs = math.max(0, ms);
    final isMillis = precision >= AppConstants.lyricTimestampPrecisionMax;
    final scale = isMillis ? 1000 : 100;
    final unitMs = 1000 ~/ scale;
    final totalUnits = (safeMs + unitMs ~/ 2) ~/ unitMs;
    final totalSeconds = totalUnits ~/ scale;
    final fraction = totalUnits % scale;
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    final digits = isMillis ? 3 : 2;
    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}.'
        '${fraction.toString().padLeft(digits, '0')}';
  }

  /// 格式化 TTML 时间戳（小于 1 小时输出 `MM:SS.mmm`，否则输出 `HH:MM:SS.mmm`）。
  static String formatTtmlTimestamp(int ms) {
    final safeMs = math.max(0, ms);
    final totalSeconds = safeMs ~/ 1000;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final millis = safeMs % 1000;
    final prefix = hours > 0 ? '${hours.toString().padLeft(2, '0')}:' : '';
    return '$prefix${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}.'
        '${millis.toString().padLeft(3, '0')}';
  }

  /// 按指定 [options] 将统一歌词文档序列化为目标格式字符串。
  static String format(
    LyricDocument document, {
    LyricFormatOptions options = const LyricFormatOptions(),
  }) {
    if (document.isEmpty) return '';
    final precision = options.timestampPrecision.clamp(
      AppConstants.lyricTimestampPrecisionMin,
      AppConstants.lyricTimestampPrecisionMax,
    );
    if (options.outputFormat == LyricOutputFormat.ttml) {
      return _formatTtml(document, options);
    }

    final lines = _prepareLines(document, options);
    if (lines.isEmpty) return '';

    // 纯文本未同步歌词直接输出原文，不伪造 [00:00.00]
    if (document.syncType == LyricSyncType.plain) {
      return lines.map((line) => line.originalText.trim()).join('\n');
    }

    final buffer = <String>[];
    if (options.includeMetadataHeaders || document.metadata.offsetMs != 0) {
      _appendLrcHeaders(buffer, document.metadata, options);
    }
    for (final line in lines) {
      final rendered = _formatLrcLine(line, options, precision: precision);
      if (rendered.isNotEmpty) buffer.add(rendered);
    }
    return buffer.join('\n');
  }

  static void _appendLrcHeaders(
    List<String> output,
    LyricMetadata metadata,
    LyricFormatOptions options,
  ) {
    if (options.includeMetadataHeaders) {
      _appendHeader(output, 'ti', metadata.title);
      _appendHeader(output, 'ar', metadata.artist);
      _appendHeader(output, 'al', metadata.album);
      _appendHeader(output, 'by', _formatByHeader(metadata));
      _appendHeader(output, 're', AppConstants.appName);
      _appendHeader(output, 've', AppConstants.appVersion);
    }
    if (metadata.offsetMs != 0) {
      output.add('[offset:${metadata.offsetMs}]');
    }
  }

  static String? _formatByHeader(LyricMetadata metadata) {
    final by = metadata.by?.trim();
    final source = _formatSourceLabel(metadata.source);
    if (by != null && by.isNotEmpty) {
      if (source != null && !by.toLowerCase().contains(source.toLowerCase())) {
        return '$by ($source)';
      }
      return by;
    }
    return source;
  }

  static String? _formatSourceLabel(String? rawSource) {
    final trimmed = rawSource?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return switch (trimmed.toLowerCase()) {
      'netease' => 'NetEase Cloud Music',
      'qq' => 'QQ Music',
      'kugou' => 'Kugou Music',
      'amll' => 'AMLL-TTML-DB',
      'lrclib' => 'LRCLIB',
      _ => trimmed,
    };
  }

  static void _appendHeader(List<String> output, String key, String? value) {
    final text = value?.trim();
    if (text != null && text.isNotEmpty) output.add('[$key:$text]');
  }

  static List<LyricLine> _prepareLines(
    LyricDocument document,
    LyricFormatOptions options,
  ) {
    final result = <LyricLine>[];
    for (final line in document.lines) {
      if (options.stripEmptyLines && line.isEmpty) continue;
      result.add(
        LyricLine(
          startMs: line.startMs,
          endMs: line.endMs,
          originalText: line.originalText,
          syllables: line.syllables,
          translationText: LyricParser.cleanTranslationText(
            line.translationText,
          ),
          romanizationText: LyricParser.cleanTranslationText(
            line.romanizationText,
          ),
          isBackgroundVocal: line.isBackgroundVocal,
        ),
      );
    }
    return result;
  }

  static List<LyricTrackType> _orderedTracks(LyricFormatOptions options) {
    if (options.translationLayout == LyricTranslationLayout.none ||
        options.trackOrder.isEmpty) {
      return const [LyricTrackType.original];
    }
    final seen = <LyricTrackType>{};
    return options.trackOrder.where(seen.add).toList();
  }

  static String? _trackText(LyricLine line, LyricTrackType track) {
    return switch (track) {
      LyricTrackType.original =>
        line.originalText.trim().isEmpty ? null : line.originalText,
      LyricTrackType.translation => LyricParser.cleanTranslationText(
        line.translationText,
      ),
      LyricTrackType.romanization => LyricParser.cleanTranslationText(
        line.romanizationText,
      ),
    };
  }

  static String _formatLrcLine(
    LyricLine line,
    LyricFormatOptions options, {
    required int precision,
  }) {
    final tracks = _orderedTracks(options);
    final timestamp = formatTimestamp(line.startMs, precision: precision);

    if (options.translationLayout == LyricTranslationLayout.sameTimestamp ||
        options.translationLayout == LyricTranslationLayout.none) {
      final output = <String>[];
      for (final track in tracks) {
        final text = _trackText(line, track);
        if (text == null) continue;
        if (track == LyricTrackType.original) {
          final rendered = _formatOriginalTrack(
            line,
            options.outputFormat,
            precision: precision,
            includeLeadingTimestamp: true,
          );
          if (rendered.isNotEmpty) output.add(rendered);
        } else {
          output.add('[$timestamp]$text');
        }
      }
      return output.join('\n');
    }

    // slashInline: 同行 ` / ` 拼接
    final segments = <String>[];
    for (final track in tracks) {
      final text = _trackText(line, track);
      if (text == null) continue;
      final isFirst = segments.isEmpty;
      if (track == LyricTrackType.original) {
        final rendered = _formatOriginalTrack(
          line,
          options.outputFormat,
          precision: precision,
          includeLeadingTimestamp: isFirst,
        );
        if (rendered.isNotEmpty) segments.add(rendered);
      } else {
        segments.add(isFirst ? '[$timestamp]$text' : text);
      }
    }
    return segments.join(AppConstants.lyricInlineTranslationSeparator);
  }

  static String _formatOriginalTrack(
    LyricLine line,
    LyricOutputFormat outputFormat, {
    required int precision,
    required bool includeLeadingTimestamp,
  }) {
    final prefix = includeLeadingTimestamp
        ? '[${formatTimestamp(line.startMs, precision: precision)}]'
        : '';
    return switch (outputFormat) {
      LyricOutputFormat.verbatimLrc => _formatVerbatim(
        line,
        precision: precision,
        includeLeadingTimestamp: includeLeadingTimestamp,
      ),
      LyricOutputFormat.enhancedLrc => _formatEnhanced(
        line,
        precision: precision,
        includeLeadingTimestamp: includeLeadingTimestamp,
      ),
      LyricOutputFormat.lineLrc => '$prefix${line.originalText}',
      LyricOutputFormat.ttml => '',
    };
  }

  static String _formatVerbatim(
    LyricLine line, {
    required int precision,
    required bool includeLeadingTimestamp,
  }) {
    if (line.syllables.isEmpty) {
      final prefix = includeLeadingTimestamp
          ? '[${formatTimestamp(line.startMs, precision: precision)}]'
          : '';
      return '$prefix${line.originalText}';
    }
    final buffer = StringBuffer();
    var lastEmittedMs = math.max(0, line.startMs);
    for (var i = 0; i < line.syllables.length; i++) {
      final syllable = line.syllables[i];
      final timestamp = math.max(syllable.startMs, lastEmittedMs);
      buffer
        ..write('[${formatTimestamp(timestamp, precision: precision)}]')
        ..write(syllable.text);
      lastEmittedMs = timestamp;

      final next = i + 1 < line.syllables.length ? line.syllables[i + 1] : null;
      if (next != null) {
        final nextStart = math.max(next.startMs, lastEmittedMs);
        final end = syllable.endMs;
        if (end != null && end > lastEmittedMs && nextStart > end) {
          buffer.write('[${formatTimestamp(end, precision: precision)}]');
          lastEmittedMs = end;
        }
      }
    }
    final end = line.endMs ?? line.syllables.last.endMs;
    if (end != null) {
      final clampedEnd = math.max(end, lastEmittedMs);
      buffer.write('[${formatTimestamp(clampedEnd, precision: precision)}]');
    }
    return buffer.toString();
  }

  static String _formatEnhanced(
    LyricLine line, {
    required int precision,
    required bool includeLeadingTimestamp,
  }) {
    final prefix = includeLeadingTimestamp
        ? '[${formatTimestamp(line.startMs, precision: precision)}]'
        : '';
    if (line.syllables.isEmpty) return '$prefix${line.originalText}';
    final buffer = StringBuffer(prefix);
    var lastEmittedMs = math.max(0, line.startMs);
    for (final syllable in line.syllables) {
      final timestamp = math.max(syllable.startMs, lastEmittedMs);
      buffer
        ..write('<${formatTimestamp(timestamp, precision: precision)}>')
        ..write(syllable.text);
      lastEmittedMs = timestamp;
    }
    final end = line.endMs ?? line.syllables.last.endMs;
    if (end != null) {
      buffer.write(
        '<${formatTimestamp(math.max(end, lastEmittedMs), precision: precision)}>',
      );
    }
    return buffer.toString();
  }

  static String _formatTtml(
    LyricDocument document,
    LyricFormatOptions options,
  ) {
    final tracks = _orderedTracks(options);
    final lineList = _prepareLines(document, options);
    if (lineList.isEmpty) return '';

    final buffer = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln(
        '<tt xmlns="http://www.w3.org/ns/ttml" '
        'xmlns:ttm="http://www.w3.org/ns/ttml#metadata">',
      );

    if (options.includeMetadataHeaders) {
      _appendTtmlHead(buffer, document.metadata);
    }

    buffer
      ..writeln('  <body>')
      ..writeln('    <div>');

    for (var i = 0; i < lineList.length; i++) {
      final line = lineList[i];
      final begin = math.max(0, line.startMs);
      final syllableEnd = line.syllables.isEmpty
          ? null
          : line.syllables.last.endMs;
      final nextStart = i + 1 < lineList.length
          ? lineList[i + 1].startMs
          : null;
      final end =
          line.endMs ??
          syllableEnd ??
          (nextStart != null && nextStart > begin
              ? nextStart
              : begin + AppConstants.lyricFallbackLineDurationMs);
      final safeEnd = math.max(end, begin);
      final role = line.isBackgroundVocal ? ' ttm:role="x-bg"' : '';

      buffer
        ..write('      <p begin="${formatTtmlTimestamp(begin)}" ')
        ..write('end="${formatTtmlTimestamp(safeEnd)}"$role>');

      if (line.syllables.isEmpty) {
        buffer.write(_xmlEscape(line.originalText));
      } else {
        var lastEmittedMs = begin;
        for (final syllable in line.syllables) {
          final syllableStart = math.max(syllable.startMs, lastEmittedMs);
          final syllableSafeEnd = math.max(
            syllable.endMs ?? syllableStart,
            syllableStart,
          );
          buffer
            ..write(
              '<span begin="${formatTtmlTimestamp(syllableStart)}" '
              'end="${formatTtmlTimestamp(syllableSafeEnd)}">',
            )
            ..write(_xmlEscape(syllable.text))
            ..write('</span>');
          lastEmittedMs = syllableSafeEnd;
        }
      }

      if (tracks.contains(LyricTrackType.translation)) {
        final translation = line.translationText;
        if (translation != null) {
          buffer
            ..write('<span ttm:role="x-translation">')
            ..write(_xmlEscape(translation))
            ..write('</span>');
        }
      }
      if (tracks.contains(LyricTrackType.romanization)) {
        final romanization = line.romanizationText;
        if (romanization != null) {
          buffer
            ..write('<span ttm:role="x-roman">')
            ..write(_xmlEscape(romanization))
            ..write('</span>');
        }
      }
      buffer.writeln('</p>');
    }

    buffer
      ..writeln('    </div>')
      ..writeln('  </body>')
      ..write('</tt>');
    return buffer.toString();
  }

  static void _appendTtmlHead(StringBuffer buffer, LyricMetadata metadata) {
    final title = metadata.title?.trim();
    final descParts = <String>[
      if (metadata.artist != null && metadata.artist!.trim().isNotEmpty)
        'Artist: ${metadata.artist!.trim()}',
      if (metadata.album != null && metadata.album!.trim().isNotEmpty)
        'Album: ${metadata.album!.trim()}',
      if (_formatByHeader(metadata) case final by?) 'Source: $by',
      'Generated by ${AppConstants.appName} ${AppConstants.appVersion}',
    ];
    buffer
      ..writeln('  <head>')
      ..writeln('    <metadata>');
    if (title != null && title.isNotEmpty) {
      buffer.writeln('      <ttm:title>${_xmlEscape(title)}</ttm:title>');
    }
    buffer
      ..writeln(
        '      <ttm:desc>${_xmlEscape(descParts.join(' | '))}</ttm:desc>',
      )
      ..writeln('    </metadata>')
      ..writeln('  </head>');
  }

  static String _xmlEscape(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}
