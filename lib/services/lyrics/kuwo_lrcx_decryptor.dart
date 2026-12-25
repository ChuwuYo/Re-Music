import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;

import 'package:bragimint/constants.dart';
import 'package:bragimint/models/lyric_document.dart';
import 'package:bragimint/services/lyrics/bounded_zlib.dart';
import 'package:bragimint/services/lyrics/lyric_parser.dart';

/// Decodes Kuwo's encrypted newlyric response and its word-timed LRCX format.
class KuwoLrcxDecryptor {
  KuwoLrcxDecryptor._();

  static final RegExp _syllableTag = RegExp(r'<(-?\d+),(-?\d+)>');
  static final RegExp _timestamp = RegExp(
    r'^\[(\d{1,4}):(\d{2})(?:[.:](\d{1,3}))?\]',
  );
  static final RegExp _metadataTag = RegExp(
    r'^\[(ti|ar|al|by|offset|ml|kuwo):(.*)\]$',
    caseSensitive: false,
  );

  static String buildNewLyricParams(String rid, {bool isLrcx = true}) {
    final normalized = rid.trim();
    final musicRid = normalized.startsWith('MUSIC_')
        ? normalized
        : 'MUSIC_$normalized';
    final payload =
        'user=12345,web,web,web&requester=localhost&req=1&rid=$musicRid'
        '${isLrcx ? '&lrcx=1' : ''}';
    return base64.encode(_xor(utf8.encode(payload)));
  }

  static ({String text, bool isLrcx}) decryptResponseBytes(
    List<int> bytes, {
    bool expectLrcx = true,
  }) {
    final crlfIndex = _indexOfBytes(bytes, [13, 10, 13, 10]);
    final lfIndex = _indexOfBytes(bytes, [10, 10]);
    final int headerEnd;
    final int separatorLength;
    if (crlfIndex >= 0 && (lfIndex < 0 || crlfIndex <= lfIndex)) {
      headerEnd = crlfIndex;
      separatorLength = 4;
    } else if (lfIndex >= 0) {
      headerEnd = lfIndex;
      separatorLength = 2;
    } else {
      throw const FormatException('Missing Kuwo response header separator');
    }
    final header = utf8.decode(bytes.sublist(0, headerEnd));
    if (!header.toLowerCase().startsWith('tp=content')) {
      throw const FormatException('Invalid Kuwo response header');
    }
    var isLrcx = expectLrcx;
    for (final line in header.split(RegExp(r'\r?\n'))) {
      final value = line.trim().toLowerCase();
      if (value == 'lrcx=1') isLrcx = true;
      if (value == 'lrcx=0') isLrcx = false;
    }
    final List<int> decompressed;
    try {
      decompressed = boundedZlibDecode(
        bytes.sublist(headerEnd + separatorLength),
      );
    } on Object catch (error) {
      throw FormatException('Invalid Kuwo zlib payload: $error');
    }
    List<int> decoded = decompressed;
    if (isLrcx) {
      try {
        final encoded = ascii.decode(decompressed).trim();
        decoded = _xor(base64.decode(base64.normalize(encoded)));
      } on FormatException {
        throw const FormatException('Invalid Kuwo base64 payload');
      }
    }
    return (text: _decodeText(decoded), isLrcx: isLrcx);
  }

  static int _indexOfBytes(List<int> bytes, List<int> pattern) {
    for (var i = 0; i + pattern.length <= bytes.length; i++) {
      var matches = true;
      for (var j = 0; j < pattern.length; j++) {
        if (bytes[i + j] != pattern[j]) {
          matches = false;
          break;
        }
      }
      if (matches) return i;
    }
    return -1;
  }

  static List<int> _xor(List<int> bytes) {
    final key = AppConstants.kuwoDecryptKey.codeUnits;
    return [
      for (var i = 0; i < bytes.length; i++) bytes[i] ^ key[i % key.length],
    ];
  }

  static String _decodeText(List<int> bytes) {
    String text;
    try {
      text = utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      text = Platform.isWindows
          ? decodeWindowsGb18030(bytes) ??
                utf8.decode(bytes, allowMalformed: true)
          : utf8.decode(bytes, allowMalformed: true);
    }
    return text.startsWith('\uFEFF') ? text.substring(1) : text;
  }

