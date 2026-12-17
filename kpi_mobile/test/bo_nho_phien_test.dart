import 'package:flutter_test/flutter_test.dart';
import 'package:kpi_mobile/core/utils/bo_nho_phien.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('đăng xuất xóa hồ sơ phiên nhưng giữ lượt chấm công và nháp Thực chiến chưa gửi', () async {
    SharedPreferences.setMockInitialValues({
      'userId': 2,
      'fullName': 'Nhân viên',
      'role': 'SALE',
      'officeLat': 21.0,
      'roiAppLuc': 123,
      BoNhoPhien.hangChoChamCong: '[{"maLuot":"2-1-1","userId":2,"actionType":"CHECK_OUT"}]',
      BoNhoPhien.nhapThucChien: '[{"uid":"2"}]',
    });
    final p = await SharedPreferences.getInstance();

    await BoNhoPhien.don(p);

    expect(p.getKeys(), {BoNhoPhien.hangChoChamCong, BoNhoPhien.nhapThucChien});
    expect(p.getString(BoNhoPhien.hangChoChamCong), contains('CHECK_OUT'));
  });

  test('máy chưa có gì chờ gửi thì dọn sạch', () async {
    SharedPreferences.setMockInitialValues({'userId': 2, 'fullName': 'A'});
    final p = await SharedPreferences.getInstance();
    await BoNhoPhien.don(p);
    expect(p.getKeys(), isEmpty);
  });
}
