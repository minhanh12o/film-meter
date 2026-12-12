import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';
import 'update.dart';

/// Apps Script của Film Garden: nội dung "Có gì mới" do shop sửa ở trang quản lý (tab Tải app).
const kReleaseApi = 'https://script.google.com/macros/s/AKfycbwMDndgVAvjE7RwTAWAEdL9NKQdwZKOFKYI28B9TWWHTT1ao3Jz0a0LPwdO6pXHUfhMHg/exec';

class ReleaseNotes {
  final String version;
  final String title;
  final List<(String, String)> items;
  final String closing;
  const ReleaseNotes(this.version, this.title, this.items, this.closing);
}

/// Nội dung có sẵn trong app, dùng khi không có mạng (và cho bản Google Play).
const kBuiltInNotes = ReleaseNotes('0.8', 'Sổ ghi khung hình và đo màu ánh sáng', [
  ('Sổ ghi khung hình', 'Mở cuộn mới với tên phim, ISO và 27 hoặc 36 kiểu. Mỗi lần bấm máy, chạm Ghi khung để lưu khẩu, tốc độ, giờ và nơi chụp.'),
  ('Biết cuộn còn mấy kiểu', 'Màn đo sáng luôn hiện cuộn đang chụp và số kiểu còn lại, gần hết cuộn app sẽ nhắc.'),
  ('Đo màu ánh sáng', 'App cho biết ánh sáng đang vàng như đèn hay trắng như nắng, kèm nhiệt độ màu ước lượng.'),
  ('Gợi ý kính lọc', 'Chọn phim cân bằng đèn (T) hay ánh sáng ngày (D), app gợi ý gắn kính 85 hoặc 80A và tự bù sáng cho kính.'),
], 'Cảm ơn bạn đã chụp phim cùng Film Garden.');

/// Lấy nội dung "Có gì mới" của một bản build từ trang quản lý. Null nếu không lấy được.
Future<ReleaseNotes?> fetchNotes(int build) async {
  if (kPlayStore || build <= 0) return null;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final req = await client.getUrl(Uri.parse('$kReleaseApi?action=getAppNotes&build=$build'));
    final res = await req.close().timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) {
      await res.drain<void>();
      return null;
    }
    final j = jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
    if (j['result'] != 'success') return null;
    final items = <(String, String)>[
      for (final d in (j['ds'] as List? ?? []))
        if (d is List && d.isNotEmpty) ('${d[0]}', d.length > 1 ? '${d[1]}' : ''),
    ];
    final title = '${j['tieude'] ?? ''}'.trim();
    if (title.isEmpty && items.isEmpty) return null;
    return ReleaseNotes('${j['v'] ?? kVersion}', title, items, '${j['loi'] ?? ''}');
  } catch (_) {
    return null;
  } finally {
    client.close();
  }
}

/// Lần đầu mở app sau khi cập nhật: hiện bảng "Có gì mới" một lần cho mỗi bản.
Future<void> maybeShowWhatsNew(BuildContext context) async {
  final p = await SharedPreferences.getInstance();
  final seen = p.getInt('seenBuild');
  final me = kBuild > 0 ? kBuild : 0;
  // Người mới cài lần đầu (chưa có cài đặt nào) thì không cần bảng này.
  final isUpdate = seen != null ? seen < me : p.containsKey('iso');
  await p.setInt('seenBuild', me);
  if (!isUpdate || me == 0) return;
  final notes = await fetchNotes(me) ?? (kVersion == kBuiltInNotes.version ? kBuiltInNotes : null);
  if (notes == null || !context.mounted) return;
  await showWhatsNew(context, notes);
}

Future<void> showWhatsNew(BuildContext context, ReleaseNotes n) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: kBg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (c) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.88),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Có gì mới · bản ${n.version}', style: arch(13, weight: 700, color: kRed)),
            const SizedBox(height: 6),
            Text(n.title.isEmpty ? 'Bản cập nhật mới' : n.title, style: arch(26, weight: 800, width: 82, height: 1.1)),
            const SizedBox(height: 14),
            for (final (i, it) in n.items.indexed)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: kLine))),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: kText, shape: BoxShape.circle),
                    child: Text('${i + 1}', style: arch(12, weight: 700, color: kBg)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(it.$1, style: arch(16, weight: 700)),
                      if (it.$2.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text(it.$2, style: arch(14, color: kMuted, height: 1.45))),
                    ]),
                  ),
                ]),
              ),
            if (n.closing.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(n.closing, style: arch(13, color: kMuted))),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                onPressed: () => Navigator.pop(c),
                style: FilledButton.styleFrom(backgroundColor: kText, foregroundColor: kBg, shape: const StadiumBorder()),
                child: Text('Bắt đầu dùng', style: arch(16, weight: 700, color: kBg)),
              ),
            ),
          ]),
        ),
      ),
    ),
  );
}
