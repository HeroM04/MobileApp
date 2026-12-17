import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/utils/dong_bo.dart';
import '../../core/utils/quyen_anh.dart';
import '../../core/widgets/thong_bao.dart';
import '../../data/services/feedback_service.dart';

const _navy = Color(0xFF14365C);

/// Một bài cụ thể để khiếu nại: loại (khớp MucKhieuNai bên máy chủ) và mã bài.
///
/// Trước đây nhân viên khiếu nại ở mục Góp ý bằng lời ("bài tiếp khách tối
/// 13/11 bị từ chối…"), Nhân sự phải tự lọc trang Thực chiến theo người, theo
/// ngày mới ra đúng bài để duyệt lại. Nay khiếu nại gửi thẳng từ hộp chi tiết
/// bài, kèm mã bài; trang Góp ý trên web hiện luôn bài đó với nút Duyệt lại.
class BaiKhieuNai {
  static const thucChien = 'THUC_CHIEN';
  static const baiDang = 'BAI_DANG';
  static const daoTao1Kem1 = 'DAO_TAO_1_1';

  /// Buổi đào tạo nhóm (điểm danh QR). Ai cũng khiếu nại được — thường vì
  /// không có tên trong danh sách điểm danh.
  static const daoTaoNhom = 'DAO_TAO_NHOM';
  static const chotCan = 'CHOT_CAN';
  static const chamCong = 'CHAM_CONG';

  final String loai;
  final int id;

  /// Dòng mô tả bài ở đầu form, ví dụ "Báo cáo thực chiến · 13/11/2026 21:10".
  final String moTa;

  const BaiKhieuNai(this.loai, this.id, [this.moTa = '']);

  /// Lấy mã bài từ bản ghi lịch sử; bản ghi không có mã (chưa gửi xong) thì null.
  static BaiKhieuNai? cua(String loai, Map<String, dynamic> item) {
    final id = item['id'];
    return id is num ? BaiKhieuNai(loai, id.toInt()) : null;
  }

  BaiKhieuNai voiMoTa(String moTa) => BaiKhieuNai(loai, id, moTa);
}

/// Nút "Khiếu nại" đặt cạnh nút Đóng trong hộp chi tiết bài.
Widget nutKhieuNai(BaiKhieuNai bai) => TextButton.icon(
      onPressed: () {
        Get.back(); // đóng hộp chi tiết rồi mở form
        moKhieuNai(bai);
      },
      icon: const Icon(Icons.feedback_outlined, size: 18, color: _navy),
      label: const Text('Khiếu nại', style: TextStyle(color: _navy)),
    );

