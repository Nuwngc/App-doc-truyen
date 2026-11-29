class CultivationRealm {
  final String name;
  final int minExp;
  final int nextExp;

  const CultivationRealm({
    required this.name,
    required this.minExp,
    required this.nextExp,
  });

  static const List<CultivationRealm> realms = [
    CultivationRealm(name: 'Luyện Khí Kỳ', minExp: 0, nextExp: 500),
    CultivationRealm(name: 'Trúc Cơ Kỳ', minExp: 500, nextExp: 1500),
    CultivationRealm(name: 'Kim Đan Kỳ', minExp: 1500, nextExp: 4000),
    CultivationRealm(name: 'Nguyên Anh Kỳ', minExp: 4000, nextExp: 10000),
    CultivationRealm(name: 'Hóa Thần Kỳ', minExp: 10000, nextExp: 25000),
    CultivationRealm(name: 'Luyện Hư Kỳ', minExp: 25000, nextExp: 60000),
    CultivationRealm(name: 'Hợp Thể Kỳ', minExp: 60000, nextExp: 150000),
    CultivationRealm(name: 'Đại Thừa Kỳ', minExp: 150000, nextExp: 400000),
    CultivationRealm(name: 'Độ Kiếp Phi Thăng', minExp: 400000, nextExp: 1000000),
  ];

  static CultivationRealm fromExp(int exp) {
    for (final realm in realms.reversed) {
      if (exp >= realm.minExp) return realm;
    }
    return realms.first;
  }

  double progress(int exp) {
    final span = (nextExp - minExp).clamp(1, 1 << 30);
    return ((exp - minExp) / span).clamp(0.0, 1.0);
  }
}
