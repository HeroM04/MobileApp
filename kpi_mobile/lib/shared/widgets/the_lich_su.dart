import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/utils/anh_cloudinary.dart';
import 'history_date_list_view.dart';
import 'khieu_nai_bai.dart';

const _navy = Color(0xFF0F2C59);

/// Giờ "HH:mm" từ chuỗi ISO. Danh sách lịch sử đã gom theo ngày (ô chọn ngày /
/// tiêu đề ngày) nên mỗi dòng chỉ cần giờ.
String gioTuIso(Object? iso) {
  final dt = DateTime.tryParse(iso?.toString() ?? '')?.toLocal();
  if (dt == null) return '';
  return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
}

/// Lý do Admin từ chối ghi trong bản ghi: `rejectReason` (bài đăng, thực
/// chiến, đào tạo 1-1, chốt căn, chấm công) hoặc `reviewNote` (xin vắng,
/// gieo hạt). Chỉ trả khi bản ghi đang bị từ chối.
String? lyDoTuChoiCua(Map<String, dynamic> item) {
  if (!laTuChoi(item)) return null;
  for (final k in ['rejectReason', 'reviewNote']) {
    final v = item[k]?.toString().trim() ?? '';
    if (v.isNotEmpty) return v;
  }
  return null;
}

/// Dòng đỏ "Lý do từ chối: …" dưới mỗi thẻ lịch sử bị từ chối.
class DongLyDoTuChoi extends StatelessWidget {
  final String? lyDo;
  final int? soDong;
  const DongLyDoTuChoi(this.lyDo, {super.key, this.soDong = 2});

  @override
  Widget build(BuildContext context) {
    final s = lyDo?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Text(
        s.isEmpty ? 'Admin chưa ghi lý do từ chối.' : 'Lý do từ chối: $s',
        maxLines: soDong,
        overflow: soDong == null ? null : TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: Colors.red.shade700, fontWeight: FontWeight.w600, height: 1.3),
      ),
    );
  }
}

/// Admin bấm "Chỉ tính công" cho lượt chấm công vào: vẫn tính ngày công nhưng
/// không được điểm đúng giờ (0 điểm, hoặc tính là đi muộn). Trả nhãn hiển thị,
/// null nếu lượt này tính điểm bình thường.
String? chiTinhCongCua(Map<String, dynamic> item) {
  switch (item['chiTinhCong']?.toString()) {
    case 'KHONG_DIEM':
      return 'Admin chỉ tính công — không cộng điểm đúng giờ';
    case 'DI_MUON':
      return 'Admin chỉ tính công — tính là đi muộn';
  }
  return null;
}

/// Dòng cam dưới thẻ chấm công khi Admin "Chỉ tính công", kèm lý do Admin ghi.
class DongChiTinhCong extends StatelessWidget {
  final Map<String, dynamic> item;
  const DongChiTinhCong(this.item, {super.key});

  @override
  Widget build(BuildContext context) {
    final nhan = chiTinhCongCua(item);
    if (nhan == null) return const SizedBox.shrink();
    final lyDo = item['chiTinhCongLyDo']?.toString().trim() ?? '';
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Text(
        lyDo.isEmpty ? nhan : '$nhan: $lyDo',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: Colors.orange.shade800, fontWeight: FontWeight.w600, height: 1.3),
      ),
    );
  }
}

