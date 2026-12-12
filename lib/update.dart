import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'native.dart';
import 'theme.dart';
import 'whatsnew.dart';
import 'widgets.dart';

/// Phiên bản hiển thị (đổi khi ra bản mới: 0.1 → 0.2 …).
const kVersion = String.fromEnvironment('VERSION', defaultValue: '0.8');

/// Số bản do GitHub Actions gắn khi build.
const kBuild = int.fromEnvironment('BUILD', defaultValue: 0);

const kRepo = 'minhanh12o/film-meter';

/// Bản đăng trên Google Play: không tự cập nhật (Play tự lo), không gọi mạng.
const kPlayStore = bool.fromEnvironment('PLAY', defaultValue: false);

const kSiteUrl = 'https://minhanh12o.github.io/film-meter/';
const kPrivacyUrl = 'https://minhanh12o.github.io/film-meter/privacy.html';
const kGuideUrl = 'https://minhanh12o.github.io/film-meter/huong-dan.html';

class UpdateInfo {
  final int build;
  final String name;
  final String notes;
  final String pageUrl;
  final String? apkUrl;
  const UpdateInfo(this.build, this.name, this.notes, this.pageUrl, this.apkUrl);
}

/// Hỏi GitHub bản mới nhất. Trả null nếu đang là bản mới nhất hoặc không hỏi được.
Future<UpdateInfo?> checkUpdate() async {
  if (kBuild <= 0 || kPlayStore) return null;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  try {
    final req = await client.getUrl(Uri.parse('https://api.github.com/repos/$kRepo/releases/latest'));
    req.headers.set('Accept', 'application/vnd.github+json');
    req.headers.set('User-Agent', 'FilmMeter-App');
    final res = await req.close();
    if (res.statusCode != 200) {
      await res.drain<void>();
      return null;
    }
    final j = jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
    final tag = j['tag_name']?.toString() ?? '';
    final n = int.tryParse(RegExp(r'build-(\d+)').firstMatch(tag)?.group(1) ?? '') ?? 0;
    if (n <= kBuild) return null;
    String? apk;
    for (final a in (j['assets'] as List? ?? [])) {
      if (a is Map && a['name'].toString().endsWith('.apk')) apk = a['browser_download_url']?.toString();
    }
    return UpdateInfo(n, (j['name'] ?? tag).toString(), (j['body'] ?? '').toString().trim(), (j['html_url'] ?? '').toString(), apk);
  } catch (_) {
    return null;
  } finally {
    client.close();
  }
}

Future<void> showUpdateDialog(BuildContext context, UpdateInfo u) async {
  // Nội dung "Có gì mới" do shop viết ở trang quản lý; không có thì dùng ghi chú của bản build.
  final n = await fetchNotes(u.build);
  if (!context.mounted) return;
  final body = n != null
      ? [if (n.title.isNotEmpty) n.title, for (final it in n.items) '• ${it.$1}'].join('\n')
      : u.notes.split('\n').where((l) => l.trim().isNotEmpty && !l.startsWith('Co-Authored') && !l.startsWith('Claude-Session')).take(6).join('\n');
  return showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: kCard,
      title: Text(n != null ? 'Có bản mới: Film Meter ${n.version}' : 'Có bản mới: ${u.name}'),
      content: SingleChildScrollView(
          child: Text('$body\n\nCập nhật mất khoảng một phút, số đo, cài đặt và sổ ghi khung hình vẫn giữ nguyên.')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Để sau')),
        FilledButton(
          onPressed: () async {
            Navigator.pop(c);
            final messenger = ScaffoldMessenger.maybeOf(context);
            final apk = u.apkUrl;
            if (apk == null) {
              await openUrl(u.pageUrl);
              return;
            }
            messenger?.showSnackBar(const SnackBar(content: Text('Đang tải bản mới… xong sẽ hiện màn hình cài đặt'), duration: Duration(seconds: 6)));
            final r = await installApk(apk, 'FilmMeter-${u.build}.apk');
            if (r != 'ok') {
              messenger?.showSnackBar(SnackBar(content: Text('Chưa cài được ($r) — mở trang tải về')));
              await openUrl(apk);
            }
          },
          child: const Text('Cập nhật'),
        ),
      ],
    ),
  );
}

