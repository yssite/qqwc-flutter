/// 应用内更新：查询 GitHub Release、多线程分段下载 APK、交给系统安装器。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../core/app_log.dart';

class UpdateAsset {
  const UpdateAsset({
    required this.name,
    required this.url,
    required this.size,
  });

  final String name;
  final String url;
  final int size;

  double get sizeMb => size / (1024 * 1024);
}

class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.notes,
    required this.pageUrl,
    required this.assets,
  });

  final String version;
  final String notes;
  final String pageUrl;
  final List<UpdateAsset> assets;
}

class UpdateCheckResult {
  const UpdateCheckResult.ok(this.info)
      : ok = true,
        error = '';

  const UpdateCheckResult.failed(this.error)
      : ok = false,
        info = null;

  final UpdateInfo? info;
  final bool ok;
  final String error;

  bool get hasUpdate => ok && info != null;
}

class Updater {
  Updater._();

  static const String repo = 'yssite/qqwc-flutter';
  static const String repoUrl = 'https://github.com/$repo';
  static const String releasesUrl = '$repoUrl/releases';
  static const String _apiLatest =
      'https://api.github.com/repos/$repo/releases/latest';

  static const _channel = MethodChannel('globalspeed/updater');

  /// GitHub 加速镜像（按顺序尝试）。资源路径直接用「镜像前缀 + 原始 URL」。
  /// gh-proxy.com 的证书近期过期，因此默认用 ghfast.top，它支持 Range 分段请求。
  static const List<String> mirrors = [
    'https://ghfast.top/',
    'https://gh-proxy.com/',
  ];

  /// 当前设备 ABI（如 arm64-v8a），取不到返回空。
  static Future<List<String>> abis() async {
    try {
      final list = await _channel.invokeListMethod<String>('abis');
      return list ?? const [];
    } catch (_) {
      return const [];
    }
  }

