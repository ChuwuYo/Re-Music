import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart' as amr;
import 'package:audiotags/audiotags.dart' as at;
import 'package:path/path.dart' as p;

import '../constants.dart';
import 'ffmpeg_binary_service.dart';
import 'file_service.dart';
import 'process_utils.dart';

class CoverImageData {
  final Uint8List bytes;
  final at.MimeType mimeType;
  final int? width;
  final int? height;

  const CoverImageData({
    required this.bytes,
    required this.mimeType,
    this.width,
    this.height,
  });

  int get sizeBytes => bytes.length;

  ({String label, String ext, String mime}) get _mimeInfo => switch (mimeType) {
    at.MimeType.jpeg => (label: 'JPEG', ext: 'jpg', mime: 'image/jpeg'),
    at.MimeType.png => (label: 'PNG', ext: 'png', mime: 'image/png'),
    at.MimeType.bmp => (label: 'BMP', ext: 'bmp', mime: 'image/bmp'),
    at.MimeType.gif => (label: 'GIF', ext: 'gif', mime: 'image/gif'),
    at.MimeType.tiff => (label: 'TIFF', ext: 'tiff', mime: 'image/tiff'),
  };

  String get formatLabel => _mimeInfo.label;

  String get fileExtension => _mimeInfo.ext;

  String get mimeString => _mimeInfo.mime;

  String? get dimensionsLabel =>
      width != null && height != null ? '$width × $height' : null;
}

class CoverCompressionResult {
  final CoverImageData cover;
  final int originalBytes;
  final int compressedBytes;
  final int? originalWidth;
  final int? originalHeight;

  const CoverCompressionResult({
    required this.cover,
    required this.originalBytes,
    required this.compressedBytes,
    this.originalWidth,
    this.originalHeight,
  });

  bool get wasResized =>
      (originalWidth != null &&
          cover.width != null &&
          cover.width! < originalWidth!) ||
      (originalHeight != null &&
          cover.height != null &&
          cover.height! < originalHeight!);

  bool get wasReduced => compressedBytes < originalBytes;

  bool get shouldApply => wasReduced || wasResized;
}

/// Indicates whether an external cover file applies only to one track or is
/// shared by all tracks in the same folder.
enum SidecarCoverScope { trackNamed, folderShared }

/// Metadata and image payload for a detected or saved external cover file.
class SidecarCoverInfo {
  final String path;
  final String fileName;
  final SidecarCoverScope scope;
  final CoverImageData cover;

  const SidecarCoverInfo({
    required this.path,
    required this.fileName,
    required this.scope,
    required this.cover,
  });

  bool get isFolderShared => scope == SidecarCoverScope.folderShared;
}

class CoverImageService {
  static int _coverTempSequence = 0;
  CoverImageService._();

  static bool isWebpBytes(Uint8List bytes) =>
      bytes.length >= 12 &&
      _ascii(bytes, 0, 4) == 'RIFF' &&
      _ascii(bytes, 8, 4) == 'WEBP';

  static at.MimeType? detectMimeType(Uint8List bytes) {
    if (_starts(bytes, const [0xff, 0xd8, 0xff])) return at.MimeType.jpeg;
    if (_starts(bytes, const [
      0x89,
      0x50,
      0x4e,
      0x47,
      0x0d,
      0x0a,
      0x1a,
      0x0a,
    ])) {
      return at.MimeType.png;
    }
    final gif = _ascii(bytes, 0, 6);
    if (gif == 'GIF87a' || gif == 'GIF89a') return at.MimeType.gif;
    if (_starts(bytes, const [0x42, 0x4d])) return at.MimeType.bmp;
    if (_starts(bytes, const [0x49, 0x49, 0x2a, 0x00]) ||
        _starts(bytes, const [0x4d, 0x4d, 0x00, 0x2a])) {
      return at.MimeType.tiff;
    }
    return null;
  }

  static ({int width, int height})? readImageDimensions(Uint8List bytes) {
    if (isWebpBytes(bytes)) return _webpDimensions(bytes);
    return switch (detectMimeType(bytes)) {
      at.MimeType.png =>
        bytes.length >= 24 && _ascii(bytes, 12, 4) == 'IHDR'
            ? _validDims(_be32(bytes, 16), _be32(bytes, 20))
            : null,
      at.MimeType.jpeg => _jpegDimensions(bytes),
      at.MimeType.gif =>
        bytes.length >= 10
            ? _validDims(_le16(bytes, 6), _le16(bytes, 8))
            : null,
      at.MimeType.bmp => _bmpDimensions(bytes),
      at.MimeType.tiff => _tiffDimensions(bytes),
      null => null,
    };
  }