class UpdateTile extends StatefulWidget {
  const UpdateTile({super.key});
  @override
  State<UpdateTile> createState() => _UpdateTileState();
}

class _UpdateTileState extends State<UpdateTile> {
  bool _busy = false;
  String _msg = '';

  Future<void> _check() async {
    setState(() {
      _busy = true;
      _msg = '';
    });
    final u = await checkUpdate();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _msg = u == null ? (kBuild <= 0 ? 'Bản chạy thử, không kiểm tra cập nhật' : 'Bạn đang dùng bản mới nhất') : '';
    });
    if (u != null) await showUpdateDialog(context, u);
  }

  @override
  Widget build(BuildContext context) {
    return Box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Label('Phiên bản'),
        const SizedBox(height: 4),
        Text('Film Meter $kVersion, bản $kBuild', style: const TextStyle(fontWeight: FontWeight.w600)),
        if (_msg.isNotEmpty) Text(_msg, style: const TextStyle(color: kMuted, fontSize: 12)),
        const SizedBox(height: 8),
        if (kPlayStore)
          const Text('Bản mới sẽ được cập nhật qua Google Play.', style: TextStyle(color: kMuted, fontSize: 13))
        else
          OutlinedButton(onPressed: _busy ? null : _check, child: Text(_busy ? 'Đang kiểm tra…' : 'Kiểm tra bản mới')),
        const SizedBox(height: 8),
        Wrap(spacing: 16, children: [
          TextButton(
            onPressed: () => openUrl(kGuideUrl),
            style: TextButton.styleFrom(foregroundColor: kText, padding: EdgeInsets.zero),
            child: const Text('Hướng dẫn sử dụng', style: TextStyle(decoration: TextDecoration.underline)),
          ),
          TextButton(
            onPressed: () => openUrl(kPrivacyUrl),
            style: TextButton.styleFrom(foregroundColor: kText, padding: EdgeInsets.zero),
            child: const Text('Chính sách quyền riêng tư', style: TextStyle(decoration: TextDecoration.underline)),
          ),
        ]),
      ]),
    );
  }
}

const kStoreUrl = 'https://filmgardenstore.com';

/// Ô "Về chúng tôi": ai làm app và vì sao.
class AboutTile extends StatelessWidget {
  const AboutTile({super.key});
  @override
  Widget build(BuildContext context) {
    return Box(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Label('Về chúng tôi'),
        const SizedBox(height: 10),
        Text('Làm bởi Film Garden', style: arch(22, weight: 700, width: 90, height: 1.1)),
        const SizedBox(height: 10),
        const Text(
          'Film Meter là món quà Film Garden dành tặng cộng đồng chụp phim, miễn phí và không quảng cáo.',
          style: TextStyle(fontSize: 14, height: 1.45),
        ),
        const SizedBox(height: 8),
        const Text(
          'Mỗi cuộn phim chỉ có vài chục khung hình, và khung nào cũng xứng đáng được phơi sáng đúng. '
          'Mong app giúp bạn bớt một lần phải đoán, thêm một tấm ảnh ưng ý.',
          style: TextStyle(fontSize: 14, height: 1.45, color: kMuted),
        ),
        const SizedBox(height: 6),
        TextButton(
          style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: kRed),
          onPressed: () => openUrl(kStoreUrl),
          child: const Text('filmgardenstore.com'),
        ),
        const SizedBox(height: 10),
        Container(height: 1, color: const Color(0x1A000000)),
        const SizedBox(height: 10),
        Text('© ${DateTime.now().year} Film Garden. Film Meter thuộc sở hữu của Film Garden.', style: const TextStyle(fontSize: 12, color: kMuted)),
      ]),
    );
  }
}
