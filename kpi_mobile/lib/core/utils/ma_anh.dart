import 'dart:io';

/// Mã riêng của một tấm ảnh, gửi kèm khi tải ảnh lên (`maAnh`).
///
/// 15/12/2026: Cloudinary có ~700 "ảnh mồ côi" trong hơn một tháng, nhiều báo
/// cáo thực chiến thành "không có ảnh". Mạng chập chờn thì điện thoại hết chờ
/// và coi như hỏng, trong khi máy chủ đã nhận xong ảnh; gửi lại là ra thêm một
/// ảnh mới, ảnh trước nằm đó không ai dùng.
///
/// Nay mỗi tấm ảnh có một mã cố định. Máy chủ đặt tên ảnh theo mã (ghép với
/// người gửi) và không ghi đè: gửi lại bao nhiêu lần cũng nhận về đúng một ảnh,
/// cùng một đường dẫn — và máy chủ nhận ra báo cáo gửi lại nhờ trùng ảnh.
///
/// Mã tính từ đường dẫn, dung lượng và giờ sửa của tệp ảnh gốc: cùng tệp ra
/// cùng mã (kể cả khi bấm gửi lại sau khi báo lỗi), chụp ảnh khác ra mã khác.
String maAnhCuaFile(File f) {
  int dai = 0;
  int sua = 0;
  try {
    final st = f.statSync();
    dai = st.size;
    sua = st.modified.millisecondsSinceEpoch;
  } catch (_) {}
  return maAnhTuChuoi('${f.path}|$dai|$sua');
}

/// Mã 17 ký tự (chữ f + 16 số hex) từ một chuỗi — hai lượt băm FNV-1a 32 bit.
/// Chỉ dùng phép tính 32 bit nên ra kết quả như nhau trên mọi máy.
String maAnhTuChuoi(String s) {
  int a = 0x811c9dc5;
  int b = 0x050c5d1f;
  for (final c in s.codeUnits) {
    a = ((a ^ c) * 0x01000193) & 0xFFFFFFFF;
    b = ((b ^ c) * 0x01000193) & 0xFFFFFFFF;
    b = ((b ^ (b >> 15)) * 0x2c1b3c6d) & 0xFFFFFFFF;
  }
  return 'f${a.toRadixString(16).padLeft(8, '0')}${b.toRadixString(16).padLeft(8, '0')}';
}