  static CoverImageData? inspectBytes(
    Uint8List bytes, {
    at.MimeType? fallbackMimeType,
  }) {
    if (bytes.isEmpty || isWebpBytes(bytes)) return null;
    final mime = detectMimeType(bytes) ?? fallbackMimeType;
    if (mime == null) return null;
    final dims = readImageDimensions(bytes);
    return CoverImageData(
      bytes: bytes,
      mimeType: mime,
      width: dims?.width,
      height: dims?.height,
    );
  }

  static String formatByteSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  static ({int width, int height}) computeTargetDimensions(
    int width,
    int height,
    int maxDimension,
  ) {
    if (maxDimension <= 0 || math.max(width, height) <= maxDimension) {
      return (width: width, height: height);
    }
    final scale = maxDimension / math.max(width, height);
    return (
      width: math.max(1, (width * scale).round()),
      height: math.max(1, (height * scale).round()),
    );
  }

  static String buildExportFileName(
    String audioFilePath,
    CoverImageData cover,
  ) {
    var stem = p
        .basenameWithoutExtension(audioFilePath)
        .replaceAll(
          AppConstants.invalidFilenameChars,
          AppConstants.invalidFilenameReplacement,
        )
        .trim();
    if (stem.isEmpty || stem == '.' || stem == '..') {
      stem = 'cover';
    }
    return '${stem}_cover.${cover.fileExtension}';
  }

  /// Detects an external sidecar cover image in the same folder as
  /// [audioFilePath] using deterministic priority compatible with Coriander
  /// Player, MusicPlayer2, PotPlayer, and VLC:
  /// `<audioBasename>.*` > `cover.*` > `folder.*` > `front.*`,
  /// then `jpg > jpeg > png > bmp > gif > webp`.
  static Future<SidecarCoverInfo?> detectSidecarCover(
    String audioFilePath, {
    String? customFfmpegPath,
  }) async {
    final dirPath = p.dirname(audioFilePath);
    final dir = Directory(dirPath);
    if (!await dir.exists()) return null;

    final trackBaseLower = p
        .basenameWithoutExtension(audioFilePath)
        .toLowerCase();
    final candidates =
        <({String path, int nameRank, int extRank, SidecarCoverScope scope})>[];

    try {
      await for (final entity in dir.list(
        recursive: false,
        followLinks: false,
      )) {
        if (entity is! File) continue;
        if (_sameFilePath(entity.path, audioFilePath)) continue;
        final rawExt = p.extension(entity.path).toLowerCase();
        if (!rawExt.startsWith('.') || rawExt.length <= 1) continue;
        final ext = rawExt.substring(1);
        final extRank = AppConstants.supportedCoverImageExtensions.indexOf(ext);
        if (extRank < 0) continue;

        final baseLower = p.basenameWithoutExtension(entity.path).toLowerCase();
        int? nameRank;
        SidecarCoverScope? scope;
        if (trackBaseLower.isNotEmpty && baseLower == trackBaseLower) {
          nameRank = 0;
          scope = SidecarCoverScope.trackNamed;
        } else {
          final sharedIndex = AppConstants.sidecarCoverSharedBaseNames.indexOf(
            baseLower,
          );
          if (sharedIndex >= 0) {
            nameRank = sharedIndex + 1;
            scope = SidecarCoverScope.folderShared;
          }
        }
        if (nameRank != null && scope != null) {
          candidates.add((
            path: entity.path,
            nameRank: nameRank,
            extRank: extRank,
            scope: scope,
          ));
        }
      }
    } on FileSystemException {
      return null;
    }

    candidates.sort((a, b) {
      final nameCmp = a.nameRank.compareTo(b.nameRank);
      if (nameCmp != 0) return nameCmp;
      final extCmp = a.extRank.compareTo(b.extRank);
      if (extCmp != 0) return extCmp;
      return a.path.toLowerCase().compareTo(b.path.toLowerCase());
    });

    for (final candidate in candidates) {
      try {
        final file = File(candidate.path);
        final length = await file.length();
        if (length <= 0 || length > AppConstants.coverMaxSourceBytes) {
          continue;
        }
        final bytes = await file.readAsBytes();
        final inspected = await _inspectOrConvertBytes(
          bytes,
          customFfmpegPath: customFfmpegPath,
        );
        if (inspected == null) continue;
        return SidecarCoverInfo(
          path: candidate.path,
          fileName: p.basename(candidate.path),
          scope: candidate.scope,
          cover: inspected,
        );
      } on Object {
        continue;
      }
    }
    return null;
  }

