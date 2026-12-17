// Ảnh mã QR tải app Android bản mới nhất, để gửi nhóm / in dán văn phòng.
//
//   flutter test test_thu_cong/ma_qr_android_test.dart --update-goldens
//
// Ảnh ra ở test_thu_cong/anh/ma_qr_android.png. Mã trỏ tới link "latest" của
// GitHub Releases nên build bản mới không cần làm lại ảnh — quét luôn ra bản
// mới nhất. Không chạy trong `flutter test` mặc định.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

const _link = 'https://github.com/HeroM04/kpi-trilong-app/releases/latest/download/kpi-trilong.apk';
const _navy = Color(0xFF14365C);

Future<void> _napPhong() async {
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? File(Platform.resolvedExecutable).parent.parent.parent.parent.path;
  final thuMuc = '$sdk/bin/cache/artifacts/material_fonts';
  Future<ByteData> doc(String ten) async => ByteData.view((await File('$thuMuc/$ten').readAsBytes()).buffer);
  final p = FontLoader('Roboto');
  for (final f in ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf']) {
    p.addFont(doc(f));
  }
  await p.load();
}

void main() {
  setUpAll(_napPhong);

  testWidgets('mã QR tải app Android', (tester) async {
    tester.view.physicalSize = const Size(540 * 2, 720 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'Roboto'),
      home: Scaffold(
        backgroundColor: Colors.white,
        body: Padding(
          padding: const EdgeInsets.fromLTRB(36, 40, 36, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Trí Long Land KPI',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: _navy)),
              const SizedBox(height: 6),
              const Text('Tải app cho điện thoại Android — bản mới nhất',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 17, color: Color(0xFF475569))),
              const SizedBox(height: 24),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: QrImageView(
                    data: _link,
                    size: 360,
                    backgroundColor: Colors.white,
                    errorCorrectionLevel: QrErrorCorrectLevel.M,
                    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: _navy),
                    dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: _navy),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const Text('1. Mở camera, quét mã, tải file kpi-trilong.apk\n'
                  '2. Mở file vừa tải, bấm Cài đặt (máy hỏi thì bấm Cho phép)\n'
                  '3. Mở app, đăng nhập như cũ',
                  style: TextStyle(fontSize: 15, height: 1.6, color: Color(0xFF0F172A))),
              const Spacer(),
              const Text('iPhone cập nhật qua ứng dụng TestFlight.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
            ],
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('anh/ma_qr_android.png'));
  });
}
