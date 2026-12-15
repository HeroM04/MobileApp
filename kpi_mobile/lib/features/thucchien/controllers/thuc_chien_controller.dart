import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../../auth/controllers/auth_controller.dart';
import '../../home/controllers/kpi_controller.dart';
import '../../../data/services/thuc_chien_service.dart';
import '../../../data/services/upload_service.dart';
import '../../../core/widgets/thong_bao.dart';
import '../../../core/utils/dong_bo.dart';

class ThucChienController extends GetxController {
  final AuthController authController = Get.find<AuthController>();
  final KpiController kpiController = Get.put(KpiController());

  var isLoading = false.obs;
  var isSyncing = false.obs;
  /// Đã bấm Gửi, đang lấy vị trí — khóa nút để không gửi lặp.
  var dangChuanBiGui = false.obs;
  var offlineDrafts = <Map<String, String>>[].obs;
  /// Số báo cáo đang tải ảnh + gửi ngầm. Mạng yếu việc này mất cả phút; trước
  /// đây chỉ có thông báo "Đang ghi nhận" 2 giây rồi im lặng, nhân viên tưởng
  /// báo cáo đã mất. Màn hình dựa vào số này để hiện dải "Đang gửi…".
  var soDangGuiNgam = 0.obs;
  var hasConnection = true.obs;
  var currentAddress = ''.obs;
  var currentLat = 0.0;
  var currentLng = 0.0;


  Timer? _syncTimer;

  @override
  void onInit() {
    super.onInit();
    // Nạp lại báo cáo chưa gửi được từ lần mở app trước
    _napNhap();
    // Bắt đầu bộ giám sát kiểm tra mạng và đồng bộ tự động
    _startAutoSyncTimer();
  }

  // ── BẢN NHÁP: LƯU BỀN TRÊN MÁY ───────────────────────────────────────────
  //
  // 18/11/2026: 4 báo cáo gặp khách của một nhân sự tới máy chủ KHÔNG CÓ ẢNH và
  // không có vị trí, bị từ chối "không có ảnh check in" — dù app bắt buộc chụp
  // ảnh mới cho gửi. Lần gửi đầu kẹt mạng nên báo cáo vào nháp; lúc tự gửi lại,
  // tải ảnh lại hỏng thì app vẫn gửi báo cáo nhưng BỎ ẢNH, và bản nháp không hề
  // giữ vị trí. Ngoài ra nháp chỉ nằm trong bộ nhớ (tắt app là mất) và ảnh nằm
  // ở thư mục tạm (máy dọn là mất).
  //
  // Nay: nháp lưu vào máy (SharedPreferences), ảnh chép sang thư mục riêng của
  // app, nháp giữ cả vị trí lúc bấm gửi. Ảnh còn mà chưa tải lên được thì GIỮ
  // NHÁP, thử lại sau — không bao giờ gửi báo cáo thiếu ảnh nữa. Chỉ khi ảnh đã
  // mất hẳn trên máy mới gửi không ảnh, kèm dòng ghi chú để Admin biết là do app.

  static const _khoaNhap = 'thuc_chien_nhap_v1';

  int? get _uid {
    final id = authController.currentUser['userId'];
    return id is int ? id : (id is num ? id.toInt() : null);
  }

  /// Nháp của người đang đăng nhập (nháp đời cũ không ghi người thì coi là của mình).
  bool _laNhapCuaToi(Map<String, String> d) {
    final ai = d['userId'];
    return ai == null || ai.isEmpty || ai == '${_uid ?? ''}';
  }

  Future<void> _napNhap() async {
    try {
      final p = await SharedPreferences.getInstance();
      final chu = p.getString(_khoaNhap);
      if (chu == null) return;
      final j = jsonDecode(chu);
      if (j is List) {
        offlineDrafts.assignAll(j.whereType<Map>().map(
            (m) => m.map((k, v) => MapEntry('$k', v == null ? '' : '$v'))));
      }
    } catch (e) {
      print('[ThucChien] Không đọc được bản nháp đã lưu: $e');
    }
  }

