import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:kpi_mobile/shared/widgets/khieu_nai_bai.dart';
import 'package:kpi_mobile/shared/widgets/the_lich_su.dart';

/// Khiếu nại gửi thẳng từ hộp chi tiết một bài, kèm mã bài, để Nhân sự mở ra
/// là thấy đúng bài mà duyệt lại.
void main() {
  tearDown(Get.reset);

  group('BaiKhieuNai.cua', () {
    test('lấy mã bài từ bản ghi lịch sử', () {
      final b = BaiKhieuNai.cua(BaiKhieuNai.thucChien, {'id': 403, 'status': 'REJECTED'});
      expect(b?.loai, 'THUC_CHIEN');
      expect(b?.id, 403);
    });

    test('bản ghi chưa có mã (chưa gửi xong) thì không có nút khiếu nại', () {
      expect(BaiKhieuNai.cua(BaiKhieuNai.baiDang, {'status': 'PENDING'}), isNull);
      expect(BaiKhieuNai.cua(BaiKhieuNai.baiDang, {'id': 'abc'}), isNull);
    });
  });

  Future<void> moHop(WidgetTester tester, {BaiKhieuNai? khieuNai}) async {
    await tester.pumpWidget(GetMaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (_) => TextButton(
            onPressed: () => xemChiTietLichSu(
              tieuDe: 'Báo cáo thực chiến',
              submittedAt: '2026-11-13T21:10:09+07:00',
              trangThai: 'REJECTED',
              nhomDiem: 'Thực chiến',
              lyDoTuChoi: 'k thấy ảnh check in',
              noiDung: 'Khách ở bên Văn Khê',
              khieuNai: khieuNai,
            ),
            child: const Text('mở'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
  }

  testWidgets('hộp chi tiết bài có nút Khiếu nại, bấm vào mở form ghi đúng bài', (tester) async {
    await moHop(tester, khieuNai: const BaiKhieuNai(BaiKhieuNai.thucChien, 403));
    expect(find.text('Khiếu nại'), findsOneWidget);

    await tester.tap(find.text('Khiếu nại'));
    await tester.pumpAndSettle();

    expect(find.text('Khiếu nại bài này'), findsOneWidget);
    expect(find.textContaining('Báo cáo thực chiến · nộp'), findsOneWidget);
    // Hộp chi tiết đã đóng, chỉ còn form
    expect(find.text('Đóng'), findsNothing);
  });

  testWidgets('không truyền bài thì hộp chi tiết như cũ, không có nút Khiếu nại', (tester) async {
    await moHop(tester);
    expect(find.text('Khiếu nại'), findsNothing);
    expect(find.text('Đóng'), findsOneWidget);
  });

  testWidgets('bấm Gửi khi chưa ghi gì và chưa có ảnh thì nhắc, không gửi', (tester) async {
    await moHop(tester, khieuNai: const BaiKhieuNai(BaiKhieuNai.thucChien, 403));
    await tester.tap(find.text('Khiếu nại'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Gửi khiếu nại'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Chưa có nội dung'), findsOneWidget);
    expect(find.text('Đang gửi…'), findsNothing);
    expect(find.text('Khiếu nại bài này'), findsOneWidget); // form vẫn mở

    // Cho thông báo tự tắt hết trước khi kết thúc bài thử
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });
}
