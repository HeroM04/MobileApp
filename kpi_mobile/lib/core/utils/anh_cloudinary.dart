/// Xin Cloudinary bản ảnh vừa đủ hiển thị thay vì ảnh gốc.
///
/// 30/11/2026: Cloudinary gói Free đã dùng 20,4/25 credit trong 30 ngày, 81% băng
/// thông là app tải ảnh gốc — ảnh chụp màn hình PNG 3–8 MB của bài đăng / thực
/// chiến, mỗi ảnh bị tải ~80 lần/tháng — chỉ để vẽ một ô 44×44 trong danh sách
/// lịch sử. Cloudinary thu nhỏ + đổi sang JPEG ngay trên link (chèn biến đổi sau
/// `/image/upload/`), bản đã tạo được lưu sẵn ở CDN, lần sau không tốn thêm.
///
/// Link không phải ảnh Cloudinary (S3, YouTube…) giữ nguyên.
library;

/// Ô ảnh nhỏ trong danh sách (44–64 điểm, màn hình 3x ≈ 200 px).
const String bienDoiThuNho = 'c_fill,w_200,h_200,q_auto,f_jpg';

/// Xem ảnh lớn: không phóng to ảnh nhỏ, ảnh chụp màn hình điện thoại (1080 px)
/// giữ nguyên độ nét, chỉ đổi PNG nặng sang JPEG.
const String bienDoiXemLon = 'c_limit,w_1280,q_auto,f_jpg';

String anhThuNho(String url) => _chenBienDoi(url, bienDoiThuNho);

String anhXemLon(String url) => _chenBienDoi(url, bienDoiXemLon);

String _chenBienDoi(String url, String bienDoi) {
  const moc = '/image/upload/';
  final i = url.indexOf(moc);
  if (!url.startsWith('https://res.cloudinary.com/') || i < 0) return url;
  final sau = url.substring(i + moc.length);
  // Link đã có biến đổi (c_…, w_…) thì không chèn thêm lần nữa
  if (RegExp(r'^[a-z]{1,3}_[^/]*/').hasMatch(sau)) return url;
  return '${url.substring(0, i + moc.length)}$bienDoi/$sau';
}