  static Future<bool> canInstall() async {
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>('info');
      return map?['installAllowed'] == true;
    } catch (_) {
      return true;
    }
  }

  /// 仅 Android 支持应用内拉起系统 APK 安装器；iOS / PC 跳转到发布页或打开所在目录。
  static bool get supportsSelfInstall => Platform.isAndroid;

  static Future<bool> openUrl(String url) async {
    try {
      final ok =
          await _channel.invokeMethod<bool>('openUrl', {'url': url}) ?? false;
      if (ok) return true;
    } catch (_) {}
    // 桌面端兜底：未注册原生通道时直接拉起系统默认浏览器
    try {
      if (Platform.isWindows) {
        await Process.run('cmd', ['/c', 'start', '', url]);
        return true;
      }
      if (Platform.isMacOS) {
        await Process.run('open', [url]);
        return true;
      }
      if (Platform.isLinux) {
        await Process.run('xdg-open', [url]);
        return true;
      }
    } catch (_) {}
    return false;
  }

  /// 桌面端打开导出文件所在的文件夹并尽量选中该文件。
  static Future<bool> openContainingFolder(String filePath) async {
    try {
      if (Platform.isWindows) {
        await Process.run('explorer', ['/select,$filePath']);
        return true;
      }
      if (Platform.isMacOS) {
        await Process.run('open', ['-R', filePath]);
        return true;
      }
      if (Platform.isLinux) {
        final dir = File(filePath).parent.path;
        await Process.run('xdg-open', [dir]);
        return true;
      }
    } catch (_) {}
    return false;
  }

  static Future<bool> openInstallSettings() async {
    try {
      return await _channel.invokeMethod<bool>('installSettings') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> install(String path) async {
    try {
      return await _channel.invokeMethod<bool>('install', {'path': path}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// 查询最新 Release。
  /// [UpdateCheckResult.ok] 为 false 表示网络/接口失败（不能据此认为「已是最新」）。
  static Future<UpdateCheckResult> checkLatest({
    required String currentVersion,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(Uri.parse(_apiLatest));
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      req.headers.set(HttpHeaders.userAgentHeader, 'FlutterWangCe');
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        AppLog.warn('update', 'GitHub API ${res.statusCode}');
        return UpdateCheckResult.failed('GitHub API ${res.statusCode}');
      }
      final text = await res.transform(utf8.decoder).join();
      final map = jsonDecode(text) as Map<String, dynamic>;
      final tag = '${map['tag_name'] ?? ''}';
      final version = tag.replaceFirst(RegExp(r'^v'), '');
      if (version.isEmpty) {
        return UpdateCheckResult.failed('Release 缺少版本号');
      }
      final assets = <UpdateAsset>[];
      for (final item in (map['assets'] as List<dynamic>? ?? const [])) {
        final a = (item as Map).cast<String, dynamic>();
        assets.add(
          UpdateAsset(
            name: '${a['name'] ?? ''}',
            url: '${a['browser_download_url'] ?? ''}',
            size: (a['size'] as num?)?.toInt() ?? 0,
          ),
        );
      }
      final info = UpdateInfo(
        version: version,
        notes: '${map['body'] ?? ''}',
        pageUrl: '${map['html_url'] ?? releasesUrl}',
        assets: assets,
      );
      AppLog.info('update', '最新版本 $version，资源 ${assets.length} 个');
      if (!isNewer(version, currentVersion)) {
        return const UpdateCheckResult.ok(null);
      }
      return UpdateCheckResult.ok(info);
    } catch (e) {
      AppLog.warn('update', '检查更新失败：$e');
      return UpdateCheckResult.failed('$e');
    } finally {
      client.close(force: true);
    }
  }

  /// 语义化版本比较：`1.2.10 > 1.2.9`。
  static bool isNewer(String candidate, String current) {
    final a = _parse(candidate);
    final b = _parse(current);
    for (var i = 0; i < math.max(a.length, b.length); i++) {
      final x = i < a.length ? a[i] : 0;
      final y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  static List<int> _parse(String v) {
    final cleaned = v.trim().replaceFirst(RegExp(r'^[vV]'), '');
    return cleaned
        .split(RegExp(r'[.+-]'))
        .map((part) {
          final m = RegExp(r'\d+').firstMatch(part);
          return m == null ? 0 : int.parse(m.group(0)!);
        })
        .toList(growable: false);
  }

  /// 按设备 ABI / 平台选择安装包，找不到就用 universal，再退回首个资产。
  static UpdateAsset? pickAsset(List<UpdateAsset> assets, List<String> abis) {
    for (final abi in abis) {
      final hit = assets.where((a) => a.name.contains(abi)).toList();
      if (hit.isNotEmpty) return hit.first;
    }
    if (abis.isEmpty) {
      final platKey = Platform.isWindows
          ? 'windows'
          : Platform.isIOS
              ? '.ipa'
              : Platform.isMacOS
                  ? 'macos'
                  : Platform.isLinux
                      ? 'linux'
                      : '';
      if (platKey.isNotEmpty) {
        final hit = assets
            .where((a) => a.name.toLowerCase().contains(platKey))
            .toList();
        if (hit.isNotEmpty) return hit.first;
      }
    }
    final universal = assets
        .where((a) => a.name.contains('universal'))
        .toList();
    if (universal.isNotEmpty) return universal.first;
    return assets.isEmpty ? null : assets.first;
  }

  /// 已下载完成的安装包（App 重启后仍可复用，避免重复下载）。
  static Future<File?> cachedPath(UpdateAsset asset) async {
    try {
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/update-${asset.name}');
      return await f.exists() ? f : null;
    } catch (_) {
      return null;
    }
  }

  /// 多线程分段下载。直连失败会自动换镜像重试；[preferMirror] 为 true 时直接用镜像。
  static Future<File> download(
    UpdateAsset asset, {
    void Function(int received, int total)? onProgress,
    bool Function()? isCanceled,
    int threads = 6,
    bool preferMirror = false,
  }) async {
    final candidates = <String>[
      if (!preferMirror) asset.url,
      for (final m in mirrors) '$m${asset.url}',
      if (preferMirror) asset.url,
    ];

    Object? lastError;
    for (var i = 0; i < candidates.length; i++) {
      if (isCanceled?.call() == true) throw const _Canceled();
      final url = candidates[i];
      try {
        AppLog.info('update', '下载源 ${i + 1}/${candidates.length}：$url');
        return await _downloadFrom(
          asset,
          url,
          onProgress: onProgress,
          isCanceled: isCanceled,
          threads: threads,
        );
      } on _Canceled {
        rethrow;
      } catch (e) {
        lastError = e;
        AppLog.warn('update', '下载源失败：$url → $e');
      }
    }
    throw lastError ?? Exception('所有下载源都失败了');
  }

  static Future<File> _downloadFrom(
    UpdateAsset asset,
    String url, {
    void Function(int received, int total)? onProgress,
    bool Function()? isCanceled,
    int threads = 6,
  }) async {
    final dir = await getTemporaryDirectory();
    final target = File('${dir.path}/update-${asset.name}');
    if (await target.exists()) await target.delete();

    final total = await _probeSize(url, fallback: asset.size);
    final usable = total > 1024 * 1024;
    final count = usable ? math.min(threads, 8) : 1;

    final parts = <File>[];
    final received = List<int>.filled(count, 0);

    Future<void> fetchRange(int index, int start, int end) async {
      final part = File('${target.path}.part$index');
      parts.add(part);
      final sink = part.openWrite();
      var got = 0;
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 10);
      try {
        final req = await client.getUrl(Uri.parse(url));
        req.headers.set(HttpHeaders.userAgentHeader, 'FlutterWangCe');
        req.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-$end');
        final res = await req.close();
        if (res.statusCode != 200 && res.statusCode != 206) {
          throw HttpException('HTTP ${res.statusCode}');
        }
        await for (final chunk in res) {
          if (isCanceled?.call() == true) break;
          sink.add(chunk);
          got += chunk.length;
          received[index] = got;
          onProgress?.call(received.fold(0, (a, b) => a + b), total);
        }
      } finally {
        await sink.close();
        client.close(force: true);
      }
    }

    if (isCanceled?.call() == true) throw const _Canceled();

    if (count == 1) {
      await fetchRange(0, 0, math.max(0, total - 1));
    } else {
      final chunk = (total / count).ceil();
      final futures = <Future<void>>[];
      for (var i = 0; i < count; i++) {
        final start = i * chunk;
        final end = math.min(total - 1, start + chunk - 1);
        if (start > end) break;
        futures.add(fetchRange(i, start, end));
      }
      await Future.wait(futures);
    }

    if (isCanceled?.call() == true) throw const _Canceled();

    // 合并分段
    final sink = target.openWrite();
    try {
      parts.sort((a, b) => a.path.compareTo(b.path));
      for (final part in parts) {
        if (await part.exists()) {
          await sink.addStream(part.openRead());
          await part.delete();
        }
      }
    } finally {
      await sink.close();
    }

    final length = await target.length();
    AppLog.info('update', '下载完成 ${asset.name} $length/$total 字节');
    if (total > 0 && length != total) {
      await target.delete();
      throw FileSystemException('下载不完整（$length/$total）');
    }
    onProgress?.call(length, total);
    return target;
  }

  /// 用 0-0 的 Range 请求拿总长度，顺便判断是否支持分段。
  static Future<int> _probeSize(String url, {int fallback = 0}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set(HttpHeaders.userAgentHeader, 'FlutterWangCe');
      req.headers.set(HttpHeaders.rangeHeader, 'bytes=0-0');
      final res = await req.close();
      final range = res.headers.value(HttpHeaders.contentRangeHeader);
      await res.drain<void>();
      if (range != null && range.contains('/')) {
        final total = int.tryParse(range.split('/').last.trim()) ?? 0;
        if (total > 0) return total;
      }
      final len = res.contentLength;
      if (len > 0) return len;
    } catch (e) {
      AppLog.warn('update', '探测大小失败：$e');
    } finally {
      client.close(force: true);
    }
    return fallback;
  }

  static Future<void> clearDownloads() async {
    try {
      final dir = await getTemporaryDirectory();
      await for (final entity in dir.list()) {
        if (entity is File && entity.path.contains('update-')) {
          await entity.delete();
        }
      }
    } catch (_) {}
  }
}

class _Canceled implements Exception {
  const _Canceled();
}

bool isUpdateCanceled(Object error) => error is _Canceled;
