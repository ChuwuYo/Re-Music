import 'dart:convert';

import 'package:crypto/crypto.dart';

/// RFC 1321 MD5 hex digest for provider request signing (backed by
/// `package:crypto`).
///
/// MD5 is not collision resistant; this is not suitable for security or
/// password storage.
String md5Hex(String input) => md5.convert(utf8.encode(input)).toString();
