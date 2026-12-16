import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../../home/controllers/kpi_controller.dart';
import '../../auth/controllers/auth_controller.dart';
import '../controllers/thuc_chien_controller.dart';
import '../../../shared/widgets/history_date_list_view.dart';
import '../../../shared/widgets/the_lich_su.dart';
import '../../../shared/widgets/khieu_nai_bai.dart';
import '../../../data/services/lich_su_thang.dart';
import '../../../core/widgets/thong_bao.dart';
import '../../../core/utils/quyen_anh.dart';
import '../../../core/utils/dong_bo.dart';

class ThucChienView extends StatefulWidget {
  const ThucChienView({super.key});

  @override
  State<ThucChienView> createState() => _ThucChienViewState();
}

class _ThucChienViewState extends State<ThucChienView> {
  final KpiController kpiController = Get.put(KpiController());
  final AuthController authController = Get.find<AuthController>();
  final ThucChienController controller = Get.put(ThucChienController());
  final ImagePicker _picker = ImagePicker();
  
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _contentController = TextEditingController();

  /// MEETING = trực tiếp gặp khách (+10đ) · SUPPORT = hỗ trợ khách (+5đ)
  String _loaiThucChien = 'MEETING';

  File? _selectedImage;

  @override
  void dispose() {
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    // Nếu chạy trên Desktop, chọn thẳng từ thư viện tệp
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      await _executePick(ImageSource.gallery);
      return;
    }

