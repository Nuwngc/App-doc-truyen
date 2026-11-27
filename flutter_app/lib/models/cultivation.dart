class CultivationHelper {
  static const List<Map<String, dynamic>> realms = [
    {'name': 'Phàm Nhân', 'minExp': 0},
    {'name': 'Luyện Khí Kỳ', 'minExp': 100},
    {'name': 'Trúc Cơ Kỳ', 'minExp': 500},
    {'name': 'Kim Đan Kỳ', 'minExp': 1500},
    {'name': 'Nguyên Anh Kỳ', 'minExp': 4000},
    {'name': 'Hóa Thần Kỳ', 'minExp': 10000},
    {'name': 'Hợp Thể Kỳ', 'minExp': 20000},
    {'name': 'Đại Thừa Kỳ', 'minExp': 50000},
    {'name': 'Độ Kiếp Kỳ', 'minExp': 100000},
    {'name': 'Đại La Kim Tiên', 'minExp': 200000},
  ];

  static double progressToNextRealm(int exp) {
    for (int i = realms.length - 1; i >= 0; i--) {
      final minExp = realms[i]['minExp'] as int;
      if (exp >= minExp) {
        if (i == realms.length - 1) return 1.0;
        final nextMin = realms[i + 1]['minExp'] as int;
        return ((exp - minExp) / (nextMin - minExp)).clamp(0.0, 1.0);
      }
    }
    return 0.0;
  }

  static int? nextRealmExp(int exp) {
    for (final realm in realms) {
      final minExp = realm['minExp'] as int;
      if (exp < minExp) return minExp;
    }
    return null;
  }

  static String roleLabel(String role) {
    switch (role) {
      case 'admin':
        return 'Admin';
      case 'qtv':
        return 'Quản Trị Viên';
      case 'author':
        return 'Tác Giả';
      default:
        return 'Độc Giả';
    }
  }
}
