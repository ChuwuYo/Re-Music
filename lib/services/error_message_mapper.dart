import 'dart:async';
import 'dart:io';

import '../constants.dart';
import '../l10n/app_localizations.dart';

/// Converts internal errors and structured keys into safe localized UI text.
class ErrorMessageMapper {
  ErrorMessageMapper._();

  static String format(Object error, AppLocalizations l10n) {
    if (error is PathAccessException) return l10n.errorPermissionDenied;
    if (error is PathNotFoundException) return l10n.errorFileNotFound;
    if (error is SocketException || error is HandshakeException) {
      return l10n.errorNetworkFailed;
    }
    if (error is TimeoutException) return l10n.errorTimeout;
    if (error is ProcessException) return l10n.errorAudioProcessFailed;
    if (error is FormatException) return l10n.errorInvalidFormat;
    if (error is FileSystemException) {
      final code = error.osError?.errorCode;
      if (code == 5 || code == 13) return l10n.errorPermissionDenied;
      if (code == 2 || code == 3) return l10n.errorFileNotFound;
    }
    return formatMessage(error.toString(), l10n) ?? l10n.errorOperationFailed;
  }

  static String? formatMessage(
    String? raw,
    AppLocalizations l10n, {
    String? fallback,
  }) {
    if (raw == null || raw.trim().isEmpty) return null;

    switch (raw) {
      case AppConstants.errorMetadataReadFailed:
        return l10n.metadataReadFailed;
      case 'renameFailed':
        return l10n.renameFailed;
      case AppConstants.errorLyricDecodingWarning:
        return l10n.lyricsSidecarDecodingError;
      case AppConstants.transcodeSkipLossyToLossless:
        return l10n.transcodeSkipLossyToLossless;
      case AppConstants.transcodeSkipAlreadyCompliantLossless:
        return l10n.transcodeSkipAlreadyCompliantLossless;
      case AppConstants.transcodeSkipAlreadyCompliantMp3:
        return l10n.transcodeSkipAlreadyCompliantMp3;
      case AppConstants.transcodeSkipUnsupportedSourceFormat:
        return l10n.transcodeSkipUnsupportedSourceFormat;
      case AppConstants.transcodeSkipNoOutputDirectory:
        return l10n.transcodeSkipNoOutputDirectory;
      case AppConstants.transcodeSkipOutputDirectoryMissing:
        return l10n.transcodeOutputDirectoryMissing;
      case AppConstants.transcodeSkipBinaryMissing:
        return l10n.transcodeSkipBinaryMissing;
    }

    if (raw.startsWith('metadataWriteFailed:')) {
      final detail = raw.substring('metadataWriteFailed:'.length).trim();
      if (detail.isEmpty) return l10n.metadataWriteFailed;
      final mappedDetail =
          formatMessage(detail, l10n, fallback: l10n.errorOperationFailed) ??
          l10n.errorOperationFailed;
      return '${l10n.metadataWriteFailed}: $mappedDetail';
    }

    final lower = raw.toLowerCase();
    if (_containsAny(lower, [
      'pathaccessexception',
      'permission denied',
      'access is denied',
      'errno = 5',
      'errno = 13',
    ])) {
      return l10n.errorPermissionDenied;
    }
    if (_containsAny(lower, [
      'pathnotfoundexception',
      'no such file or directory',
      'cannot find the file',
      'cannot find the path',
      'errno = 2',
      'errno = 3',
    ])) {
      return l10n.errorFileNotFound;
    }
    if (_containsAny(lower, [
      'socketexception',
      'handshakeexception',
      'clientexception',
      'failed host lookup',
      'connection refused',
      'connection reset',
      'network is unreachable',
    ])) {
      return l10n.errorNetworkFailed;
    }
    if (_containsAny(lower, ['timeoutexception', 'timed out'])) {
      return l10n.errorTimeout;
    }
    if (_containsAny(lower, [
      'formatexception',
      'invalid ffprobe',
      'missing streams',
      'no key-value fields',
      'no audio stream found',
      'invalid data found when processing input',
    ])) {
      return l10n.errorInvalidFormat;
    }
    if (_containsAny(lower, [
      'processexception',
      'exited with code',
      'ffmpeg exited',
      'ffprobe exited',
      'conversion failed',
      'error opening output file',
      'transcode task is missing probe info',
      'output format does not match',
      'output sample rate does not match',
      'output bitrate does not match',
      'output bit depth does not match',
    ])) {
      return l10n.errorAudioProcessFailed;
    }
    if (_containsAny(lower, [
      'exception:',
      'filesystemexception:',
      'stateerror:',
      'argumenterror:',
      'rangeerror:',
      'unsupportederror:',
    ])) {
      return l10n.errorOperationFailed;
    }
    return fallback ?? raw.trim();
  }

  static bool _containsAny(String text, List<String> patterns) {
    return patterns.any(text.contains);
  }
}
