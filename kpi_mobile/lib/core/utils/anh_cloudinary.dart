/// Xin Cloudinary bản ảnh vừa đủ hiển thị thay vì ảnh gốc.
///
/// 30/11/2026: Cloudinary gói Free đã dùng 20,4/25 credit trong 30 ngày, 81% băng
/// thông là app tải ảnh gốc — ảnh chụp màn hình PNG 3–8 MB của bài đăng / thực
/// chiến, mỗi ảnh bị tải ~80 lần/tháng — chỉ để vẽ một ô 44×44 trong danh sách
/// lịch sử. Cloudinary thu nhỏ + đổi sang JPEG ngay trên link (chèn biến đổi sau
/// `/image/upload/`), bản đã tạo được lưu sẵn ở CDN, lần sau không tốn thêm.
///
/// 15/12/2026: mỗi bản Cloudinary tự thu nhỏ vẫn tốn 1 lượt biến đổi (~5.000
/// lượt/tháng ≈ 5 credit). Ảnh tải lên từ nay máy chủ nén sẵn và tự làm kèm bản
/// thu nhỏ 200×200: tên ảnh gốc có đuôi `_g`, bản thu nhỏ cùng tên đuôi `_t.jpg`.
/// Những ảnh này lấy thẳng, không nhờ Cloudinary biến đổi nữa.
///
/// Phải khớp với Web Admin (src/utils/anhCloudinary.js) và máy chủ
/// (CloudinaryService.DUOI_CO_THU_NHO).
///
/// Link không phải ảnh Cloudinary (S3, YouTube…) giữ nguyên.
library;

/// Ô ảnh nhỏ trong danh sách (44–64 điểm, màn hình 3x ≈ 200 px).
const String bienDoiThuNho = 'c_fill,w_200,h_200,q_auto,f_jpg';

/// Xem ảnh lớn: không phóng to ảnh nhỏ, ảnh chụp màn hình điện thoại (1080 px)
/// giữ nguyên độ nét, chỉ đổi PNG nặng sang JPEG.
const String bienDoiXemLon = 'c_limit,w_1280,q_auto,f_jpg';

/// Ảnh gốc đã có bản thu nhỏ do máy chủ tự làm: `…/image/upload/v123/<tên>_g.<đuôi>`.
/// Link đã chèn biến đổi (`c_…/`, `w_…/`) thì không tính.
final RegExp _coThuNhoRieng = RegExp(
    r'^(https://res\.cloudinary\.com/[^/]+/image/upload/)(?![a-z]{1,3}_[^/]*/)(?:v\d+/)?([^?#]+)_g\.[A-Za-z0-9]+$');

/// 18/12/2026: ảnh mới lưu trên Cloudflare R2 (máy chủ KhoAnhR2), link dạng
/// `https://<tên miền R2>/kpi-system/<tên>_g.<đuôi>`, bản thu nhỏ `<tên>_t.jpg` cạnh bên.
/// R2 không biến đổi ảnh được: xem lớn thì lấy thẳng ảnh gốc (đã nén ≤ 1920 px).
final RegExp _r2CoThuNho =
    RegExp(r'^(https://(?!res\.cloudinary\.com/)[^/?#]+/kpi-system/[^?#/]+)_g\.[A-Za-z0-9]+$');

String anhThuNho(String url) {
  final m = _coThuNhoRieng.firstMatch(url);
  // Không biết số phiên bản của bản thu nhỏ: Cloudinary nhận "v1" cho mọi ảnh
  if (m != null) return '${m[1]}v1/${m[2]}_t.jpg';
  final r2 = _r2CoThuNho.firstMatch(url);
  if (r2 != null) return '${r2[1]}_t.jpg';
  return _chenBienDoi(url, bienDoiThuNho);
}

String anhXemLon(String url) {
  // Ảnh gốc đã được máy chủ nén (JPEG ≤ 1920 px): xem thẳng, khỏi tốn lượt biến đổi
  if (_coThuNhoRieng.hasMatch(url)) return url;
  return _chenBienDoi(url, bienDoiXemLon);
}

String _chenBienDoi(String url, String bienDoi) {
  const moc = '/image/upload/';
  final i = url.indexOf(moc);
  if (!url.startsWith('https://res.cloudinary.com/') || i < 0) return url;
  final sau = url.substring(i + moc.length);
  // Link đã có biến đổi (c_…, w_…) thì không chèn thêm lần nữa
  if (RegExp(r'^[a-z]{1,3}_[^/]*/').hasMatch(sau)) return url;
  return '${url.substring(0, i + moc.length)}$bienDoi/$sau';
}
