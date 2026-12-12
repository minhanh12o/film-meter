/// Màu ánh sáng và gợi ý kính lọc màu cho phim.
///
/// Điện thoại chỉ ước lượng được nhiệt độ màu (K) từ cân bằng trắng của camera,
/// có thể lệch vài trăm K. Đủ để biết ánh sáng vàng hay trắng và chọn kính lọc,
/// không thay được máy đo màu chuyên dụng.

/// Phim cân bằng ánh sáng đèn (T, 3200K) hay ánh sáng ngày (D, 5500K).
enum FilmBalance { tungsten, daylight }

extension FilmBalanceX on FilmBalance {
  double get kelvin => this == FilmBalance.tungsten ? 3200 : 5500;
  String get short => this == FilmBalance.tungsten ? 'T' : 'D';
  String get label => this == FilmBalance.tungsten ? 'Phim cân bằng đèn (T)' : 'Phim ánh sáng ngày (D)';
}

class ColorFilter {
  final String name;
  final double mired; // dương: làm ấm (vàng hơn), âm: làm lạnh (xanh hơn)
  final double stops; // phải mở thêm bao nhiêu stop khi gắn kính
  final String look;
  const ColorFilter(this.name, this.mired, this.stops, this.look);
}

/// Các kính lọc màu thông dụng (số mired và hệ số kính theo bảng của hãng).
const kColorFilters = <ColorFilter>[
  ColorFilter('85B', 131, 2 / 3, 'cam'),
  ColorFilter('85', 112, 2 / 3, 'cam'),
  ColorFilter('85C', 81, 1 / 3, 'cam nhạt'),
  ColorFilter('81EF', 53, 2 / 3, 'vàng ấm'),
  ColorFilter('81A', 18, 1 / 3, 'vàng nhạt'),
  ColorFilter('82A', -21, 1 / 3, 'xanh nhạt'),
  ColorFilter('80D', -56, 1 / 3, 'xanh nhạt'),
  ColorFilter('80C', -81, 1, 'xanh'),
  ColorFilter('80B', -112, 5 / 3, 'xanh'),
  ColorFilter('80A', -131, 2, 'xanh đậm'),
];

ColorFilter? filterByName(String name) {
  for (final f in kColorFilters) {
    if (f.name == name) return f;
  }
  return null;
}

/// Tên loại ánh sáng theo nhiệt độ màu.
String lightName(double k) {
  if (k <= 0) return '';
  if (k < 2400) return 'Ánh nến, đèn rất vàng';
  if (k < 3600) return 'Đèn vàng (sợi đốt, halogen)';
  if (k < 4500) return 'Đèn trắng ấm, nắng sớm hoặc chiều';
  if (k < 6200) return 'Nắng ban ngày';
  if (k < 7500) return 'Trời nhiều mây';
  return 'Bóng râm, trời xanh';
}

class FilterAdvice {
  final double sceneK;
  final double shift; // mired cần bù: dương = cần làm ấm
  final ColorFilter? filter; // null = không cần kính
  final String cast; // ảnh sẽ ngả màu gì nếu không gắn kính
  const FilterAdvice(this.sceneK, this.shift, this.filter, this.cast);

  /// Lời khuyên một câu, dễ hiểu.
  String get text {
    final f = filter;
    if (f == null) return 'Ánh sáng hợp với phim này, không cần kính lọc màu.';
    final st = f.stops >= 1 ? '+${_stops(f.stops)} stop' : '+${_stops(f.stops)} stop';
    return 'Ảnh sẽ $cast. Nên gắn kính ${f.name} (${f.look}) và mở thêm $st.';
  }
}

String _stops(double s) {
  final n = (s * 3).round();
  if (n % 3 == 0) return '${n ~/ 3}';
  final whole = n ~/ 3, frac = n % 3;
  return whole == 0 ? '$frac/3' : '$whole $frac/3';
}

/// Gợi ý kính lọc cho [film] dưới ánh sáng [sceneK] (K).
FilterAdvice adviseFilter(double sceneK, FilmBalance film) {
  final shift = 1e6 / film.kelvin - 1e6 / sceneK; // >0: cảnh xanh hơn phim → cần làm ấm
  if (shift.abs() < 25) return FilterAdvice(sceneK, shift, null, '');
  ColorFilter? best;
  for (final f in kColorFilters) {
    if ((f.mired > 0) != (shift > 0)) continue;
    if (best == null || (f.mired - shift).abs() < (best.mired - shift).abs()) best = f;
  }
  final cast = shift > 0 ? (shift > 80 ? 'ngả xanh rõ' : 'hơi ngả xanh') : (shift < -80 ? 'ngả cam rõ' : 'hơi ngả vàng');
  return FilterAdvice(sceneK, shift, best, cast);
}

/// Làm tròn nhiệt độ màu để hiển thị (bước 100K).
String kelvinLabel(double k) => k <= 0 ? '—' : '≈ ${((k / 100).round() * 100)}K';
