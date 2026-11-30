/// Supported languages in FamilyTalk Phase 1.
enum AppLanguage {
  english(
    code: 'en',
    label: 'English',
    nativeName: 'English',
    description: 'Primary language for family members in the United States and worldwide.',
  ),
  filipino(
    code: 'fil',
    label: 'Filipino / Tagalog',
    nativeName: 'Filipino / Tagalog',
    description: 'Wikang pambansa para sa pamilya sa Pilipinas.',
  ),
  hiligaynon(
    code: 'hil',
    label: 'Hiligaynon / Ilonggo',
    nativeName: 'Hiligaynon / Ilonggo',
    description: 'Hambalanon sang pamilya sa Western Visayas kag Mindanao.',
  );

  const AppLanguage({
    required this.code,
    required this.label,
    required this.nativeName,
    required this.description,
  });

  final String code;
  final String label;
  final String nativeName;
  final String description;

  static AppLanguage fromCode(String? code) {
    return AppLanguage.values.firstWhere(
      (lang) => lang.code == code,
      orElse: () => AppLanguage.english,
    );
  }
}