/// Nút khiếu nại rộng hết màn, đặt trong màn chi tiết buổi đào tạo đã kết thúc.
Widget nutKhieuNaiBuoiDaoTao({required int buoiId, required String tenBuoi, required DateTime luc}) {
  String hai(int n) => n.toString().padLeft(2, '0');
  final l = luc.toLocal();
  final moTa = 'Buổi đào tạo: $tenBuoi · ${hai(l.day)}/${hai(l.month)}/${l.year} ${hai(l.hour)}:${hai(l.minute)}';
  return SizedBox(
    width: double.infinity,
    child: OutlinedButton.icon(
      onPressed: () => moKhieuNai(BaiKhieuNai(BaiKhieuNai.daoTaoNhom, buoiId, moTa)),
      icon: const Icon(Icons.feedback_outlined, size: 18, color: _navy),
      label: const Text('Chưa được điểm danh / tính điểm? Khiếu nại buổi này',
          textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: _navy, fontWeight: FontWeight.w600)),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        side: const BorderSide(color: Color(0xFFCBD5E1)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}

/// Mở form khiếu nại cho một bài: lời nhắn + ảnh bổ sung (ảnh Timemark, ảnh
/// nhóm Zalo…). Gửi xong vào mục Góp ý → Lịch sử để xem Nhân sự trả lời.
Future<void> moKhieuNai(BaiKhieuNai bai) {
  return Get.bottomSheet(
    _FormKhieuNai(bai),
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
  );
}

class _FormKhieuNai extends StatefulWidget {
  final BaiKhieuNai bai;
  const _FormKhieuNai(this.bai);

  @override
  State<_FormKhieuNai> createState() => _FormKhieuNaiState();
}

class _FormKhieuNaiState extends State<_FormKhieuNai> {
  final _noiDung = TextEditingController();
  final List<File> _anh = [];
  final _picker = ImagePicker();
  bool _dangGui = false;

  // Như màn Góp ý: thu nhỏ lúc chọn, ảnh chụp màn hình vẫn đọc rõ chữ ở 1600 px
  static const double _canhToiDa = 1600;
  static const int _chatLuong = 80;

  int get _conChonDuoc => FeedbackService.toiDaAnh - _anh.length;

  @override
  void dispose() {
    _noiDung.dispose();
    super.dispose();
  }

  Future<void> _chonTuThuVien() async {
    if (_conChonDuoc <= 0) return;
    try {
      final List<XFile> chon = _conChonDuoc >= 2
          ? await _picker.pickMultiImage(
              maxWidth: _canhToiDa, maxHeight: _canhToiDa, imageQuality: _chatLuong, limit: _conChonDuoc)
          : [
              if (await _picker.pickImage(
                      source: ImageSource.gallery,
                      maxWidth: _canhToiDa, maxHeight: _canhToiDa, imageQuality: _chatLuong)
                  case final XFile x)
                x
            ];
      if (chon.isEmpty || !mounted) return;
      setState(() => _anh.addAll(chon.take(_conChonDuoc).map((x) => File(x.path))));
    } catch (e) {
      if (await xuLyLoiQuyenAnh(e)) return;
      baoLoi(e, viec: 'chọn ảnh');
    }
  }

  Future<void> _chupAnh() async {
    if (_conChonDuoc <= 0) return;
    try {
      final x = await _picker.pickImage(
          source: ImageSource.camera, maxWidth: _canhToiDa, maxHeight: _canhToiDa, imageQuality: _chatLuong);
      if (x != null && mounted) setState(() => _anh.add(File(x.path)));
    } catch (e) {
      if (await xuLyLoiQuyenAnh(e)) return;
      baoLoi(e, viec: 'chụp ảnh');
    }
  }

  Future<void> _gui() async {
    if (_dangGui) return;
    final chu = _noiDung.text.trim();
    if (chu.isEmpty && _anh.isEmpty) {
      snack('Chưa có nội dung', 'Ghi vài chữ cần Nhân sự xem lại, hoặc đính kèm ảnh.',
          backgroundColor: Colors.orange.shade800, colorText: Colors.white);
      return;
    }
    setState(() => _dangGui = true);
    try {
      final kq = await FeedbackService().submitFeedback({
        if (chu.isNotEmpty) 'content': chu,
        'category': 'Khiếu nại điểm KPI',
        'rating': 5,
        'mucLoai': widget.bai.loai,
        'mucId': widget.bai.id,
      }, anh: List.of(_anh));
      if (kq['status'] != 'SUCCESS') {
        throw kq['message']?.toString() ?? 'Máy chủ không nhận khiếu nại.';
      }
      DongBo.bao(DongBo.phanHoi); // mục Góp ý → Lịch sử tự tải lại
      if (mounted) Navigator.of(context).pop();
      snack('Đã gửi khiếu nại',
          'Nhân sự sẽ xem lại đúng bài này. Câu trả lời hiện trong mục Góp ý → Lịch sử.',
          backgroundColor: Colors.green, colorText: Colors.white, duration: const Duration(seconds: 4));
    } catch (e) {
      baoLoi(e);
    } finally {
      if (mounted) setState(() => _dangGui = false);
    }
  }

  Widget _oAnh(int i) => Stack(
        clipBehavior: Clip.none,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.file(_anh[i], width: 68, height: 68, fit: BoxFit.cover),
          ),
          Positioned(
            top: -6, right: -6,
            child: GestureDetector(
              onTap: _dangGui ? null : () => setState(() => _anh.removeAt(i)),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(color: Colors.black87, shape: BoxShape.circle),
                child: const Icon(Icons.close, size: 13, color: Colors.white),
              ),
            ),
          ),
        ],
      );

  Widget _nutThem(IconData icon, String chu, VoidCallback onTap) => InkWell(
        onTap: _dangGui ? null : onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 68, height: 68,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: _navy, size: 20),
              const SizedBox(height: 3),
              Text(chu, style: const TextStyle(fontSize: 11, color: _navy)),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final bai = widget.bai;
    return Padding(
      // Đẩy form lên trên bàn phím
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('Khiếu nại bài này',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: _navy)),
                  ),
                  IconButton(
                    onPressed: _dangGui ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                    tooltip: 'Đóng',
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Text(bai.moTa.isEmpty ? 'Bài #${bai.id}' : bai.moTa,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1E293B))),
              ),
              const SizedBox(height: 6),
              const Text(
                'Khiếu nại gắn với đúng bài này, Nhân sự mở ra là thấy bài để duyệt lại.',
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.35),
              ),
              const SizedBox(height: 12),
              const Text('Cần Nhân sự xem lại gì?',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
              const SizedBox(height: 6),
              TextField(
                controller: _noiDung,
                enabled: !_dangGui,
                minLines: 3,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: switch (bai.loai) {
                    BaiKhieuNai.daoTaoNhom => 'Ví dụ: em có mặt buổi này nhưng quét mã không được, ảnh em ngồi học bên dưới',
                    BaiKhieuNai.chamCong => 'Ví dụ: em tới lúc 08:44 nhưng app ghi 08:46; hay em chấm công ra lúc 18:05 mà không thấy lượt ra; ảnh bên dưới',
                    BaiKhieuNai.baiDang => 'Ví dụ: link bài đúng là link dưới đây, bài vẫn đang hiện công khai',
                    _ => 'Ví dụ: hệ thống không lưu ảnh, em gửi lại ảnh tiếp khách đã đăng trên nhóm hoạt động',
                  },
                  hintMaxLines: 3,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Text('Ảnh bổ sung (tối đa ${FeedbackService.toiDaAnh})',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < _anh.length; i++) _oAnh(i),
                  if (_conChonDuoc > 0) ...[
                    _nutThem(Icons.photo_library_outlined, 'Thư viện', _chonTuThuVien),
                    _nutThem(Icons.photo_camera_outlined, 'Chụp', _chupAnh),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 46,
                child: ElevatedButton(
                  onPressed: _dangGui ? null : _gui,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _navy,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: _navy.withValues(alpha: 0.6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: _dangGui
                      ? const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(width: 18, height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white)),
                            SizedBox(width: 10),
                            Text('Đang gửi…', style: TextStyle(color: Colors.white)),
                          ],
                        )
                      : const Text('Gửi khiếu nại', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