/// Hộp xem lượt chấm công Admin "Chỉ tính công": giờ chấm và lý do Admin ghi.
void xemChiTinhCong({
  required String tieuDe,
  List<MapEntry<String, String>> thongTin = const [],
  required Map<String, dynamic> item,
  BaiKhieuNai? khieuNai,
}) {
  final dong = thongTin.where((e) => e.value.trim().isNotEmpty).toList();
  final kn = khieuNai?.voiMoTa(_moTaBai(tieuDe, dong));
  final lyDo = item['chiTinhCongLyDo']?.toString().trim() ?? '';
  Get.dialog(AlertDialog(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    title: Text(tieuDe, style: const TextStyle(color: _navy, fontWeight: FontWeight.bold, fontSize: 17)),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final e in dong)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '${e.key}: ', style: const TextStyle(color: Color(0xFF64748B))),
                TextSpan(text: e.value, style: const TextStyle(fontWeight: FontWeight.w600)),
              ]), style: const TextStyle(fontSize: 13, height: 1.35)),
            ),
          const SizedBox(height: 8),
          _HopLyDo(
            [chiTinhCongCua(item) ?? '', if (lyDo.isNotEmpty) 'Lý do: $lyDo'].join('\n'),
            tieuDe: 'ADMIN CHỈ TÍNH CÔNG',
            mau: Colors.orange,
          ),
          const SizedBox(height: 8),
          const Text('Ngày này vẫn được tính công. Khoản điểm hiện trong mục Thông báo.',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.35)),
        ],
      ),
    ),
    actions: [if (kn != null) nutKhieuNai(kn), TextButton(onPressed: () => Get.back(), child: const Text('Đóng'))],
  ));
}

/// Hộp xem một yêu cầu bị từ chối cho các thẻ không dùng [xemChiTietLichSu]
/// (chấm công, chốt căn): vài dòng thông tin và lý do Admin ghi.
void xemYeuCauBiTuChoi({
  required String tieuDe,
  List<MapEntry<String, String>> thongTin = const [],
  String? lyDo,
  BaiKhieuNai? khieuNai,
}) {
  final dong = thongTin.where((e) => e.value.trim().isNotEmpty).toList();
  final kn = khieuNai?.voiMoTa(_moTaBai(tieuDe, dong));
  Get.dialog(AlertDialog(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    title: Text(tieuDe, style: const TextStyle(color: _navy, fontWeight: FontWeight.bold, fontSize: 17)),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final e in dong)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '${e.key}: ', style: const TextStyle(color: Color(0xFF64748B))),
                TextSpan(text: e.value, style: const TextStyle(fontWeight: FontWeight.w600)),
              ]), style: const TextStyle(fontSize: 13, height: 1.35)),
            ),
          const SizedBox(height: 8),
          _HopLyDo(lyDo),
        ],
      ),
    ),
    actions: [if (kn != null) nutKhieuNai(kn), TextButton(onPressed: () => Get.back(), child: const Text('Đóng'))],
  ));
}

/// Hộp xem một lượt chấm công không bị từ chối (đã duyệt, chờ duyệt): vài dòng
/// thông tin và nút Khiếu nại — như các mục khác, bài nào cũng khiếu nại được.
/// Hay gặp: app ghi giờ trễ hơn giờ tới nên bị tính muộn, hay chấm công ra mà
/// lượt ra không lên (bấm vào lượt vào của ngày đó để khiếu nại).
void xemLuotChamCong({
  required String tieuDe,
  List<MapEntry<String, String>> thongTin = const [],
  BaiKhieuNai? khieuNai,
}) {
  final dong = thongTin.where((e) => e.value.trim().isNotEmpty).toList();
  final kn = khieuNai?.voiMoTa(_moTaBai(tieuDe, dong));
  Get.dialog(AlertDialog(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    title: Text(tieuDe, style: const TextStyle(color: _navy, fontWeight: FontWeight.bold, fontSize: 17)),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final e in dong)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '${e.key}: ', style: const TextStyle(color: Color(0xFF64748B))),
                TextSpan(text: e.value, style: const TextStyle(fontWeight: FontWeight.w600)),
              ]), style: const TextStyle(fontSize: 13, height: 1.35)),
            ),
          if (kn != null) ...[
            const SizedBox(height: 8),
            const Text(
                'Giờ ghi nhận sai, bị tính muộn hay chấm công ra mà không thấy lượt ra? '
                'Bấm Khiếu nại, ghi giờ đúng, kèm ảnh nếu có.',
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.35)),
          ],
        ],
      ),
    ),
    actions: [if (kn != null) nutKhieuNai(kn), TextButton(onPressed: () => Get.back(), child: const Text('Đóng'))],
  ));
}

