import 'package:flutter_test/flutter_test.dart';
import 'package:kpi_mobile/core/utils/anh_cloudinary.dart';

/// 30/11/2026: app tải ảnh gốc PNG 3–8 MB chỉ để vẽ ô 44×44 → Cloudinary đã dùng
/// 81% băng thông của gói Free. Danh sách phải xin bản thu nhỏ.
void main() {
  const goc = 'https://res.cloudinary.com/dckyblfat/image/upload/v1789983098/kpi-system/78f0c9e1.png';

  test('ảnh Cloudinary → chèn biến đổi ngay sau /image/upload/', () {
    expect(anhThuNho(goc),
        'https://res.cloudinary.com/dckyblfat/image/upload/c_fill,w_200,h_200,q_auto,f_jpg/v1789983098/kpi-system/78f0c9e1.png');
    expect(anhXemLon(goc),
        'https://res.cloudinary.com/dckyblfat/image/upload/c_limit,w_1280,q_auto,f_jpg/v1789983098/kpi-system/78f0c9e1.png');
  });

  test('link không có số phiên bản vẫn chèn đúng chỗ', () {
    expect(anhThuNho('https://res.cloudinary.com/x/image/upload/kpi-system/a.jpg'),
        'https://res.cloudinary.com/x/image/upload/c_fill,w_200,h_200,q_auto,f_jpg/kpi-system/a.jpg');
  });

  test('đã có biến đổi thì không chèn lần nữa', () {
    final mot = anhThuNho(goc);
    expect(anhThuNho(mot), mot);
    expect(anhXemLon(mot), mot);
  });

  // 15/12/2026: máy chủ tự làm bản thu nhỏ lúc tải lên — không tốn lượt biến đổi
  test('ảnh có bản thu nhỏ tự làm (đuôi _g) → lấy bản _t.jpg, xem lớn bằng ảnh gốc', () {
    const moi = 'https://res.cloudinary.com/dckyblfat/image/upload/v1797320000/kpi-system/0f1e2d3c-aaaa-3bbb-8ccc-123456789abc_g.jpg';
    expect(anhThuNho(moi),
        'https://res.cloudinary.com/dckyblfat/image/upload/v1/kpi-system/0f1e2d3c-aaaa-3bbb-8ccc-123456789abc_t.jpg');
    expect(anhXemLon(moi), moi);
    // PNG nhỏ được giữ PNG, bản thu nhỏ vẫn là JPEG
    expect(anhThuNho('https://res.cloudinary.com/x/image/upload/v9/kpi-system/ab_g.png'),
        'https://res.cloudinary.com/x/image/upload/v1/kpi-system/ab_t.jpg');
  });

  test('tên có "_g" ở giữa hay link đã chèn biến đổi → không nhầm là ảnh có bản thu nhỏ', () {
    const giua = 'https://res.cloudinary.com/x/image/upload/v9/kpi-system/ab_gc.jpg';
    expect(anhThuNho(giua), 'https://res.cloudinary.com/x/image/upload/c_fill,w_200,h_200,q_auto,f_jpg/v9/kpi-system/ab_gc.jpg');
    const daBienDoi = 'https://res.cloudinary.com/x/image/upload/c_fill,w_200,h_200,q_auto,f_jpg/v9/kpi-system/ab_g.jpg';
    expect(anhThuNho(daBienDoi), daBienDoi);
  });

  // 18/12/2026: ảnh mới lưu trên Cloudflare R2 — giống Web Admin (anhCloudinary.js)
  test('ảnh R2 đuôi _g → ô nhỏ lấy bản _t.jpg cạnh bên, xem lớn bằng ảnh gốc', () {
    const r2 = 'https://anh.trilongland.vn/kpi-system/0f1e2d3c-aaaa-3bbb-8ccc-123456789abc_g.jpg';
    expect(anhThuNho(r2), 'https://anh.trilongland.vn/kpi-system/0f1e2d3c-aaaa-3bbb-8ccc-123456789abc_t.jpg');
    expect(anhXemLon(r2), r2);
    expect(anhThuNho('https://pub-abc.r2.dev/kpi-system/ab_g.png'), 'https://pub-abc.r2.dev/kpi-system/ab_t.jpg');
    // Không có bản thu nhỏ (HEIC…) hay ngoài thư mục kpi-system → giữ nguyên
    expect(anhThuNho('https://anh.trilongland.vn/kpi-system/ab.heic'), 'https://anh.trilongland.vn/kpi-system/ab.heic');
    expect(anhThuNho('https://anh.trilongland.vn/khac/ab_g.jpg'), 'https://anh.trilongland.vn/khac/ab_g.jpg');
  });

  test('không phải ảnh Cloudinary (S3, YouTube, rỗng) → giữ nguyên', () {
    const s3 = 'https://kpi-bucket.s3.ap-southeast-1.amazonaws.com/gop-y/a.png?X-Amz-Signature=abc';
    const yt = 'https://img.youtube.com/vi/abc/hqdefault.jpg';
    expect(anhThuNho(s3), s3);
    expect(anhXemLon(yt), yt);
    expect(anhThuNho(''), '');
  });
}