  Future<void> _luuNhap() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_khoaNhap, jsonEncode(offlineDrafts.toList()));
    } catch (e) {
      print('[ThucChien] Không lưu được bản nháp: $e');
    }
  }

  /// Chép ảnh sang thư mục riêng của app — ảnh chụp nằm ở thư mục tạm, hệ điều
  /// hành có thể dọn trước khi gửi lại được. Chép hỏng thì giữ đường dẫn cũ.
  Future<String> _giuAnh(String duongDan, String ma) async {
    if (duongDan.isEmpty) return duongDan;
    try {
      final goc = File(duongDan);
      if (!await goc.exists()) return duongDan;
      final thuMuc = Directory('${(await getApplicationDocumentsDirectory()).path}/thuc_chien_cho');
      await thuMuc.create(recursive: true);
      final dich = '${thuMuc.path}/$ma.jpg';
      await goc.copy(dich);
      return dich;
    } catch (e) {
      print('[ThucChien] Không chép được ảnh nháp: $e');
      return duongDan;
    }
  }

  Future<void> _xoaAnhNhap(Map<String, String> d) async {
    final anh = d['image'] ?? '';
    if (!anh.contains('thuc_chien_cho')) return;
    try {
      await File(anh).delete();
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> fetchHistory(String date) async {
    try {
      final response = await ApiClient.dio.get('/field-battle/my-battles', queryParameters: {'date': date});
      if (response.data != null && response.data['data'] != null) {
        return List<Map<String, dynamic>>.from(response.data['data']);
      }
    } catch (e) {
      print('Lỗi fetch lịch sử thực chiến: $e');
    }
    return [];
  }

  /// Sale tự xóa báo cáo đang chờ duyệt (gửi nhầm, nhập sai, khách đổi lịch).
  /// Trả về null khi xóa xong, hoặc câu lỗi để hiện cho người dùng — máy chủ
  /// từ chối khi báo cáo vừa được duyệt / từ chối trong lúc đang xem.
  Future<String?> xoaBaoCao(int id) async {
    try {
      final res = await ThucChienService().xoaBaoCao(id);
      if (res['status'] != 'SUCCESS') {
        return res['message']?.toString() ?? 'Không xóa được báo cáo.';
      }
      // Tải lại danh sách ngay, không đợi tin đồng bộ từ máy chủ
      DongBo.bao(DongBo.thucChien);
      return null;
    } on DioException catch (e) {
      final msg = e.response?.data is Map ? e.response?.data['message']?.toString() : null;
      return msg ?? describeApiFailure(e, action: 'xóa').message;
    } catch (e) {
      return describeApiFailure(e, action: 'xóa').message;
    }
  }

  @override
  void onClose() {
    _syncTimer?.cancel();
    super.onClose();
  }

  // Khởi động Timer định kỳ kiểm tra mạng
  bool _checkInFlight = false;

  /// Dừng bộ dò mạng. Gọi khi app lui vào nền để sóng điện thoại được ngủ.
  void stopAutoSync() {
    _syncTimer?.cancel();
    _syncTimer = null;
  }

  /// Bật lại bộ dò mạng khi người dùng mở lại app.
  void startAutoSync() {
    if (_syncTimer != null) return;
    _startAutoSyncTimer();
  }

  void _startAutoSyncTimer() {
    // Chỉ dò khi còn báo cáo chưa gửi được. Trước đây cứ 15 giây lại gọi máy chủ
    // một lần bất kể có nháp hay không, chạy suốt cả ngày — vừa tốn pin vừa vô
    // ích vì đa số thời gian không có gì để gửi.
    _syncTimer = Timer.periodic(const Duration(seconds: 60), (timer) async {
      if (_checkInFlight) return;
      if (offlineDrafts.isEmpty) return; // không có nháp thì không cần dò mạng
      _checkInFlight = true;
      try {
        await checkNetworkAndSync();
      } finally {
        _checkInFlight = false;
      }
    });
  }

  /// Máy chủ chạy trên gói Render miễn phí nên tự ngủ khi không có ai dùng, lần
  /// gọi đầu tiên phải chờ nó thức dậy — thường 30 đến 60 giây. Mọi mốc chờ ở
  /// đây phải rộng hơn khoảng đó, nếu không máy sẽ tưởng là mất mạng.
  static const Duration _wakeUpAllowance = Duration(seconds: 90);

  /// Kiểm tra máy chủ có trả lời không. Chỉ dùng cho bộ đồng bộ nền, KHÔNG dùng
  /// để chặn người dùng gửi báo cáo.
  Future<bool> _testServerConnection() async {
    if (ApiClient.isDebugMode) {
      return true;
    }
    try {
      final dio = Dio(BaseOptions(
        connectTimeout: _wakeUpAllowance,
        receiveTimeout: _wakeUpAllowance,
      ));
      // Dùng đúng endpoint /auth/ping đã được khai báo trong Backend (không cần token)
      final response = await dio.get('${ApiClient.baseUrl}/auth/ping');
      // Bất kỳ phản hồi nào từ server (200, 401, 404...) = CÓ MẠNG
      return response.statusCode != null;
    } catch (e) {
      if (e is DioException && e.response != null) {
        // Server trả về mã lỗi HTTP vẫn = CÓ MẠNG
        return true;
      }
      // Timeout / SocketException = OFFLINE thật sự
      print('[ThucChien] Ping thất bại: $e');
      return false;
    }
  }


  // Thực hiện kiểm tra và đồng bộ
  Future<void> checkNetworkAndSync() async {
    final connected = await _testServerConnection();
    hasConnection.value = connected;

    if (connected && offlineDrafts.isNotEmpty && !isSyncing.value) {
      await autoSyncDrafts();
    }
  }

  // ── GPS ───────────────────────────────────────────────────────────────────
  // Public method để View có thể gọi lấy GPS & địa chỉ
  Future<void> getCurrentLocationAndAddress() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) return;
      }

      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high)
      );

      currentLat = position.latitude;
      currentLng = position.longitude;

      // Reverse geocoding: tọa độ -> tên đường phố
      List<Placemark> placemarks = await placemarkFromCoordinates(
        position.latitude, position.longitude
      );

      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        final parts = [
          if (p.street != null && p.street!.isNotEmpty) p.street,
          if (p.subAdministrativeArea != null && p.subAdministrativeArea!.isNotEmpty) p.subAdministrativeArea,
          if (p.administrativeArea != null && p.administrativeArea!.isNotEmpty) p.administrativeArea,
        ];
        currentAddress.value = parts.join(', ');
      }
    } catch (e) {
      print('[ThucChien] Lỗi lấy GPS: $e');
    }
  }

  // ── OPTIMISTIC UI ─────────────────────────────────────────────────────────
  // Phản hồi người dùng NGAY LẬP TỨC (< 1s), sau đó xử lý API ngầm phía sau.
  Future<void> submitMeetingOptimistic({
    required String name,
    required String phone,
    required String project,
    required String content,
    required String imagePath,
    required VoidCallback onSuccess,   // Callback reset form ngay khi ấn nút
    String battleType = 'MEETING',     // MEETING = gặp khách (+10đ), SUPPORT = hỗ trợ khách (+5đ)
  }) async {
    // Lấy GPS mất vài giây; trước đây nút Gửi vẫn bấm được trong lúc đó nên
    // người dùng tưởng chưa ăn, bấm thêm 3–4 lần thành 3–4 báo cáo giống hệt.
    if (dangChuanBiGui.value) return;
    dangChuanBiGui.value = true;
    try {
      // Lấy GPS và địa chỉ TRƯỚC khi submit
      await getCurrentLocationAndAddress();
    } finally {
      dangChuanBiGui.value = false;
    }

    // BƯỚC 1: Phản hồi ngay cho người dùng (< 200ms)
    onSuccess();
    snack(
      "Đang ghi nhận...",
      "Báo cáo đang được xử lý và gửi lên hệ thống...",
      backgroundColor: const Color(0xFF0F2C59),
      colorText: Colors.white,
      duration: const Duration(seconds: 2),
      icon: const Icon(Icons.cloud_upload_outlined, color: Colors.white),
      margin: const EdgeInsets.all(12),
    );

    // BƯỚC 2: Xử lý upload + gọi API ngầm (không block UI)
    _processInBackground(
        name: name,
        phone: phone,
        project: project,
        content: content,
        imagePath: imagePath,
        battleType: battleType,
      );
  }

  // Hàm xử lý ngầm - không await ở UI
  void _processInBackground({
    required String name,
    required String phone,
    required String project,
    required String content,
    required String imagePath,
    String battleType = 'MEETING',
  }) async {
    // Không ping thử trước nữa. Trước đây có một lượt ping chờ tối đa 8 giây để
    // quyết định còn mạng hay không; máy chủ Render vừa ngủ dậy mất tới cả phút
    // nên lượt ping đó gần như luôn quá hạn, và báo cáo bị đẩy vào nháp kèm
    // thông báo mất mạng dù máy vẫn đầy sóng. Nay gửi thẳng, hỏng thật thì mới
    // rơi vào nhánh xử lý lỗi bên dưới.
    soDangGuiNgam.value++;
    // Vị trí lúc bấm gửi — chốt lại ngay, báo cáo sau có thể ghi đè currentLat
    final viTri = currentAddress.value;
    final lat = currentLat;
    final lng = currentLng;
    try {
      // Upload ảnh
      final uploadService = UploadService();
      String? realImageUrl;
      if (imagePath.isNotEmpty) {
        realImageUrl = await uploadService.uploadFile(File(imagePath));
        if (realImageUrl == null) throw "Không thể upload ảnh";
      }

      // Gọi API
      final thucChienService = ThucChienService();
      await thucChienService.submitBattle({
        'customerName': name,
        'customerPhone': phone,
        'project': project,
        'battleType': battleType,
        'content': content,
        'photoUrl': realImageUrl ?? "",
        'location': viTri.isNotEmpty ? viTri : 'Không xác định',
        'latitude': lat,
        'longitude': lng,
      });

      kpiController.fetchKpiData();
      hasConnection.value = true;

      // Thông báo nhỏ xác nhận hoàn tất (không block màn hình)
      snack(
        "☁️ Đồng bộ thành công",
        "Báo cáo gặp khách hàng đã được lưu vào hệ thống!",
        backgroundColor: Colors.green.shade700,
        colorText: Colors.white,
        duration: const Duration(seconds: 2),
      );

    } catch (e) {
      print('[ThucChien] Gửi báo cáo thất bại: $e');
      final failure = describeApiFailure(e);

      if (failure.kind == ApiFailureKind.network) hasConnection.value = false;

      // Lỗi mạng hoặc lỗi máy chủ thì giữ nháp vì gửi lại có thể thành công.
      // Lỗi do dữ liệu nhập sai thì gửi lại cũng hỏng như vậy nên không giữ,
      // báo thẳng để nhân viên sửa rồi gửi lại.
      if (failure.worthRetrying) {
        final ma = '${DateTime.now().microsecondsSinceEpoch}';
        offlineDrafts.add({
          'ma': ma, 'userId': '${_uid ?? ''}',
          'name': name, 'phone': phone, 'battleType': battleType,
          'project': project, 'content': content,
          'image': await _giuAnh(imagePath, ma),
          'location': viTri, 'lat': '$lat', 'lng': '$lng',
        });
        await _luuNhap();
      }

      snack(
        failure.worthRetrying ? "${failure.title} — đã lưu nháp" : failure.title,
        failure.worthRetrying
            ? "${failure.message}\nBáo cáo đã được giữ lại và sẽ tự gửi lại."
            : failure.message,
        backgroundColor: failure.isUserFixable ? Colors.orange.shade800 : Colors.red.shade700,
        colorText: Colors.white,
        duration: const Duration(seconds: 4),
      );
    } finally {
      if (soDangGuiNgam.value > 0) soDangGuiNgam.value--;
    }
  }


  // Tự động đồng bộ toàn bộ bản nháp lên server
  Future<void> autoSyncDrafts() async {
    // Hai lượt đồng bộ chạy song song sẽ gửi cùng một bản nháp hai lần
    if (isSyncing.value) return;
    isSyncing.value = true;
    final daGui = <Map<String, String>>[];
    final boLuon = <Map<String, String>>[];
    final thucChienService = ThucChienService();

    try {
      for (final draft in List<Map<String, String>>.from(offlineDrafts)) {
        if (!_laNhapCuaToi(draft)) continue;

        final duongDanAnh = draft['image'] ?? '';
        final conAnh = duongDanAnh.isNotEmpty && await File(duongDanAnh).exists();
        String? realImageUrl;
        if (conAnh) {
          try {
            realImageUrl = await UploadService().uploadFile(File(duongDanAnh));
          } catch (e) {
            print('[ThucChien] Chưa tải được ảnh của bản nháp, giữ lại thử sau: $e');
          }
          // Ảnh còn trên máy mà chưa lên được: GIỮ NHÁP, không gửi báo cáo thiếu
          // ảnh (trước đây gửi luôn không ảnh → Admin từ chối "không có ảnh").
          // Mạng đang kém nên dừng cả lượt, các nháp sau chờ lần tới.
          if (realImageUrl == null) break;
        }

        var noiDung = draft['content'] ?? '';
        if (!conAnh && duongDanAnh.isNotEmpty) {
          noiDung = '$noiDung\n[App ghi: ảnh chụp đã bị mất trên máy trước khi gửi lại được]';
        }
        final viTri = draft['location'] ?? '';

        try {
          await thucChienService.submitBattle({
            'customerName': draft['name'],
            'customerPhone': draft['phone'],
            'project': draft['project'],
            // Bản nháp cũ lưu trước khi có phân loại thì mặc định là gặp khách
            'battleType': draft['battleType'] ?? 'MEETING',
            'content': noiDung,
            'photoUrl': realImageUrl ?? "",
            'location': viTri.isNotEmpty ? viTri : 'Không xác định',
            'latitude': double.tryParse(draft['lat'] ?? '') ?? 0.0,
            'longitude': double.tryParse(draft['lng'] ?? '') ?? 0.0,
          });
          daGui.add(draft);
        } catch (e) {
          final f = describeApiFailure(e);
          if (f.worthRetrying) {
            print("[ThucChien] Lỗi đồng bộ bản nháp, giữ lại: $e");
            break; // mạng / máy chủ chưa ổn — chờ lượt sau
          }
          // Máy chủ từ chối hẳn (dữ liệu sai): giữ lại cũng hỏng mãi — bỏ và báo
          boLuon.add(draft);
          snack("Báo cáo chờ gửi không được nhận", f.message,
              backgroundColor: Colors.red.shade700, colorText: Colors.white,
              duration: const Duration(seconds: 6));
        }
      }
    } finally {
      // Chỉ xoá đúng những bản đã gửi được (hoặc máy chủ từ chối hẳn).
      for (final d in [...daGui, ...boLuon]) {
        offlineDrafts.remove(d);
        await _xoaAnhNhap(d);
      }
      if (daGui.isNotEmpty || boLuon.isNotEmpty) await _luuNhap();
      isSyncing.value = false;
    }

    if (daGui.isNotEmpty) {
      kpiController.fetchKpiData();
      snack(
        "Tự động đồng bộ",
        "Đã gửi được ${daGui.length} báo cáo thực chiến đang chờ.",
        backgroundColor: Colors.green.shade800,
        colorText: Colors.white,
        duration: const Duration(seconds: 4),
      );
    }
  }

  /// Xoá toàn bộ bản nháp đang treo.
  ///
  /// Cần có lối thoát cho người dùng: nếu một bản nháp không thể gửi được nữa
  /// (ví dụ dữ liệu bị máy chủ từ chối), nó sẽ nằm lại mãi và dải báo "Đang lưu
  /// ngoại tuyến" hiện hoài dù mọi thứ khác vẫn bình thường.
  void xoaTatCaNhap() {
    final n = offlineDrafts.length;
    for (final d in offlineDrafts) {
      _xoaAnhNhap(d);
    }
    offlineDrafts.clear();
    _luuNhap();
    snack(
      "Đã xoá bản nháp",
      "Đã bỏ $n báo cáo đang chờ gửi.",
      backgroundColor: Colors.grey.shade800,
      colorText: Colors.white,
    );
  }
}