/// "Chấm công vào bị từ chối · 13/11/2026 08:31" — dòng mô tả bài ở đầu form khiếu nại.
String _moTaBai(String tieuDe, List<MapEntry<String, String>> dong) =>
    dong.isEmpty ? tieuDe : '$tieuDe · ${dong.first.value.trim()}';

/// Ô đỏ chứa lý do từ chối trong hộp chi tiết (ô cam cho "Chỉ tính công").
class _HopLyDo extends StatelessWidget {
  final String? lyDo;
  final String tieuDe;
  final MaterialColor mau;
  const _HopLyDo(this.lyDo, {this.tieuDe = 'LÝ DO TỪ CHỐI', this.mau = Colors.red});

  @override
  Widget build(BuildContext context) {
    final s = lyDo?.trim() ?? '';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: mau.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: mau.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tieuDe, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: mau.shade700)),
          const SizedBox(height: 4),
          Text(s.isEmpty ? 'Admin chưa ghi lý do.' : s,
              style: const TextStyle(fontSize: 13.5, height: 1.4, color: Color(0xFF1E293B))),
        ],
      ),
    );
  }
}

/// Một báo cáo đã nộp trong tab Lịch sử (Đào tạo 1-1, Thực chiến, Bài đăng):
/// ảnh thu nhỏ, tiêu đề, nội dung tóm tắt, giờ nộp, nhãn trạng thái. Bấm vào
/// mở [xemChiTietLichSu].
///
/// Trước đây Thực chiến và Bài đăng chỉ hiện "Thực chiến 04/11/2026" hay
/// "Bài đăng · Facebook" — nhân sự không xem lại được mình đã gửi ảnh gì,
/// ghi chú gì.
class TheLichSu extends StatelessWidget {
  final String? anh;
  final IconData bieuTuong;
  final String tieuDe;
  final String? phu;
  final String? noiDung;
  final Object? submittedAt;
  final String trangThai;
  final VoidCallback onTap;

  /// Lý do Admin từ chối — hiện thành dòng đỏ khi [trangThai] là REJECTED.
  final String? lyDoTuChoi;

  /// Có thì hiện nút "Xóa báo cáo" ở cuối thẻ (như "Hủy đơn" bên Xin vắng).
  /// Màn gọi chỉ truyền khi báo cáo còn chờ duyệt — máy chủ cũng chặn ca khác.
  final VoidCallback? onXoa;

  const TheLichSu({
    super.key,
    required this.anh,
    required this.bieuTuong,
    required this.tieuDe,
    this.phu,
    this.noiDung,
    required this.submittedAt,
    required this.trangThai,
    required this.onTap,
    this.lyDoTuChoi,
    this.onXoa,
  });

  @override
  Widget build(BuildContext context) {
    final coAnh = anh != null && anh!.isNotEmpty;
    final the = _noiDungThe(coAnh);
    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: onXoa == null
          ? the
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                the,
                Padding(
                  padding: const EdgeInsets.only(right: 8, bottom: 4),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: onXoa,
                      icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Colors.redAccent),
                      label: const Text('Xóa báo cáo',
                          style: TextStyle(fontSize: 12, color: Colors.redAccent)),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _noiDungThe(bool coAnh) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: coAnh
          ? ClipRRect(
              borderRadius: BorderRadius.circular(8),
              // Ô 44×44 chỉ cần ảnh thu nhỏ — trước đây tải nguyên ảnh gốc 3–8 MB
              child: Image.network(anhThuNho(anh!), width: 44, height: 44, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Icon(bieuTuong, color: _navy)),
            )
          : CircleAvatar(
              backgroundColor: _navy.withValues(alpha: 0.08),
              child: Icon(bieuTuong, color: _navy, size: 22),
            ),
      title: Text(tieuDe, maxLines: 2, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (phu != null && phu!.isNotEmpty)
              Text(phu!, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
            if (noiDung != null && noiDung!.isNotEmpty)
              Text(noiDung!, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Color(0xFF334155))),
            const SizedBox(height: 2),
            Text('Nộp lúc ${gioTuIso(submittedAt)}',
                style: const TextStyle(fontSize: 12, color: _navy, fontWeight: FontWeight.w600)),
            if (trangThai.toUpperCase() == 'REJECTED') DongLyDoTuChoi(lyDoTuChoi),
          ],
        ),
      ),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: statusColor(trangThai).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(statusLabel(trangThai),
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: statusColor(trangThai))),
      ),
    );
  }
}