  /// Resolves the target on-disk path and scope for saving an external cover
  /// alongside [audioFilePath].
  static ({String path, SidecarCoverScope scope}) resolveSidecarCoverTarget(
    String audioFilePath, {
    required CoverSidecarNaming naming,
    required String extension,
    String? existingSidecarPath,
  }) {
    final dirPath = p.dirname(audioFilePath);
    final normalizedExt = extension.trim().toLowerCase().replaceAll('.', '');
    final safeExt =
        AppConstants.sidecarCoverReadExtensions.contains(normalizedExt)
        ? normalizedExt
        : AppConstants.defaultCoverFileExtension;

    if (existingSidecarPath != null &&
        existingSidecarPath.trim().isNotEmpty &&
        _isInsideDirectory(existingSidecarPath, dirPath) &&
        !_sameFilePath(existingSidecarPath, audioFilePath)) {
      final existingBase = p.basenameWithoutExtension(existingSidecarPath);
      if (existingBase.isNotEmpty &&
          existingBase != '.' &&
          existingBase != '..' &&
          !AppConstants.invalidFilenameChars.hasMatch(existingBase)) {
        final targetPath = p.join(dirPath, '$existingBase.$safeExt');
        final baseLower = existingBase.toLowerCase();
        final scope =
            AppConstants.sidecarCoverSharedBaseNames.contains(baseLower)
            ? SidecarCoverScope.folderShared
            : SidecarCoverScope.trackNamed;
        return (path: targetPath, scope: scope);
      }
    }

    final String baseName;
    final SidecarCoverScope scope;
    switch (naming) {
      case CoverSidecarNaming.cover:
        baseName = 'cover';
        scope = SidecarCoverScope.folderShared;
      case CoverSidecarNaming.folder:
        baseName = 'folder';
        scope = SidecarCoverScope.folderShared;
      case CoverSidecarNaming.trackName:
        final rawBase = p.basenameWithoutExtension(audioFilePath).trim();
        final sanitized = rawBase.replaceAll(
          AppConstants.invalidFilenameChars,
          AppConstants.invalidFilenameReplacement,
        );
        if (sanitized.isEmpty || sanitized == '.' || sanitized == '..') {
          baseName = 'cover';
          scope = SidecarCoverScope.folderShared;
        } else {
          baseName = sanitized;
          scope = SidecarCoverScope.trackNamed;
        }
    }
    return (path: p.join(dirPath, '$baseName.$safeExt'), scope: scope);
  }

  /// Atomically writes [cover] as an external sidecar file alongside
  /// [audioFilePath]. When updating an existing sidecar whose format extension
  /// changed (for example `cover.png` -> `cover.jpg`), cleans up the old file
  /// only after the new target has committed.
  static Future<SidecarCoverInfo> writeSidecarCover(
    String audioFilePath,
    CoverImageData cover, {
    required CoverSidecarNaming naming,
    String? existingSidecarPath,
  }) async {
    final dirPath = p.dirname(audioFilePath);
    final dir = Directory(dirPath);
    if (!await dir.exists()) {
      throw PathNotFoundException(
        dirPath,
        const OSError('Directory not found', 2),
      );
    }

    final target = resolveSidecarCoverTarget(
      audioFilePath,
      naming: naming,
      extension: cover.fileExtension,
      existingSidecarPath: existingSidecarPath,
    );
    if (!_isInsideDirectory(target.path, dirPath) ||
        _sameFilePath(target.path, audioFilePath)) {
      throw ArgumentError.value(
        target.path,
        'targetPath',
        'Invalid cover path',
      );
    }

    final seq = ++_coverTempSequence;
    final tempPath = p.join(
      dirPath,
      '.bragimint_cover_${DateTime.now().microsecondsSinceEpoch}_$seq.tmp',
    );
    final tempFile = File(tempPath);
    try {
      await tempFile.writeAsBytes(cover.bytes, flush: true);
      await FileService.replaceFileAtomically(tempPath, target.path);
    } catch (_) {
      if (await tempFile.exists()) {
        try {
          await tempFile.delete();
        } on Object {
          // Best-effort temp cleanup.
        }
      }
      rethrow;
    }

    if (existingSidecarPath != null &&
        _isInsideDirectory(existingSidecarPath, dirPath) &&
        !_sameFilePath(existingSidecarPath, target.path) &&
        !_sameFilePath(existingSidecarPath, audioFilePath)) {
      final oldFile = File(existingSidecarPath);
      if (await oldFile.exists()) {
        try {
          await oldFile.delete();
        } on Object {
          // New target is already committed; ignore stale extension cleanup error.
        }
      }
    }

    return SidecarCoverInfo(
      path: target.path,
      fileName: p.basename(target.path),
      scope: target.scope,
      cover: cover,
    );
  }

  /// Safely removes an external sidecar cover file located in [audioFilePath]'s
  /// directory without ever touching the audio file itself or outside paths.
  static Future<void> deleteSidecarCover(
    String sidecarPath, {
    required String audioFilePath,
  }) async {
    final dirPath = p.dirname(audioFilePath);
    if (!_isInsideDirectory(sidecarPath, dirPath) ||
        _sameFilePath(sidecarPath, audioFilePath)) {
      throw ArgumentError.value(
        sidecarPath,
        'sidecarPath',
        'Invalid cover path',
      );
    }
    final file = File(sidecarPath);
    if (await file.exists()) {
      await file.delete();
    }
  }

