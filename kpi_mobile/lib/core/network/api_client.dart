import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:dio/dio.dart';
import '../utils/cap_nhat_app.dart';
import 'kho_token.dart';
import 'package:get/get.dart' as getx;
import '../../features/auth/controllers/auth_controller.dart';
import '../constants/api_constants.dart';

class ApiClient {
  static String get baseUrl => ApiConstants.baseUrl;

  // Chế độ Mock Development để thiết kế UI nhanh không cần bật backend
  static const bool isDebugMode = false;

  /// Đọc token. Đọc lỗi (máy đang khóa, kho khóa trục trặc) thì trả null và
  /// giữ nguyên đăng nhập — xem [KhoToken].
  static Future<String?> _safeRead(String key) => KhoToken.doc(key);

  static final Dio dio = _buildDio();

  /// Báo máy chủ đây là bản app nào, nền tảng gì. Máy chủ (PhienBanAppFilter)
  /// trả mã 426 cho bản cũ hơn mức tối thiểu — xem [CapNhatApp.hienBatBuoc].
  /// Bản build ở máy dev có số 0.
  static final Map<String, String> dauPhienBan = {
    'X-App-Build': '$soBuildHienTai',
    'X-App-Platform': kIsWeb ? 'web' : (Platform.isIOS ? 'ios' : 'android'),
  };

  /// Lượt làm mới token đang chạy (nếu có). Mọi yêu cầu bị 401 trong lúc đó
  /// cùng chờ lượt này, không tự mở lượt riêng.
  static Future<String?>? _dangLamMoi;

  /// Làm mới access token — CHỈ MỘT LƯỢT tại một thời điểm.
  ///
  /// Mở app sau hơn một giờ, năm sáu màn hình cùng gọi API, cùng bị 401. Trước
  /// đây mỗi cái tự đi làm mới bằng cùng một refresh token; máy chủ xoay vòng
  /// token nên cái đầu thành công và THU HỒI token cũ, các cái sau bị từ chối
  /// "đã thu hồi" → app hiểu là hết phiên → đá người dùng ra đăng nhập lại.
  /// Thành ra refresh token 7 ngày mà cứ hơn một giờ là phải đăng nhập lại.
  ///
  /// Giờ lượt đầu tiên mở một Future dùng chung; các lượt sau await cùng
  /// Future đó và nhận cùng token mới. Trả về null khi không làm mới được.
  static Future<String?> _lamMoiTokenMotLan() {
    final dangChay = _dangLamMoi;
    if (dangChay != null) return dangChay;
    final moi = _lamMoiToken().whenComplete(() { _dangLamMoi = null; });
    _dangLamMoi = moi;
    return moi;
  }