  /// Decodes GB18030/GBK bytes using Windows `MultiByteToWideChar`.
  /// When [allowMalformed] is `false`, passes `MB_ERR_INVALID_CHARS` so
  /// invalid byte sequences return `null` instead of replacement characters.
  static String? decodeWindowsGb18030(
    List<int> bytes, {
    bool allowMalformed = true,
  }) {
    if (bytes.isEmpty) return '';
    if (bytes.length > 0x3FFFFFFF) return null;
    try {
      final kernel32 = DynamicLibrary.open('kernel32.dll');
      final getProcessHeap = kernel32
          .lookupFunction<IntPtr Function(), int Function()>('GetProcessHeap');
      final heapAlloc = kernel32
          .lookupFunction<
            Pointer<Void> Function(IntPtr, Uint32, Size),
            Pointer<Void> Function(int, int, int)
          >('HeapAlloc');
      final heapFree = kernel32
          .lookupFunction<
            Int32 Function(IntPtr, Uint32, Pointer<Void>),
            int Function(int, int, Pointer<Void>)
          >('HeapFree');
      final convert = kernel32
          .lookupFunction<
            Int32 Function(
              Uint32,
              Uint32,
              Pointer<Uint8>,
              Int32,
              Pointer<Uint16>,
              Int32,
            ),
            int Function(int, int, Pointer<Uint8>, int, Pointer<Uint16>, int)
          >('MultiByteToWideChar');
      final heap = getProcessHeap();
      if (heap == 0) return null;
      Pointer<Uint8> input = nullptr;
      try {
        input = heapAlloc(heap, 8, bytes.length).cast<Uint8>();
        if (input == nullptr) return null;
        input.asTypedList(bytes.length).setAll(0, bytes);
        final flags = allowMalformed ? 0 : 0x00000008;
        const codePages = [54936, 936];
        for (final codePage in codePages) {
          final length = convert(
            codePage,
            flags,
            input,
            bytes.length,
            nullptr,
            0,
          );
          if (length <= 0 || length > 0x3FFFFFFF) continue;
          Pointer<Uint16> output = nullptr;
          try {
            output = heapAlloc(heap, 8, length * 2).cast<Uint16>();
            if (output == nullptr) return null;
            final written = convert(
              codePage,
              flags,
              input,
              bytes.length,
              output,
              length,
            );
            if (written == length) {
              return String.fromCharCodes(output.asTypedList(written));
            }
          } finally {
            if (output != nullptr) heapFree(heap, 0, output.cast<Void>());
          }
        }
        return null;
      } finally {
        if (input != nullptr) heapFree(heap, 0, input.cast<Void>());
      }
    } on Object {
      return null;
    }
  }