    Get.bottomSheet(
      Container(
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          color: Color(0xFF0F172A),
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "Chọn ảnh xác thực thực địa",
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded, color: Color(0xFFD4AF37)),
              title: const Text("Chụp ảnh từ Camera", style: TextStyle(color: Colors.white)),
              onTap: () {
                Get.back();
                _executePick(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: Color(0xFFD4AF37)),
              title: const Text("Chọn từ Thư viện ảnh (ảnh Timemark)", style: TextStyle(color: Colors.white)),
              onTap: () {
                Get.back();
                _executePick(ImageSource.gallery);
              },
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Future<void> _executePick(ImageSource source) async {
    try {
      final XFile? image = await _picker.pickImage(source: source, imageQuality: 85);
      if (image != null) {
        // Ảnh lấy từ thư viện là ảnh đã chụp bằng Timemark (có sẵn giờ, địa
        // điểm) — giữ nguyên, không đóng dấu chồng lên. Chỉ ảnh chụp thẳng
        // trong app mới cần đóng dấu.
        if (source == ImageSource.gallery) {
          setState(() => _selectedImage = File(image.path));
          return;
        }

        // Lấy GPS & địa chỉ TRƯỚC khi vẽ watermark
        await controller.getCurrentLocationAndAddress();

        // Vẽ watermark timestamp + địa chỉ lên ảnh
        final watermarkedFile = await _addWatermark(File(image.path));

        setState(() {
          _selectedImage = watermarkedFile;
        });

        snack(
          "Ảnh đã ghi nhận",
          "Đã gắn thời gian & địa điểm vào ảnh.",
          backgroundColor: Colors.green,
          colorText: Colors.white,
          duration: const Duration(seconds: 2),
        );
      }
    } catch (e) {
      if (await xuLyLoiQuyenAnh(e)) return;
      baoLoi(e, viec: 'chụp ảnh');
    }
  }

  /// Vẽ watermark mô phỏng Timemark
  Future<File> _addWatermark(File originalFile) async {
    try {
      final bytes = await originalFile.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final originalImage = frame.image;

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      // Tối ưu dung lượng: Giảm độ phân giải ảnh xuống tối đa 1200px chiều rộng
      double scale = 1.0;
      if (originalImage.width > 1200) {
        scale = 1200 / originalImage.width;
        canvas.scale(scale, scale);
      }

      canvas.drawImage(originalImage, Offset.zero, Paint());

      final now = DateTime.now();
      final hourStr = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      final dateStr = '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}';
      
      final List<String> weekdays = ['Chủ Nhật', 'Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy'];
      final weekdayStr = weekdays[now.weekday == 7 ? 0 : now.weekday];
      
      final address = controller.currentAddress.value.isNotEmpty ? controller.currentAddress.value : 'Đang xác định vị trí...';
      
      final user = authController.currentUser;
      final name = user['fullName'] ?? 'Không rõ';
      final dept = user['departmentName'] ?? 'Không rõ';

      // ── Cỡ chữ tính theo BỀ RỘNG ẢNH, không ghi cứng ────────────────────
      //
      // Khung vẽ đã bị thu nhỏ ở trên (canvas.scale) để ảnh ra 1200px, nên mọi
      // thứ vẽ sau đó — kể cả chữ — bị co theo đúng tỷ lệ đó. Ghi cứng cỡ 22 thì
      // trên ảnh 4000px chữ chỉ còn khoảng 6px, mà máy chụp càng nét chữ càng
      // bé: mỗi điện thoại ra một cỡ khác nhau.
      //
      // Lấy cỡ chữ theo phần trăm kích thước ảnh thì phần co lại triệt tiêu
      // đúng bằng phần phóng to, chữ hiện ra bằng nhau trên mọi máy. Các con số
      // dưới đây cho chữ to gấp khoảng ba lần trước.
      //
      // Mốc là CẠNH NGẮN chứ không phải bề rộng: ảnh chụp ngang có bề rộng lớn
      // hơn nhiều so với chiều cao, lấy theo bề rộng thì khối chữ chiếm tới bảy
      // phần mười khung hình. Theo cạnh ngắn thì ảnh dọc hay ngang đều cân.
      final double w = originalImage.width.toDouble();
      final double h = originalImage.height.toDouble();
      final double canhNgan = w < h ? w : h;
      double cx(double phanTram) => canhNgan * phanTram; // cỡ chữ
      final double le = cx(0.022);                       // lề trái/phải
      final double cach = cx(0.016);                     // khoảng cách giữa các khối

      final bongDam = [Shadow(color: Colors.black, blurRadius: cx(0.006))];

      // 1. LOGO TRÍ LONG LAND
      final logoPainter = TextPainter(
        text: TextSpan(
          text: 'TRÍ LONG LAND\n',
          style: TextStyle(
              color: const Color(0xFFD4AF37),
              fontSize: cx(0.030),
              fontWeight: FontWeight.bold,
              shadows: bongDam),
          children: [
            TextSpan(
                text: 'KIẾN TẠO SỰ BỀN VỮNG',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: cx(0.015),
                    letterSpacing: cx(0.0012),
                    shadows: bongDam)),
          ],
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      // 2. GIỜ | NGÀY — thông tin quan trọng nhất nên để to nhất
      final timePainter = TextPainter(
        text: TextSpan(
          children: [
            TextSpan(text: '$hourStr ', style: TextStyle(color: Colors.white, fontSize: cx(0.052), fontWeight: FontWeight.bold)),
            TextSpan(text: '| ', style: TextStyle(color: const Color(0xFFD4AF37), fontSize: cx(0.042), fontWeight: FontWeight.w300)),
            TextSpan(text: '$dateStr\n', style: TextStyle(color: Colors.white, fontSize: cx(0.021))),
            TextSpan(text: '         $weekdayStr', style: TextStyle(color: Colors.white, fontSize: cx(0.020))),
          ],
          style: TextStyle(shadows: bongDam, height: 1.15),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      // 3. ĐỊA CHỈ
      final addressPainter = TextPainter(
        text: TextSpan(
          text: address,
          style: TextStyle(color: Colors.white, fontSize: cx(0.022), height: 1.3, shadows: bongDam),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 3,
      )..layout(maxWidth: w - le * 2);

      // 4. KHỐI THÔNG TIN NHÂN SỰ
      final infoPainter = TextPainter(
        text: TextSpan(
          text: 'Công ty: Trí Long Land\nHọ tên: $name\nPhòng: $dept',
          style: TextStyle(color: Colors.white, fontSize: cx(0.020), height: 1.6, shadows: bongDam),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      // Đo xong mới biết khối chữ cao bao nhiêu rồi mới neo từ đáy ảnh lên.
      // Trước đây neo bằng một con số cố định (450px) nên chữ to lên là tràn
      // khỏi ảnh hoặc thừa một mảng trống.
      final double demTrong = cx(0.020); // đệm trong khối thông tin
      final double tongCao = logoPainter.height + cach
          + timePainter.height + cach
          + addressPainter.height + cach
          + infoPainter.height + demTrong * 2;

      double startY = originalImage.height - tongCao - le;
      if (startY < le) startY = le;
      final double startX = le;

      logoPainter.paint(canvas, Offset(startX, startY));
      startY += logoPainter.height + cach;

      timePainter.paint(canvas, Offset(startX, startY));
      startY += timePainter.height + cach;

      addressPainter.paint(canvas, Offset(startX, startY));
      startY += addressPainter.height + cach;

      final boxPaint = Paint()..color = Colors.white.withOpacity(0.25);
      final boxRect = RRect.fromLTRBR(
        startX, startY,
        startX + infoPainter.width + demTrong * 2,
        startY + infoPainter.height + demTrong,
        Radius.circular(cx(0.012)),
      );
      canvas.drawRRect(boxRect, boxPaint);
      infoPainter.paint(canvas, Offset(startX + demTrong, startY + demTrong / 2));

      // 5. TIMEMARK (góc dưới bên phải)
      final tmPainter = TextPainter(
        text: TextSpan(
          text: 'Timemark\n',
          style: TextStyle(
              color: const Color(0xFFD4AF37),
              fontSize: cx(0.020),
              fontWeight: FontWeight.bold,
              shadows: bongDam),
          children: [
            TextSpan(
                text: '100% Chân thực',
                style: TextStyle(color: Colors.white, fontSize: cx(0.015), shadows: bongDam)),
          ],
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.right,
      )..layout();
      tmPainter.paint(canvas,
          Offset(w - tmPainter.width - le, originalImage.height - tmPainter.height - le));

      final picture = recorder.endRecording();
      final img = await picture.toImage((originalImage.width * scale).toInt(), (originalImage.height * scale).toInt());
      final pngBytes = await img.toByteData(format: ui.ImageByteFormat.png);

      final dir = await getTemporaryDirectory();
      final outFile = File('${dir.path}/wm_${DateTime.now().millisecondsSinceEpoch}.png');
      await outFile.writeAsBytes(pngBytes!.buffer.asUint8List());
      return outFile;
    } catch (e) {
      print('[ThucChien] Lỗi watermark: $e');
      return originalFile;
    }
  }


  void _submitMeeting() {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedImage == null) {
      snack("Lỗi", "Vui lòng chụp ảnh gặp mặt khách hàng tại thực địa!");
      return;
    }

    // Nút Gửi quay vòng tới khi báo cáo tới máy chủ (hoặc được cất nháp khi
    // mạng hỏng hẳn); form chỉ xóa lúc đó — không còn cảnh form xóa ngay rồi
    // báo cáo lặng lẽ hỏng phía sau.
    controller.guiBaoCao(
      battleType: _loaiThucChien,
      content: _contentController.text,
      imagePath: _selectedImage!.path,
      onXong: () {
        if (!mounted) return;
        setState(() {
          _contentController.clear();
          _selectedImage = null;
          _loaiThucChien = 'MEETING';
        });
      },
    );
  }

  /// Chọn loại thực chiến — quyết định số điểm khi Admin duyệt.
  Widget _chonLoaiThucChien() {
    Widget o(String ma, String ten, String diem, IconData bt) {
      final chon = _loaiThucChien == ma;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _loaiThucChien = ma),
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
            decoration: BoxDecoration(
              color: chon ? const Color(0xFF0F2C59).withOpacity(0.06) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: chon ? const Color(0xFF0F2C59) : const Color(0xFFE2E8F0),
                width: chon ? 1.6 : 1,
              ),
            ),
            child: Column(
              children: [
                Icon(bt, size: 22, color: chon ? const Color(0xFF0F2C59) : const Color(0xFF94A3B8)),
                const SizedBox(height: 6),
                Text(ten,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: chon ? FontWeight.w800 : FontWeight.w600,
                      color: chon ? const Color(0xFF0F2C59) : const Color(0xFF64748B),
                    )),
                const SizedBox(height: 2),
                Text(diem,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: chon ? const Color(0xFFB8860B) : const Color(0xFF94A3B8),
                    )),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('LOẠI THỰC CHIẾN',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1B3B6F))),
        const SizedBox(height: 8),
        Row(
          children: [
            o('MEETING', 'Gặp khách', '+10đ', Icons.handshake_outlined),
            const SizedBox(width: 10),
            o('SUPPORT', 'Hỗ trợ khách', '+5đ', Icons.support_agent_outlined),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Container(
            color: Colors.white,
            child: const TabBar(
              indicatorColor: Color(0xFF0F2C59),
              labelColor: Color(0xFF0F2C59),
              unselectedLabelColor: Colors.grey,
              labelStyle: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              indicatorSize: TabBarIndicatorSize.tab,
              tabs: [
                Tab(
                  icon: Icon(Icons.groups_rounded),
                  text: "THỰC CHIẾN",
                ),
                Tab(
                  icon: Icon(Icons.history_rounded),
                  text: "LỊCH SỬ GỬI",
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildSubmitTab(),
                _buildHistoryTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Hỏi lại trước khi xóa — xóa rồi là mất cả ảnh lẫn nội dung, không lấy lại được.
  Future<void> _xacNhanXoa(int id, String tenBaoCao) async {
    final dongY = await Get.dialog<bool>(AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Xóa báo cáo này?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      content: Text(
        'Báo cáo "$tenBaoCao" đang chờ duyệt nên chưa được cộng điểm. '
        'Xóa xong không khôi phục được; nếu cần thì gửi lại báo cáo mới.',
        style: const TextStyle(fontSize: 13.5, height: 1.4),
      ),
      actions: [
        TextButton(onPressed: () => Get.back(result: false), child: const Text('Không')),
        TextButton(
          onPressed: () => Get.back(result: true),
          child: const Text('Xóa', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
        ),
      ],
    ));
    if (dongY != true) return;

    final loi = await controller.xoaBaoCao(id);
    if (loi == null) {
      snack('Đã xóa báo cáo', 'Báo cáo thực chiến đã được xóa.',
          backgroundColor: Colors.green, colorText: Colors.white);
    } else {
      snack('Không xóa được', loi, backgroundColor: Colors.redAccent, colorText: Colors.white);
    }
  }

  Widget _buildHistoryTab() {
    return HistoryDateListView(
      onFetchHistory: (date) => controller.fetchHistory(date),
      locTuChoi: true,
      onFetchMonth: (month) => taiLichSuThang('/field-battle/my-battles', month),
      thoiDiemCua: (item) => item['submittedAt']?.toString(),
      emptyMessageThang: 'Không có báo cáo thực chiến nào trong tháng này.',
      loaiDongBo: DongBo.thucChien,
      emptyMessage: 'Không có báo cáo thực chiến nào trong ngày này.',
      itemBuilder: (item, index) {
        final loai = item['battleType'] == 'SUPPORT' ? 'Hỗ trợ khách' : 'Gặp khách';
        final khach = (item['customerName'] ?? '').toString().trim();
        final status = (item['status'] ?? 'PENDING').toString();
        return TheLichSu(
          anh: item['photoUrl']?.toString(),
          bieuTuong: Icons.groups_rounded,
          tieuDe: khach.isEmpty ? loai : '$loai · $khach',
          phu: (item['project'] ?? '').toString(),
          noiDung: item['content']?.toString(),
          submittedAt: item['submittedAt'],
          trangThai: status,
          lyDoTuChoi: lyDoTuChoiCua(item),
          // Chỉ báo cáo còn chờ duyệt mới tự xóa được (chưa cộng điểm)
          onXoa: status == 'PENDING' && item['id'] is int
              ? () => _xacNhanXoa(item['id'] as int, khach.isEmpty ? loai.toLowerCase() : '$loai · $khach')
              : null,
          onTap: () => xemChiTietLichSu(
            tieuDe: 'Báo cáo thực chiến',
            khieuNai: BaiKhieuNai.cua(BaiKhieuNai.thucChien, item),
            lyDoTuChoi: lyDoTuChoiCua(item),
            submittedAt: item['submittedAt'],
            trangThai: status,
            nhomDiem: 'Thực chiến',
            thongTin: [
              MapEntry('Loại', loai),
              MapEntry('Khách hàng', khach),
              MapEntry('SĐT khách', (item['customerPhone'] ?? '').toString()),
              MapEntry('Dự án', (item['project'] ?? '').toString()),
              MapEntry('Địa điểm', (item['location'] ?? '').toString()),
            ],
            noiDung: item['content']?.toString(),
            anh: item['photoUrl']?.toString(),
          ),
        );
      },
    );
  }

  Widget _buildSubmitTab() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Obx(() {
            final n = controller.soDangGuiNgam.value;
            if (n == 0) return const SizedBox.shrink();
            return Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF0F7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFB9C8DB)),
              ),
              child: Row(
                children: [
                  const SizedBox(
                    width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF14365C)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Đang gửi $n báo cáo… Mạng yếu có thể mất 1–2 phút, '
                      'đừng tắt app. Gửi xong sẽ có thông báo.',
                      style: const TextStyle(fontSize: 13, color: Color(0xFF14365C)),
                    ),
                  ),
                ],
              ),
            );
          }),
          Obx(() {
            if (controller.offlineDrafts.isNotEmpty) {
              return Container(
                margin: const EdgeInsets.only(bottom: 20),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.wifi_off_rounded, color: Colors.orange.shade800),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Đang lưu ngoại tuyến (${controller.offlineDrafts.length} cuộc gặp)",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.orange.shade900,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            controller.isSyncing.value
                                ? "Đang tự động đồng bộ lên server..."
                                : "Hệ thống sẽ tự động đồng bộ khi phát hiện mạng ổn định.",
                            style: TextStyle(
                              color: Colors.orange.shade800,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (controller.isSyncing.value)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.orange),
                        ),
                      )
                    else
                      // Lối thoát khi một bản nháp không thể gửi được nữa: không
                      // có nút này thì dải cảnh báo nằm lại mãi, người dùng tưởng
                      // app đang hỏng dù mọi thứ khác vẫn bình thường.
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: controller.autoSyncDrafts,
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              minimumSize: const Size(0, 32),
                            ),
                            child: Text('Gửi lại',
                                style: TextStyle(fontSize: 12, color: Colors.orange.shade900)),
                          ),
                          TextButton(
                            onPressed: () => Get.defaultDialog(
                              title: 'Bỏ báo cáo đang chờ?',
                              middleText:
                                  'Xoá ${controller.offlineDrafts.length} báo cáo chưa gửi được. '
                                  'Nội dung sẽ mất, bạn phải nhập lại nếu vẫn cần gửi.',
                              textConfirm: 'Xoá',
                              textCancel: 'Giữ lại',
                              confirmTextColor: Colors.white,
                              buttonColor: Colors.red.shade700,
                              onConfirm: () {
                                Get.back();
                                controller.xoaTatCaNhap();
                              },
                            ),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              minimumSize: const Size(0, 32),
                            ),
                            child: const Text('Bỏ',
                                style: TextStyle(fontSize: 12, color: Colors.redAccent)),
                          ),
                        ],
                      ),
                  ],
                ),
              );
            }
            return const SizedBox.shrink();
          }),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0F2C59).withOpacity(0.03),
                  blurRadius: 15,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Ghi nhận thực chiến",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F2C59)),
                  ),
                  const Divider(height: 24),

                  _chonLoaiThucChien(),
                  const SizedBox(height: 20),

                  // Nội dung trao đổi
                  const Text("NỘI DUNG TRAO ĐỔI", style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1B3B6F))),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _contentController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: "Nội dung nhu cầu khách hàng, thời gian hẹn tiếp theo...",
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.all(12),
                    ),
                    validator: (v) => v == null || v.isEmpty ? "Vui lòng ghi nhận nội dung trao đổi" : null,
                  ),
                  const SizedBox(height: 20),

                  // Đính kèm ảnh thực tế
                  const Text("ẢNH CHỤP GẶP MẶT TẠI THỰC ĐỊA", style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1B3B6F))),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: _pickPhoto,
                    child: Container(
                      height: 180,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFD4AF37).withOpacity(0.5), width: 1.5, style: BorderStyle.solid),
                      ),
                      child: _selectedImage == null
                          ? Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.camera_alt_outlined, size: 48, color: const Color(0xFFD4AF37).withOpacity(0.7)),
                                const SizedBox(height: 8),
                                const Text("Chạm chụp ảnh check-in thực tế", style: TextStyle(fontSize: 13, color: Colors.grey, fontWeight: FontWeight.w600)),
                                const Text("(Yêu cầu xuất hiện cả Sale và khách)", style: TextStyle(fontSize: 11, color: Colors.grey)),
                              ],
                            )
                          : Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: Image.file(_selectedImage!, fit: BoxFit.cover),
                                    ),
                                  ],
                                ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Nút submit — quay vòng và khóa suốt lúc gửi (lấy vị trí, tải
                  // ảnh, gửi báo cáo) để không ra báo cáo trùng, ảnh trùng
                  Obx(() {
                    final dangGui = controller.dangGui.value;
                    final buoc = controller.trangThaiGui.value;
                    return ElevatedButton.icon(
                      onPressed: dangGui ? null : _submitMeeting,
                      icon: dangGui
                          ? const SizedBox(
                              width: 18, height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.check_circle_outline, color: Colors.white),
                      label: Text(
                        dangGui ? (buoc.isNotEmpty ? buoc : "ĐANG GỬI...") : "GỬI BÁO CÁO GẶP MẶT",
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F2C59),
                        disabledBackgroundColor: const Color(0xFF0F2C59).withValues(alpha: 0.6),
                        minimumSize: const Size(double.infinity, 50),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    );
                  }),
                  Obx(() => controller.dangGui.value
                      ? const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'Mạng yếu có thể mất 1–2 phút. Cứ để app chạy, đừng tắt app hay bấm gửi lại.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: Colors.black54),
                          ),
                        )
                      : const SizedBox.shrink()),
                ],
              ),
            ),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }
}