  static Future<String?> _lamMoiToken() async {
    final refreshToken = await _safeRead('refreshToken');
    if (refreshToken == null) return null;
    try {
      // Dio riêng, không interceptor — không thì 401 của chính lượt refresh lại
      // gọi refresh nữa, lặp vô tận.
      final refreshDio = Dio(BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 90),
        headers: dauPhienBan,
      ));
      final response = await refreshDio.post('/auth/refresh', data: {'refreshToken': refreshToken});
      if (response.statusCode == 200 && response.data['status'] == 'SUCCESS') {
        final data = response.data['data'];
        final String newAccessToken = data['accessToken'];
        final String newRefreshToken = data['refreshToken'];
        await KhoToken.ghi(KhoToken.accessToken, newAccessToken);
        await KhoToken.ghi(KhoToken.refreshToken, newRefreshToken);
        // Token mới mang phòng ban/vai trò hiện tại của máy chủ — kéo hồ sơ về
        // cho khớp, chạy nền để không làm chậm yêu cầu đang chờ token.
        if (getx.Get.isRegistered<AuthController>()) {
          getx.Get.find<AuthController>().dongBoHoSo();
        }
        return newAccessToken;
      }
      debugLog('Refresh token: máy chủ không cấp token mới (${response.statusCode})');
    } on DioException catch (err) {
      debugLog('Refresh token thất bại: ${err.type.name} ${err.response?.statusCode}');
      // Chỉ đăng xuất khi máy chủ NÓI RÕ là token hỏng (4xx). Mất mạng hay
      // máy chủ đang dậy (không có response / 5xx) thì giữ phiên, lần sau thử
      // lại — đá người dùng ra vì rớt wifi 5 giây là vô lý.
      final code = err.response?.statusCode ?? 0;
      if (code >= 400 && code < 500 && getx.Get.isRegistered<AuthController>()) {
        getx.Get.find<AuthController>().logout();
      }
    } catch (err) {
      debugLog('Refresh token lỗi khác: $err');
    }
    return null;
  }

  static Dio _buildDio() {
    final dioInstance = Dio(BaseOptions(
      baseUrl: baseUrl,
      // Bắt tay với máy chủ vốn nhanh (dưới 1 giây, kể cả lúc máy chủ Render
      // đang ngủ — bắt tay là với Cloudflare đứng trước). Quá 12 giây là đường
      // truyền đã kẹt; thử lại một lần bằng kết nối mới (xem [nenThuLaiKetNoi])
      // thay vì chờ 20 giây rồi báo lỗi luôn.
      connectTimeout: const Duration(seconds: 12),
      // Nhưng bắt tay xong thì phải kiên nhẫn: máy chủ chạy gói Render miễn phí,
      // tự ngủ khi vắng người dùng và mất 30 đến 60 giây mới dậy. Để 30 giây như
      // trước thì lần gọi đầu trong ngày gần như luôn quá hạn, rồi bị hiểu nhầm
      // thành mất mạng — nhất là khi còn phải tải kèm ảnh.
      receiveTimeout: const Duration(seconds: 90),
      sendTimeout: const Duration(seconds: 90),
      headers: dauPhienBan,
    ));

    // ── APP QUÁ CŨ ──────────────────────────────────────────────────────────
    // Máy chủ trả 426 khi bản app này cũ hơn mức tối thiểu: hiện hộp chắn bắt
    // cập nhật. Lỗi vẫn chuyển tiếp cho màn hình đang gọi — lượt chấm công,
    // báo cáo được giữ lại trên máy để cập nhật xong tự gửi.
    dioInstance.interceptors.add(
      InterceptorsWrapper(
        onError: (DioException e, handler) {
          if (e.response?.statusCode == 426) CapNhatApp.hienBatBuoc(e.response?.data);
          return handler.next(e);
        },
      ),
    );

    // ── NETWORK LOGGER (chỉ chạy khi Debug Build) ───────────────────────────
    // In đầy đủ: URL, Method, Headers, Body, Status Code, Response, Error.
    // KHÔNG nuốt lỗi mạng – mọi thứ đều được log ra terminal.
    if (!kIsWeb && const bool.fromEnvironment('dart.vm.product') == false) {
      dioInstance.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            debugLog('┌── REQUEST ─────────────────────────────────────');
            debugLog('│ [${options.method}] ${options.uri}');
            debugLog('│ Headers: ${options.headers}');
            if (options.data != null) debugLog('│ Body: ${options.data}');
            debugLog('└────────────────────────────────────────────────');
            return handler.next(options);
          },
          onResponse: (response, handler) {
            debugLog('┌── RESPONSE ────────────────────────────────────');
            debugLog('│ [${response.statusCode}] ${response.requestOptions.uri}');
            debugLog('│ Data: ${response.data}');
            debugLog('└────────────────────────────────────────────────');
            return handler.next(response);
          },
          onError: (DioException e, handler) {
            debugLog('┌── ❌ NETWORK ERROR ─────────────────────────────');
            debugLog('│ [${e.type.name}] ${e.requestOptions.uri}');
            debugLog('│ Message: ${e.message}');
            if (e.response != null) {
              debugLog('│ Status: ${e.response?.statusCode}');
              debugLog('│ Response: ${e.response?.data}');
            } else {
              debugLog('│ ⚠️ Không có response – kiểm tra:');
              debugLog('│    1. Backend có đang chạy không?');
              debugLog('│    2. IP và Port trong .env.development có đúng không?');
              debugLog('│    3. Windows Firewall có chặn port 8088 không?');
              debugLog('│    4. Điện thoại và Laptop có cùng mạng Wi-Fi không?');
            }
            debugLog('└────────────────────────────────────────────────');
            // KHÔNG nuốt lỗi – tiếp tục forward để UI xử lý
            return handler.next(e);
          },
        ),
      );
    }

    // ── AUTH INTERCEPTOR (Token tự động) ────────────────────────────────────
    dioInstance.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (!isDebugMode) {
            final token = await _safeRead('accessToken');
            if (token != null) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          }
          return handler.next(options);
        },
        onError: (DioException e, handler) async {
          // Tự động làm mới access token nếu gặp lỗi 401 Unauthorized
          if (!isDebugMode && e.response?.statusCode == 401) {
            final newAccessToken = await _lamMoiTokenMotLan();
            if (newAccessToken != null) {
              try {
                // Gắn token mới và retry request gốc
                e.requestOptions.headers['Authorization'] = 'Bearer $newAccessToken';

                final cloneOptions = Options(
                  method: e.requestOptions.method,
                  headers: e.requestOptions.headers,
                  extra: e.requestOptions.extra,
                  responseType: e.requestOptions.responseType,
                  contentType: e.requestOptions.contentType,
                  validateStatus: e.requestOptions.validateStatus,
                  receiveTimeout: e.requestOptions.receiveTimeout,
                  sendTimeout: e.requestOptions.sendTimeout,
                );

                // Ảnh (FormData) chỉ gửi được MỘT lần — gửi lại đúng gói cũ thì
                // Dio báo "FormData has already been finalized" và lượt chấm công
                // báo lỗi. Gặp khi mở app sau hơn 1 giờ (token hết hạn) và việc
                // đầu tiên là chụp ảnh chấm công: làm mới token xong, gửi lại hỏng,
                // người dùng phải đăng xuất đăng nhập lại mới chấm được (20/11/2026).
                // clone() giữ nguyên boundary nên Content-Type cũ vẫn đúng.
                final duLieu = e.requestOptions.data;
                final retryResponse = await Dio().request(
                  '${e.requestOptions.baseUrl}${e.requestOptions.path}',
                  data: duLieu is FormData ? duLieu.clone() : duLieu,
                  queryParameters: e.requestOptions.queryParameters,
                  options: cloneOptions,
                );

                return handler.resolve(retryResponse);
              } catch (retryErr) {
                debugLog('Gọi lại sau khi làm mới token thất bại: $retryErr');
              }
            }
          }
          return handler.next(e);
        },
      ),
    );

    // ── THỬ LẠI KHI KHÔNG MỞ ĐƯỢC KẾT NỐI ───────────────────────────────────
    // 18/11/2026 một số máy (đang dùng 5G) báo "connection timeout" lúc chấm công,
    // trong khi cùng phút đó người khác vẫn chấm được. Kết nối kẹt ở đường truyền
    // thì mở một kết nối mới thường đi được. Chưa kết nối được nghĩa là chưa gửi
    // gì đi, nên gửi lại an toàn, không sinh lượt chấm công trùng.
    dioInstance.interceptors.add(
      InterceptorsWrapper(
        onError: (DioException e, handler) async {
          if (!nenThuLaiKetNoi(e)) return handler.next(e);
          final o = e.requestOptions;
          o.extra[_khoaThuLai] = ((o.extra[_khoaThuLai] as int?) ?? 0) + 1;
          // FormData (ảnh) chỉ đọc được một lần — gửi lại phải dùng bản sao
          if (o.data is FormData) o.data = (o.data as FormData).clone();
          await Future<void>.delayed(const Duration(milliseconds: 1500));
          try {
            return handler.resolve(await dioInstance.fetch(o));
          } on DioException catch (loi) {
            return handler.next(loi);
          }
        },
      ),
    );

    return dioInstance;
  }

  static const String _khoaThuLai = 'thuLaiKetNoi';

  /// Có nên tự gửi lại yêu cầu này không: chỉ khi CHƯA mở được kết nối (chưa
  /// gửi gì đi) và chưa thử lại lần nào.
  static bool nenThuLaiKetNoi(DioException e) {
    final chuaKetNoi = e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.connectionError;
    final daThu = (e.requestOptions.extra[_khoaThuLai] as int?) ?? 0;
    return chuaKetNoi && e.response == null && daThu < 1;
  }

  /// Log helper – chỉ in trong debug build, tắt hoàn toàn trong release
  static void debugLog(String message) {
    assert(() {
      // ignore: avoid_print
      print(message);
      return true;
    }());
  }
}