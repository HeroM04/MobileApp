import 'package:shared_preferences/shared_preferences.dart';

/// Dọn bộ nhớ trên máy khi đăng xuất / hết phiên.
///
/// 17/12/2026: trước đây đăng xuất gọi `prefs.clear()` — xóa luôn các lượt chấm
/// công đang chờ gửi và bản nháp Thực chiến chưa gửi được. Ngày 16/12 bật ép
/// cập nhật: app cũ bấm chấm công ra bị máy chủ chặn, app tự đăng xuất, nhân sự
/// cập nhật rồi đăng nhập lại thì lượt chấm công ra đã mất, máy chủ không hề
/// nhận được. Hai mục này mỗi lượt đều ghi mã người gửi và chỉ được gửi lại khi
/// đúng người đó đăng nhập, nên giữ qua đăng xuất không lẫn sang người khác.
class BoNhoPhien {
  BoNhoPhien._();

  static const hangChoChamCong = 'hang_cho_cham_cong_v1';
  static const nhapThucChien = 'thuc_chien_nhap_v1';

  /// Những khóa KHÔNG xóa khi đăng xuất.
  static const giuKhiDangXuat = {hangChoChamCong, nhapThucChien};

  /// Xóa hồ sơ, bộ đệm của phiên; giữ lại [giuKhiDangXuat].
  static Future<void> don(SharedPreferences p) async {
    for (final k in p.getKeys().toList()) {
      if (!giuKhiDangXuat.contains(k)) await p.remove(k);
    }
  }
}