  static String _normalizePath(String path) {
    final normalized = p.normalize(p.absolute(path));
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }

  static bool _isInsideDirectory(String filePath, String directoryPath) =>
      _normalizePath(p.dirname(p.absolute(filePath))) ==
      _normalizePath(directoryPath);

  static bool _sameFilePath(String a, String b) =>
      _normalizePath(a) == _normalizePath(b);

  static Future<CoverImageData> _convertWebpToJpeg(
    Uint8List bytes, {
    String? customFfmpegPath,
  }) async {
    final converted = await compressToJpeg(
      bytes,
      quality: 95,
      maxDimension: 0,
      customFfmpegPath: customFfmpegPath,
    );
    return converted.cover;
  }

  static Future<CoverImageData?> _inspectOrConvertBytes(
    Uint8List bytes, {
    at.MimeType? fallbackMimeType,
    String? customFfmpegPath,
  }) async {
    if (bytes.isEmpty) return null;
    if (isWebpBytes(bytes)) {
      try {
        return await _convertWebpToJpeg(
          bytes,
          customFfmpegPath: customFfmpegPath,
        );
      } on Object {
        return null;
      }
    }
    return inspectBytes(bytes, fallbackMimeType: fallbackMimeType);
  }

  static Future<CoverImageData?> readEmbeddedCover(
    String filePath, {
    String? customFfmpegPath,
  }) async {
    try {
      final tag = await at.AudioTags.read(filePath);
      final pictures = tag?.pictures
          .where((pic) => pic.bytes.isNotEmpty)
          .toList();
      if (pictures != null && pictures.isNotEmpty) {
        CoverImageData? firstValid;
        for (final pic in pictures) {
          final parsed = await _inspectOrConvertBytes(
            pic.bytes,
            fallbackMimeType: pic.mimeType,
            customFfmpegPath: customFfmpegPath,
          );
          if (parsed == null) continue;
          if (pic.pictureType == at.PictureType.coverFront) {
            return parsed;
          }
          firstValid ??= parsed;
        }
        if (firstValid != null) return firstValid;
      }
    } catch (_) {
      // Fall back to audio_metadata_reader below.
    }
    try {
      final pictures = await Isolate.run(
        () => amr.readMetadata(File(filePath), getImage: true).pictures,
      );
      for (final picture in pictures) {
        if (picture.bytes.isEmpty) continue;
        final parsed = await _inspectOrConvertBytes(
          picture.bytes,
          customFfmpegPath: customFfmpegPath,
        );
        if (parsed != null) return parsed;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  static Future<CoverImageData> loadCoverFromFile(
    String imagePath, {
    String? customFfmpegPath,
  }) async {
    final file = File(imagePath);
    if (!await file.exists()) {
      throw FileSystemException('Cover image does not exist', imagePath);
    }
    final size = await file.length();
    if (size <= 0 || size > AppConstants.coverMaxSourceBytes) {
      throw FormatException('Cover image is empty or too large', imagePath);
    }
    final bytes = await file.readAsBytes();
    if (isWebpBytes(bytes)) {
      return _convertWebpToJpeg(bytes, customFfmpegPath: customFfmpegPath);
    }
    final cover = inspectBytes(bytes);
    if (cover == null) {
      throw const FormatException('Unsupported cover image format');
    }
    return cover;
  }

  static Future<CoverCompressionResult> compressToJpeg(
    Uint8List sourceBytes, {
    int quality = AppConstants.defaultCoverCompressionQuality,
    int maxDimension = AppConstants.defaultCoverCompressionMaxDimension,
    FfmpegBinaryService ffmpegBinaryService = const FfmpegBinaryService(),
    String? customFfmpegPath,
  }) async {
    if (sourceBytes.isEmpty) {
      throw const FormatException('Empty cover image');
    }
    final effectiveQuality = quality.clamp(1, 100);
    final effectiveMaxDim = maxDimension < 0 ? 0 : maxDimension;
    final origDims = readImageDimensions(sourceBytes);
    final outBytes = await Isolate.run(
      () => _encodeJpeg(
        sourceBytes,
        effectiveQuality,
        effectiveMaxDim,
        ffmpegBinaryService,
        customFfmpegPath,
      ),
    );
    final cover = inspectBytes(outBytes, fallbackMimeType: at.MimeType.jpeg);
    if (cover == null) {
      throw StateError('Unable to compress cover image');
    }
    return CoverCompressionResult(
      cover: cover,
      originalBytes: sourceBytes.length,
      compressedBytes: outBytes.length,
      originalWidth: origDims?.width,
      originalHeight: origDims?.height,
    );
  }

  static ({int width, int height})? _validDims(int width, int height) {
    if (width <= 0 || height <= 0) return null;
    return (width: width, height: height);
  }

  static bool _starts(Uint8List bytes, List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }

  static String _ascii(Uint8List bytes, int offset, int length) {
    if (offset < 0 || offset + length > bytes.length) return '';
    return String.fromCharCodes(bytes.sublist(offset, offset + length));
  }

  static int _be16(Uint8List b, int o) => (b[o] << 8) | b[o + 1];

  static int _be32(Uint8List b, int o) =>
      (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];

  static int _le16(Uint8List b, int o) => b[o] | (b[o + 1] << 8);

  static int _le24(Uint8List b, int o) =>
      b[o] | (b[o + 1] << 8) | (b[o + 2] << 16);

  static int _le32(Uint8List b, int o) =>
      b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

  static ({int width, int height})? _jpegDimensions(Uint8List b) {
    var i = 2;
    while (i < b.length) {
      if (b[i] != 0xff) {
        i++;
        continue;
      }
      while (i < b.length && b[i] == 0xff) {
        i++;
      }
      if (i >= b.length) return null;
      final marker = b[i++];
      if (marker == 0xd8 ||
          marker == 0x01 ||
          (marker >= 0xd0 && marker <= 0xd7)) {
        continue;
      }
      if (marker == 0xd9 || marker == 0xda) return null;
      if (i + 2 > b.length) return null;
      final length = _be16(b, i);
      if (length < 2 || i + length > b.length) return null;
      if ((marker >= 0xc0 && marker <= 0xc3) ||
          (marker >= 0xc5 && marker <= 0xc7) ||
          (marker >= 0xc9 && marker <= 0xcb) ||
          (marker >= 0xcd && marker <= 0xcf)) {
        if (length < 7) return null;
        return _validDims(_be16(b, i + 5), _be16(b, i + 3));
      }
      i += length;
    }
    return null;
  }

  static ({int width, int height})? _bmpDimensions(Uint8List b) {
    if (b.length < 26) return null;
    final dibSize = _le32(b, 14);
    if (dibSize == 12) {
      return _validDims(_le16(b, 18), _le16(b, 20));
    }
    if (dibSize >= 40) {
      final width = _le32(b, 18).toSigned(32).abs();
      final height = _le32(b, 22).toSigned(32).abs();
      return _validDims(width, height);
    }
    return null;
  }

  static ({int width, int height})? _tiffDimensions(Uint8List b) {
    if (b.length < 8) return null;
    final little = b[0] == 0x49;
    int u16(int o) => little ? _le16(b, o) : _be16(b, o);
    int u32(int o) => little ? _le32(b, o) : _be32(b, o);
    if (u16(2) != 42) return null;
    final offset = u32(4);
    if (offset + 2 > b.length) return null;
    final count = u16(offset);
    int? width;
    int? height;
    for (var i = 0; i < count; i++) {
      final entry = offset + 2 + i * 12;
      if (entry + 12 > b.length) break;
      final tag = u16(entry);
      if (tag != 0x0100 && tag != 0x0101) continue;
      final type = u16(entry + 2);
      final value = type == 3 ? u16(entry + 8) : u32(entry + 8);
      if (tag == 0x0100) width = value;
      if (tag == 0x0101) height = value;
      if (width != null && height != null) {
        return _validDims(width, height);
      }
    }
    return null;
  }

  static ({int width, int height})? _webpDimensions(Uint8List b) {
    if (b.length < 20) return null;
    final type = _ascii(b, 12, 4);
    if (type == 'VP8X' && b.length >= 30) {
      return _validDims(1 + _le24(b, 24), 1 + _le24(b, 27));
    }
    if (type == 'VP8L' && b.length >= 25) {
      final bits = _le32(b, 21);
      return _validDims(1 + (bits & 0x3fff), 1 + ((bits >> 14) & 0x3fff));
    }
    if (type == 'VP8 ' && b.length >= 30) {
      if (b[23] == 0x9d && b[24] == 0x01 && b[25] == 0x2a) {
        return _validDims(_le16(b, 26) & 0x3fff, _le16(b, 28) & 0x3fff);
      }
    }
    return null;
  }
}

void _deleteTempDirQuietly(Directory dir) {
  if (!dir.existsSync()) return;
  try {
    dir.deleteSync(recursive: true);
  } catch (_) {}
}

Future<Uint8List> _encodeJpeg(
  Uint8List source,
  int quality,
  int maxDim,
  FfmpegBinaryService ffmpegBinaryService,
  String? customFfmpegPath,
) async {
  if (Platform.isWindows && !CoverImageService.isWebpBytes(source)) {
    try {
      final result = _encodeGdiplus(source, quality, maxDim);
      if (result != null) return result;
    } catch (_) {
      // Fall through to FFmpeg when GDI+ cannot handle the source.
    }
  }
  final ffmpegPath = await ffmpegBinaryService.resolveFfmpeg(
    customFfmpegPath: customFfmpegPath,
  );
  if (ffmpegPath == null) {
    throw StateError('Unable to compress cover image');
  }
  final dir = Directory.systemTemp.createTempSync('bragimint_cover_');
  try {
    final input = File(p.join(dir.path, 'input.img'))..writeAsBytesSync(source);
    final output = File(p.join(dir.path, 'output.jpg'));
    final scalePrefix = maxDim > 0
        ? "scale='min($maxDim,iw)':'min($maxDim,ih)':force_original_aspect_ratio=decrease:flags=lanczos,"
        : '';
    // Composite transparent inputs onto white and output standard JPEG pixel format.
    final filterGraph =
        '${scalePrefix}format=rgba,split[fg][bg];'
        '[bg]drawbox=x=0:y=0:w=iw:h=ih:color=white@1:t=fill[w];'
        '[w][fg]overlay=format=auto';
    final q = ((100 - quality) / 3.2).round().clamp(2, 31);
    final args = <String>[
      '-y',
      '-i',
      input.path,
      '-vf',
      filterGraph,
      '-frames:v',
      '1',
      '-pix_fmt',
      'yuvj420p',
      '-q:v',
      '$q',
      output.path,
    ];
    Process? process;
    Future<int>? exitCodeFuture;
    Future<void>? stdoutFuture;
    Future<void>? stderrFuture;
    try {
      process = await Process.start(
        ffmpegPath,
        args,
      ).timeout(AppConstants.coverFfmpegTimeout);
      try {
        process.stdin.close().ignore();
      } on Object {
        // Best-effort close so ffmpeg never waits on stdin.
      }
      exitCodeFuture = process.exitCode;
      stdoutFuture = process.stdout.drain<void>();
      stderrFuture = process.stderr.drain<void>();
      final results = await Future.wait<Object?>([
        exitCodeFuture,
        stdoutFuture,
        stderrFuture,
      ]).timeout(AppConstants.coverFfmpegTimeout);
      final exitCode = results[0] as int;
      if (exitCode != 0 || !output.existsSync()) {
        throw StateError('Unable to compress cover image');
      }
    } on TimeoutException {
      exitCodeFuture?.ignore();
      stdoutFuture?.ignore();
      stderrFuture?.ignore();
      if (process != null) {
        await terminateProcess(
          process,
          gracePeriod: AppConstants.shortProcessKillGracePeriod,
        );
      }
      throw StateError('Unable to compress cover image');
    }
    final bytes = output.readAsBytesSync();
    if (CoverImageService.detectMimeType(bytes) != at.MimeType.jpeg) {
      throw StateError('Unable to compress cover image');
    }
    return bytes;
  } finally {
    _deleteTempDirQuietly(dir);
  }
}

final class _Guid extends Struct {
  @Uint32()
  external int data1;
  @Uint16()
  external int data2;
  @Uint16()
  external int data3;
  @Array(8)
  external Array<Uint8> data4;
}

final class _GdiplusStartupInput extends Struct {
  @Uint32()
  external int gdiplusVersion;
  external Pointer<Void> debugEventCallback;
  @Int32()
  external int suppressBackgroundThread;
  @Int32()
  external int suppressExternalCodecs;
}

final class _EncoderParameter extends Struct {
  external _Guid guid;
  @Uint32()
  external int numberOfValues;
  @Uint32()
  external int type;
  external Pointer<Void> value;
}

final class _EncoderParameters extends Struct {
  @Uint32()
  external int count;
  @Array(1)
  external Array<_EncoderParameter> parameter;
}

typedef _HeapAllocDart = Pointer<Void> Function(int, int, int);

Pointer<Uint16> _allocUtf16(int heap, _HeapAllocDart alloc, String text) {
  final units = text.codeUnits;
  final ptr = alloc(heap, 8, (units.length + 1) * 2).cast<Uint16>();
  if (ptr == nullptr) return nullptr;
  final view = ptr.asTypedList(units.length + 1);
  view.setAll(0, units);
  view[units.length] = 0;
  return ptr;
}

void _writeGuid(
  _Guid target,
  int data1,
  int data2,
  int data3,
  List<int> data4,
) {
  target.data1 = data1;
  target.data2 = data2;
  target.data3 = data3;
  for (var i = 0; i < 8; i++) {
    target.data4[i] = data4[i];
  }
}

Uint8List? _encodeGdiplus(Uint8List source, int quality, int maxDim) {
  final lib = DynamicLibrary.open('gdiplus.dll');
  final kernel = DynamicLibrary.open('kernel32.dll');

  final startup = lib
      .lookupFunction<
        Int32 Function(
          Pointer<UintPtr>,
          Pointer<_GdiplusStartupInput>,
          Pointer<Void>,
        ),
        int Function(
          Pointer<UintPtr>,
          Pointer<_GdiplusStartupInput>,
          Pointer<Void>,
        )
      >('GdiplusStartup');
  final shutdown = lib
      .lookupFunction<Void Function(UintPtr), void Function(int)>(
        'GdiplusShutdown',
      );
  final loadImage = lib
      .lookupFunction<
        Int32 Function(Pointer<Uint16>, Pointer<Pointer<Void>>),
        int Function(Pointer<Uint16>, Pointer<Pointer<Void>>)
      >('GdipLoadImageFromFile');
  final getWidth = lib
      .lookupFunction<
        Int32 Function(Pointer<Void>, Pointer<Uint32>),
        int Function(Pointer<Void>, Pointer<Uint32>)
      >('GdipGetImageWidth');
  final getHeight = lib
      .lookupFunction<
        Int32 Function(Pointer<Void>, Pointer<Uint32>),
        int Function(Pointer<Void>, Pointer<Uint32>)
      >('GdipGetImageHeight');
  final createBitmap = lib
      .lookupFunction<
        Int32 Function(
          Int32,
          Int32,
          Int32,
          Int32,
          Pointer<Void>,
          Pointer<Pointer<Void>>,
        ),
        int Function(int, int, int, int, Pointer<Void>, Pointer<Pointer<Void>>)
      >('GdipCreateBitmapFromScan0');
  final getGraphics = lib
      .lookupFunction<
        Int32 Function(Pointer<Void>, Pointer<Pointer<Void>>),
        int Function(Pointer<Void>, Pointer<Pointer<Void>>)
      >('GdipGetImageGraphicsContext');
  final setInterpolation = lib
      .lookupFunction<
        Int32 Function(Pointer<Void>, Int32),
        int Function(Pointer<Void>, int)
      >('GdipSetInterpolationMode');
  final setPixelOffset = lib
      .lookupFunction<
        Int32 Function(Pointer<Void>, Int32),
        int Function(Pointer<Void>, int)
      >('GdipSetPixelOffsetMode');
  final clearGraphics = lib
      .lookupFunction<
        Int32 Function(Pointer<Void>, Uint32),
        int Function(Pointer<Void>, int)
      >('GdipGraphicsClear');
  final drawImage = lib
      .lookupFunction<
        Int32 Function(
          Pointer<Void>,
          Pointer<Void>,
          Int32,
          Int32,
          Int32,
          Int32,
        ),
        int Function(Pointer<Void>, Pointer<Void>, int, int, int, int)
      >('GdipDrawImageRectI');
  final saveImage = lib
      .lookupFunction<
        Int32 Function(
          Pointer<Void>,
          Pointer<Uint16>,
          Pointer<_Guid>,
          Pointer<_EncoderParameters>,
        ),
        int Function(
          Pointer<Void>,
          Pointer<Uint16>,
          Pointer<_Guid>,
          Pointer<_EncoderParameters>,
        )
      >('GdipSaveImageToFile');
  final deleteGraphics = lib
      .lookupFunction<
        Int32 Function(Pointer<Void>),
        int Function(Pointer<Void>)
      >('GdipDeleteGraphics');
  final disposeImage = lib
      .lookupFunction<
        Int32 Function(Pointer<Void>),
        int Function(Pointer<Void>)
      >('GdipDisposeImage');

  final heap = kernel.lookupFunction<IntPtr Function(), int Function()>(
    'GetProcessHeap',
  )();
  if (heap == 0) return null;
  final alloc = kernel
      .lookupFunction<
        Pointer<Void> Function(IntPtr, Uint32, Size),
        _HeapAllocDart
      >('HeapAlloc');
  final free = kernel
      .lookupFunction<
        Int32 Function(IntPtr, Uint32, Pointer<Void>),
        int Function(int, int, Pointer<Void>)
      >('HeapFree');

  final allocated = <Pointer<Void>>[];
  Pointer<Void> heapAllocZero(int bytes) {
    final ptr = alloc(heap, 8 /* HEAP_ZERO_MEMORY */, bytes);
    if (ptr != nullptr) allocated.add(ptr);
    return ptr;
  }

  final dir = Directory.systemTemp.createTempSync('bragimint_gdi_');
  Pointer<Void> srcImage = nullptr;
  Pointer<Void> dstBitmap = nullptr;
  Pointer<Void> graphics = nullptr;
  var tokenValue = 0;
  var started = false;

  try {
    final startupInput = heapAllocZero(sizeOf<_GdiplusStartupInput>());
    final tokenPtr = heapAllocZero(sizeOf<UintPtr>());
    final jpegClsidPtr = heapAllocZero(sizeOf<_Guid>());
    final encoderParamsPtr = heapAllocZero(sizeOf<_EncoderParameters>());
    final qualityValuePtr = heapAllocZero(sizeOf<Uint32>());
    final srcOutPtr = heapAllocZero(sizeOf<Pointer<Void>>());
    final dstOutPtr = heapAllocZero(sizeOf<Pointer<Void>>());
    final gfxOutPtr = heapAllocZero(sizeOf<Pointer<Void>>());
    final widthPtr = heapAllocZero(sizeOf<Uint32>());
    final heightPtr = heapAllocZero(sizeOf<Uint32>());
    if ([
      startupInput,
      tokenPtr,
      jpegClsidPtr,
      encoderParamsPtr,
      qualityValuePtr,
      srcOutPtr,
      dstOutPtr,
      gfxOutPtr,
      widthPtr,
      heightPtr,
    ].contains(nullptr)) {
      return null;
    }

    startupInput.cast<_GdiplusStartupInput>().ref.gdiplusVersion = 1;
    if (startup(tokenPtr.cast(), startupInput.cast(), nullptr) != 0) {
      return null;
    }
    started = true;
    tokenValue = tokenPtr.cast<UintPtr>().value;

    final inputFile = File(p.join(dir.path, 'input.img'))
      ..writeAsBytesSync(source);
    final outputFile = File(p.join(dir.path, 'output.jpg'));
    final inputPathPtr = _allocUtf16(heap, alloc, inputFile.path);
    if (inputPathPtr != nullptr) allocated.add(inputPathPtr.cast());
    final outputPathPtr = _allocUtf16(heap, alloc, outputFile.path);
    if (outputPathPtr != nullptr) allocated.add(outputPathPtr.cast());
    if (inputPathPtr == nullptr || outputPathPtr == nullptr) return null;

    if (loadImage(inputPathPtr, srcOutPtr.cast()) != 0) return null;
    srcImage = srcOutPtr.cast<Pointer<Void>>().value;
    if (srcImage == nullptr) return null;

    if (getWidth(srcImage, widthPtr.cast()) != 0 ||
        getHeight(srcImage, heightPtr.cast()) != 0) {
      return null;
    }
    final srcW = widthPtr.cast<Uint32>().value;
    final srcH = heightPtr.cast<Uint32>().value;
    if (srcW == 0 || srcH == 0) return null;

    final target = CoverImageService.computeTargetDimensions(
      srcW,
      srcH,
      maxDim,
    );
    const pixelFormat24bppRgb = 0x00021808;
    if (createBitmap(
          target.width,
          target.height,
          0,
          pixelFormat24bppRgb,
          nullptr,
          dstOutPtr.cast(),
        ) !=
        0) {
      return null;
    }
    dstBitmap = dstOutPtr.cast<Pointer<Void>>().value;
    if (dstBitmap == nullptr) return null;

    if (getGraphics(dstBitmap, gfxOutPtr.cast()) != 0) return null;
    graphics = gfxOutPtr.cast<Pointer<Void>>().value;
    if (graphics == nullptr) return null;

    if (setInterpolation(graphics, 7 /* HighQualityBicubic */) != 0 ||
        setPixelOffset(graphics, 4 /* HighQuality */) != 0 ||
        clearGraphics(graphics, 0xffffffff) != 0 ||
        drawImage(graphics, srcImage, 0, 0, target.width, target.height) != 0) {
      return null;
    }

    // JPEG Encoder CLSID: {557CF401-1A04-11D3-9A73-0000F81EF32E}
    _writeGuid(jpegClsidPtr.cast<_Guid>().ref, 0x557cf401, 0x1a04, 0x11d3, [
      0x9a,
      0x73,
      0x00,
      0x00,
      0xf8,
      0x1e,
      0xf3,
      0x2e,
    ]);

    // EncoderQuality GUID: {1D5BE4B5-FA4A-452D-9CDD-5DB35105E7EB}
    qualityValuePtr.cast<Uint32>().value = quality;
    final params = encoderParamsPtr.cast<_EncoderParameters>().ref;
    params.count = 1;
    _writeGuid(params.parameter[0].guid, 0x1d5be4b5, 0xfa4a, 0x452d, [
      0x9c,
      0xdd,
      0x5d,
      0xb3,
      0x51,
      0x05,
      0xe7,
      0xeb,
    ]);
    params.parameter[0].numberOfValues = 1;
    params.parameter[0].type = 4; // EncoderParameterValueTypeLong
    params.parameter[0].value = qualityValuePtr;

    if (saveImage(
          dstBitmap,
          outputPathPtr,
          jpegClsidPtr.cast(),
          encoderParamsPtr.cast(),
        ) !=
        0) {
      return null;
    }
    if (!outputFile.existsSync()) return null;
    final outBytes = outputFile.readAsBytesSync();
    if (CoverImageService.detectMimeType(outBytes) != at.MimeType.jpeg) {
      return null;
    }
    return outBytes;
  } finally {
    if (graphics != nullptr) deleteGraphics(graphics);
    if (srcImage != nullptr) disposeImage(srcImage);
    if (dstBitmap != nullptr) disposeImage(dstBitmap);
    if (started) shutdown(tokenValue);
    for (final ptr in allocated) {
      free(heap, 0, ptr);
    }
    _deleteTempDirQuietly(dir);
  }
}