  static LyricDocument parseLrcx(String raw, {String? source = 'kuwo'}) {
    final normalized = LyricParser.normalizeText(raw);
    String? title;
    String? artist;
    String? album;
    String? by;
    var offsetMs = 0;
    var bilingual = false;
    var hasKuwoHeader = false;
    var k1 = 0;
    var k2 = 0;
    final rawLines = <({int startMs, String body})>[];
    for (final rawLine in normalized.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final tag = _metadataTag.firstMatch(line);
      if (tag != null) {
        final value = tag.group(2)!.trim();
        switch (tag.group(1)!.toLowerCase()) {
          case 'ti':
            title = value;
          case 'ar':
            artist = value;
          case 'al':
            album = value;
          case 'by':
            by = value;
          case 'offset':
            offsetMs = int.tryParse(value) ?? 0;
          case 'ml':
            bilingual = true;
          case 'kuwo':
            hasKuwoHeader = true;
            final code = int.tryParse(value, radix: 8);
            if (code != null) {
              k1 = code ~/ 10;
              k2 = code % 10;
            }
        }
        continue;
      }
      final match = _timestamp.firstMatch(line);
      if (match == null) continue;
      rawLines.add((
        startMs: LyricParser.parseLrcTimestamp(
          int.parse(match.group(1)!),
          int.parse(match.group(2)!),
          match.group(3),
        ),
        body: line.substring(match.end),
      ));
    }

    final hasSyllableTags = rawLines.any(
      (line) => _syllableTag.hasMatch(line.body),
    );
    if (!bilingual && !hasKuwoHeader && !hasSyllableTags) {
      return LyricParser.parse(normalized, source: source);
    }

    final lines = <LyricLine>[];
    var hasVerbatim = false;
    for (var i = 0; i < rawLines.length; i++) {
      final rawLine = rawLines[i];
      final body = rawLine.body;
      if (body.trim().isEmpty) continue;
      final tags = _syllableTag.allMatches(body).toList();
      final onlyTranslationTags =
          tags.isNotEmpty && tags.every((tag) => _pair(tag) == (0, 0));
      if (onlyTranslationTags) {
        final translation = body.replaceAll(_syllableTag, '').trim();
        if (translation.isNotEmpty && lines.isNotEmpty) {
          final previous = lines.last;
          if (previous.translationText == null) {
            final endMs = previous.endMs == null
                ? (rawLine.startMs > previous.startMs ? rawLine.startMs : null)
                : math.max(previous.endMs!, rawLine.startMs);
            lines[lines.length - 1] = previous.copyWith(
              endMs: endMs,
              translationText: translation,
            );
          }
        }
        continue;
      }
      if (tags.isNotEmpty) {
        final prefix = body.substring(0, tags.first.start);
        final trimmedPrefix = prefix.trim();
        if (k1 > 0 && k2 > 0) {
          final syllables = <LyricSyllable>[];
          for (var j = 0; j < tags.length; j++) {
            final tag = tags[j];
            final pair = _pair(tag);
            final start =
                rawLine.startMs +
                math.max<int>(0, (pair.$1 + pair.$2) ~/ (2 * k1));
            final end =
                start + math.max<int>(0, (pair.$1 - pair.$2) ~/ (2 * k2));
            final textEnd = j + 1 < tags.length
                ? tags[j + 1].start
                : body.length;
            syllables.add(
              LyricSyllable(
                startMs: start,
                endMs: end,
                text: body.substring(tag.end, textEnd),
              ),
            );
          }
          hasVerbatim = true;
          final allSyllables = trimmedPrefix.isEmpty
              ? syllables
              : [
                  LyricSyllable(
                    startMs: rawLine.startMs,
                    endMs: math.max(rawLine.startMs, syllables.first.startMs),
                    text: prefix.trimLeft(),
                  ),
                  ...syllables,
                ];
          lines.add(
            LyricLine(
              startMs: rawLine.startMs,
              endMs: allSyllables.last.endMs,
              originalText: allSyllables.map((s) => s.text).join().trim(),
              syllables: List<LyricSyllable>.unmodifiable(allSyllables),
            ),
          );
        } else {
          lines.add(
            LyricLine(
              startMs: rawLine.startMs,
              originalText: body.replaceAll(_syllableTag, '').trim(),
            ),
          );
        }
        continue;
      }
      final next = i + 1 < rawLines.length ? rawLines[i + 1] : null;
      if (bilingual &&
          next != null &&
          next.startMs == rawLine.startMs &&
          lines.isNotEmpty &&
          lines.last.translationText == null) {
        lines[lines.length - 1] = lines.last.copyWith(
          translationText: body.trim(),
        );
        continue;
      }
      final document = LyricParser.parse(
        '${_formatTimestamp(rawLine.startMs)}$body',
        source: source,
      );
      lines.addAll(document.lines);
    }
    return LyricDocument(
      metadata: LyricMetadata(
        title: title,
        artist: artist,
        album: album,
        by: by,
        offsetMs: offsetMs,
        source: source,
        rawFormat: hasVerbatim ? LyricFormat.lrcx : LyricFormat.lineLrc,
      ),
      lines: List<LyricLine>.unmodifiable(lines),
    );
  }

  static (int, int) _pair(RegExpMatch match) =>
      (int.parse(match.group(1)!), int.parse(match.group(2)!));

  static String _formatTimestamp(int ms) =>
      '[${(ms ~/ 60000).toString().padLeft(2, '0')}:'
      '${((ms % 60000) ~/ 1000).toString().padLeft(2, '0')}.'
      '${(ms % 1000).toString().padLeft(3, '0')}]';
}
