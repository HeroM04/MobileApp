// Chụp hộp chi tiết bài thực chiến bị từ chối có nút "Khiếu nại", và form khiếu
// nại mở ra từ đó — khổ điện thoại 390 dp, dữ liệu mẫu, không gọi mạng.
//
//   flutter test test_thu_cong/khieu_nai_bai_anh_test.dart --update-goldens
//
// Ảnh ra ở test_thu_cong/anh/khieu_nai_*.png. Không chạy trong `flutter test` mặc định.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:kpi_mobile/core/theme/giao_dien.dart';
import 'package:kpi_mobile/shared/widgets/khieu_nai_bai.dart';
import 'package:kpi_mobile/shared/widgets/the_lich_su.dart';

Future<void> _napPhong() async {
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? File(Platform.resolvedExecutable).parent.parent.parent.parent.path;
  final thuMuc = '$sdk/bin/cache/artifacts/material_fonts';
  Future<ByteData> doc(String ten) async => ByteData.view((await File('$thuMuc/$ten').readAsBytes()).buffer);
  for (final ho in ['Roboto', 'Montserrat', 'Poppins']) {
    final p = FontLoader(ho);
    for (final f in ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf', 'roboto-black.ttf']) {
      p.addFont(doc(f));
    }
    await p.load();
  }
  final icons = FontLoader('MaterialIcons')..addFont(doc('materialicons-regular.otf'));
  await icons.load();
}

void main() {
  setUpAll(_napPhong);
  tearDown(Get.reset);

  testWidgets('khiếu nại từ hộp chi tiết bài', (tester) async {
    tester.view.physicalSize = const Size(390 * 2, 760 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(GetMaterialApp(
      debugShowCheckedModeBanner: false,
      theme: kieuChuApp(),
      builder: (context, child) => gioiHanCoChu(context, child!),
      home: Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => xemChiTietLichSu(
              tieuDe: 'Báo cáo thực chiến',
              submittedAt: '2026-11-13T21:10:09+07:00',
              trangThai: 'REJECTED',
              nhomDiem: 'Thực chiến',
              lyDoTuChoi: 'k thấy ảnh check in',
              thongTin: const [MapEntry('Loại', 'Gặp khách'), MapEntry('Dự án', 'Le Parc')],
              noiDung: 'Khách ở bên Văn Khê, tìm hiểu chuyển đổi ở, căn 2 ngủ, thấy diện tích le parc lớn đang đuối tài chính.',
              khieuNai: const BaiKhieuNai(BaiKhieuNai.thucChien, 403),
            ),
            child: const Text('mở'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('mở'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await expectLater(find.byType(GetMaterialApp), matchesGoldenFile('anh/khieu_nai_1_hop_chi_tiet.png'));

    await tester.tap(find.text('Khiếu nại'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.enterText(find.byType(TextField), 'Hệ thống không lưu ảnh, em gửi lại ảnh tiếp khách đã đăng trên nhóm hoạt động.');
    await tester.pump(const Duration(milliseconds: 200));
    await expectLater(find.byType(GetMaterialApp), matchesGoldenFile('anh/khieu_nai_2_form.png'));
  });

  testWidgets('nút khiếu nại buổi đào tạo nhóm và form mở ra từ đó', (tester) async {
    tester.view.physicalSize = const Size(390 * 2, 760 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(GetMaterialApp(
      debugShowCheckedModeBanner: false,
      theme: kieuChuApp(),
      builder: (context, child) => gioiHanCoChu(context, child!),
      home: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            const SizedBox(height: 60),
            nutKhieuNaiBuoiDaoTao(buoiId: 55, tenBuoi: 'Kỹ năng chốt khách Le Parc', luc: DateTime(2026, 11, 6, 9, 0)),
          ]),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(find.byType(GetMaterialApp), matchesGoldenFile('anh/khieu_nai_3_nut_buoi_dao_tao.png'));

    await tester.tap(find.textContaining('Khiếu nại buổi này'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await expectLater(find.byType(GetMaterialApp), matchesGoldenFile('anh/khieu_nai_4_form_buoi_dao_tao.png'));
  });

  testWidgets('khiếu nại lượt chấm công đã duyệt (không bị từ chối)', (tester) async {
    tester.view.physicalSize = const Size(390 * 2, 760 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(GetMaterialApp(
      debugShowCheckedModeBanner: false,
      theme: kieuChuApp(),
      builder: (context, child) => gioiHanCoChu(context, child!),
      home: Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => xemLuotChamCong(
              tieuDe: 'Chấm công vào',
              thongTin: const [
                MapEntry('Lúc', '16/12/2026 11:10'),
                MapEntry('Trạng thái', 'Đã duyệt'),
                MapEntry('Hình thức', 'Tại văn phòng'),
                MapEntry('Địa điểm', '55 Tố Hữu, P. Đại Mỗ, Thành Phố Hà Nội'),
                MapEntry('Ghi chú', ''),
              ],
              khieuNai: const BaiKhieuNai(BaiKhieuNai.chamCong, 7466),
            ),
            child: const Text('mở'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('mở'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await expectLater(find.byType(GetMaterialApp), matchesGoldenFile('anh/khieu_nai_5_cham_cong.png'));

    await tester.tap(find.text('Khiếu nại'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await expectLater(find.byType(GetMaterialApp), matchesGoldenFile('anh/khieu_nai_6_form_cham_cong.png'));
  });
}
