import 'dart:io';
import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_error.dart';
import '../../core/utils/ma_anh.dart';
import '../../core/utils/thu_nho_anh.dart';

class UploadService {
  /// Số lần thử tải một ảnh khi mạng kẹt. Thử lại an toàn vì có mã ảnh
  /// ([maAnhCuaFile]): lần trước máy chủ đã nhận thì lần sau nhận lại đúng ảnh đó.
  static const int soLanThu = 3;

  /// Chờ lâu như các app khác khi mạng nghẽn, thay vì báo lỗi sau vài chục giây.
  /// Máy chủ đứng sau Cloudflare, chờ trả lời quá 100 giây là Cloudflare cắt.
  static const Duration choGui = Duration(minutes: 2);
  static const Duration choTraLoi = Duration(seconds: 100);

  /// Tải một ảnh lên, trả về đường dẫn ảnh.
  ///
  /// [maAnh]: mã riêng của tấm ảnh; bỏ trống thì tính từ tệp [goc]. Gửi lại
  /// cùng mã thì máy chủ trả lại đúng ảnh đã lưu, không sinh ảnh mồ côi.
  /// [khiThuLai]: báo cho màn hình biết đang thử lại lần thứ mấy.
  Future<String?> uploadFile(File goc, {String? maAnh, void Function(int lan, int tong)? khiThuLai}) async {
    // Tính mã từ ảnh GỐC — ảnh nén bên dưới là tệp tạm mới mỗi lần
    final ma = maAnh ?? maAnhCuaFile(goc);
    // Ảnh trên 500 KB (ảnh thực chiến đóng dấu, ảnh chụp màn hình PNG) nén sang JPEG trên máy trước
    final file = await nenAnhTruocKhiGui(goc);
    final fileName = file.path.split(Platform.pathSeparator).last.split('/').last;

    for (int lan = 1;; lan++) {
      try {
        // FormData chỉ gửi được một lần — mỗi lượt thử dựng gói mới
        final formData = FormData.fromMap({
          'maAnh': ma,
          'file': await MultipartFile.fromFile(file.path, filename: fileName),
        });
        final response = await ApiClient.dio.post(
          '/upload/image',
          data: formData,
          options: Options(sendTimeout: choGui, receiveTimeout: choTraLoi),
        );
        if (response.data['status'] == 'SUCCESS') {
          return response.data['data']['url'];
        }
        return null;
      } catch (e) {
        ApiClient.debugLog('[Upload] Lần $lan/$soLanThu hỏng: $e');
        if (lan >= soLanThu || !nenThuLai(e)) rethrow;
        khiThuLai?.call(lan + 1, soLanThu);
        await Future<void>.delayed(Duration(seconds: lan * 3));
      }
    }
  }

  /// Lỗi mạng / máy chủ tạm thời thì thử lại; máy chủ từ chối hẳn (ảnh sai,
  /// hết phiên đăng nhập, app quá cũ) thì thôi.
  static bool nenThuLai(Object e) {
    if (e is DioException && e.type == DioExceptionType.cancel) return false;
    final kind = describeApiFailure(e).kind;
    return kind == ApiFailureKind.network || kind == ApiFailureKind.server;
  }
}
