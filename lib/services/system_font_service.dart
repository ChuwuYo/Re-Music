import 'dart:convert';
import 'dart:io';

import '../constants.dart';

/// 枚举当前系统已安装的字体族名称。
///
/// Windows 上通过 PowerShell 调用 `InstalledFontCollection` 获取族名（包含本地化名称，
/// 如「微软雅黑」）；Skia 的 DirectWrite 字体管理器可直接按任一本地化族名解析，
/// 因此无需额外注册字体文件。
class SystemFontService {
  const SystemFontService();

  static const String _enumerateScript =
      r'[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false; '
      r'Add-Type -AssemblyName System.Drawing; '
      r'(New-Object System.Drawing.Text.InstalledFontCollection).Families | '
      r'ForEach-Object { $_.Name }';

  /// 读取系统字体族列表；任何失败均返回空列表（调用方回退到内置字体）。
  Future<List<String>> loadFamilies() async {
    if (!Platform.isWindows) return const [];
    Process? process;
    try {
      process = await Process.start('powershell.exe', [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        _enumerateScript,
      ]);
      process.stdin.close().ignore();
      process.stderr.drain<void>().ignore();
      final stdout = process.stdout.transform(utf8.decoder).join();
      final exitCode = await process.exitCode.timeout(
        AppConstants.systemFontLoadTimeout,
      );
      if (exitCode != 0) return const [];
      return parseFamilies(await stdout);
    } catch (_) {
      // 超时或异常时结束子进程，避免残留 PowerShell。
      process?.kill();
      return const [];
    }
  }

  /// 解析枚举输出：去空白、去 BOM、去竖排字体（`@` 前缀）、大小写不敏感去重并排序。
  static List<String> parseFamilies(String output) {
    final seen = <String>{};
    final families = <String>[];
    for (final line in const LineSplitter().convert(
      output.replaceAll('\uFEFF', ''),
    )) {
      final name = line.trim();
      if (name.isEmpty || name.startsWith('@')) continue;
      if (seen.add(name.toLowerCase())) families.add(name);
    }
    families.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return List.unmodifiable(families);
  }

  /// 按关键字（大小写不敏感）过滤字体族。
  static List<String> filter(List<String> families, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return families;
    return families
        .where((f) => f.toLowerCase().contains(q))
        .toList(growable: false);
  }
}
