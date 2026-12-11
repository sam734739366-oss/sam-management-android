/// نتيجة تقرير جاهزة للعرض والطباعة والنسخ.
class ReportResult {
  const ReportResult({
    required this.title,
    required this.columns,
    required this.rows,
    this.totals = const {},
    this.note = '',
    this.landscape = false,
  });

  final String title;
  final List<String> columns;
  final List<List<String>> rows;

  /// تسمية -> قيمة تظهر أسفل الجدول.
  final Map<String, String> totals;
  final String note;
  final bool landscape;

  bool get isEmpty => rows.isEmpty;
}
