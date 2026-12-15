import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kpi_mobile/core/utils/ma_anh.dart';
import 'package:kpi_mobile/data/services/upload_service.dart';

/// Mã ảnh gửi kèm khi tải ảnh: cùng tấm ảnh → cùng mã (máy chủ trả lại đúng
/// ảnh đã lưu, không sinh ảnh mồ côi); ảnh khác → mã khác.
void main() {
  // Đúng dạng máy chủ nhận (CloudinaryService.MA_ANH_HOP_LE)
  final hopLe = RegExp(r'^[A-Za-z0-9_-]{8,64}$');

  test('mã đúng dạng máy chủ nhận, cùng chuỗi ra cùng mã', () {
    final a = maAnhTuChuoi('/data/wm_1797308729123.png|1675000|1797308729123');
    expect(hopLe.hasMatch(a), isTrue);
    expect(a.length, 17);
    expect(maAnhTuChuoi('/data/wm_1797308729123.png|1675000|1797308729123'), a);
  });

  test('chỉ khác một ký tự cũng ra mã khác', () {
    final ds = {
      for (var i = 0; i < 2000; i++) maAnhTuChuoi('/data/wm_${1797308729000 + i}.png|1675000|1797308729123'),
    };
    expect(ds.length, 2000);
  });

  test('cùng tệp → cùng mã; ghi đè nội dung khác cỡ → mã khác', () async {
    final thuMuc = await Directory.systemTemp.createTemp('ma_anh');
    final f = File('${thuMuc.path}/anh.png');
    await f.writeAsBytes(List.filled(1000, 1));
    final a = maAnhCuaFile(f);
    expect(maAnhCuaFile(f), a);
    expect(hopLe.hasMatch(a), isTrue);

    await f.writeAsBytes(List.filled(2000, 2));
    expect(maAnhCuaFile(f), isNot(a));
    await thuMuc.delete(recursive: true);
  });

  test('tệp không còn trên máy vẫn ra mã hợp lệ (không văng lỗi)', () {
    expect(hopLe.hasMatch(maAnhCuaFile(File('/khong/co/anh.png'))), isTrue);
  });

  group('tải ảnh: lỗi nào thì thử lại', () {
    final yc = RequestOptions(path: '/upload/image');
    DioException loi(DioExceptionType t, [int? ma]) => DioException(
        requestOptions: yc, type: t,
        response: ma == null ? null : Response(requestOptions: yc, statusCode: ma));

    test('mạng chậm, đứt kết nối, máy chủ 5xx → thử lại', () {
      expect(UploadService.nenThuLai(loi(DioExceptionType.connectionTimeout)), isTrue);
      expect(UploadService.nenThuLai(loi(DioExceptionType.sendTimeout)), isTrue);
      expect(UploadService.nenThuLai(loi(DioExceptionType.receiveTimeout)), isTrue);
      expect(UploadService.nenThuLai(loi(DioExceptionType.connectionError)), isTrue);
      expect(UploadService.nenThuLai(loi(DioExceptionType.badResponse, 524)), isTrue);
    });

    test('máy chủ từ chối hẳn, hết phiên, app cũ, đã hủy → không thử lại', () {
      expect(UploadService.nenThuLai(loi(DioExceptionType.badResponse, 400)), isFalse);
      expect(UploadService.nenThuLai(loi(DioExceptionType.badResponse, 401)), isFalse);
      expect(UploadService.nenThuLai(loi(DioExceptionType.badResponse, 426)), isFalse);
      expect(UploadService.nenThuLai(loi(DioExceptionType.cancel)), isFalse);
    });
  });
}