/// Hộp xem đủ một báo cáo đã nộp: trạng thái kèm lời giải thích, các dòng
/// thông tin (loại, khách hàng, dự án…), nội dung nhân sự ghi, link và ảnh.
///
/// [nhomDiem] là nhóm điểm được cộng khi duyệt, ví dụ "Thực chiến", "Lan tỏa".
void xemChiTietLichSu({
  required String tieuDe,
  required Object? submittedAt,
  required String trangThai,
  required String nhomDiem,
  List<MapEntry<String, String>> thongTin = const [],
  String? noiDung,
  String? link,
  String? anh,
  String? lyDoTuChoi,
  BaiKhieuNai? khieuNai,
}) {
  final tt = trangThai.toUpperCase();
  final kn = khieuNai?.voiMoTa('$tieuDe · nộp ${formatIsoDate(submittedAt?.toString())}');
  final yNghia = switch (tt) {
    'APPROVED' => 'Admin đã duyệt — điểm $nhomDiem đã được cộng (xem khoản điểm ở mục Thông báo).',
    'REJECTED' => 'Admin không duyệt nên không được cộng điểm. Sửa theo lý do bên dưới rồi gửi lại.',
    _ => 'Đang chờ Admin duyệt. Duyệt xong mới được cộng điểm $nhomDiem.',
  };
  final dong = thongTin.where((e) => e.value.trim().isNotEmpty).toList();
  Get.dialog(AlertDialog(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    title: Text(tieuDe, style: const TextStyle(color: _navy, fontWeight: FontWeight.bold, fontSize: 17)),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Nộp lúc: ${formatIsoDate(submittedAt?.toString())}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: statusColor(tt).withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(yNghia, style: TextStyle(fontSize: 12.5, height: 1.4, color: statusColor(tt))),
          ),
          if (tt == 'REJECTED') ...[
            const SizedBox(height: 8),
            _HopLyDo(lyDoTuChoi),
          ],
          if (dong.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final e in dong)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '${e.key}: ', style: const TextStyle(color: Color(0xFF64748B))),
                  TextSpan(text: e.value, style: const TextStyle(fontWeight: FontWeight.w600)),
                ]), style: const TextStyle(fontSize: 13, height: 1.35)),
              ),
          ],
          if (noiDung != null && noiDung.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(noiDung, style: const TextStyle(fontSize: 14, height: 1.45)),
          ],
          if (link != null && link.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            InkWell(
              onTap: () {
                final uri = Uri.tryParse(link.trim());
                if (uri != null) launchUrl(uri, mode: LaunchMode.externalApplication);
              },
              child: Text(link.trim(),
                  style: const TextStyle(fontSize: 13, color: Colors.blue, decoration: TextDecoration.underline)),
            ),
          ],
          if (anh != null && anh.isNotEmpty) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(anhXemLon(anh), fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Text('Không tải được ảnh.',
                      style: TextStyle(fontSize: 12, color: Colors.grey))),
            ),
          ],
        ],
      ),
    ),
    actions: [if (kn != null) nutKhieuNai(kn), TextButton(onPressed: () => Get.back(), child: const Text('Đóng'))],
  ));
}
