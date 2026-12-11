import 'dart:convert';
import 'dart:typed_data';

import 'package:arabic_reshaper/arabic_reshaper.dart';
import 'package:bidi/bidi.dart' as bidi;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../db/inventory_db.dart';
import '../models/report_result.dart';

/// خدمة الطباعة: تُخرج PDF عربياً (بعد إعادة تشكيل الحروف وترتيب الاتجاه)
/// وتفتح نافذة الطباعة/المشاركة في أندرويد.
abstract final class PrintService {
  static pw.Font? _regular;
  static pw.Font? _bold;

  static Future<void> _loadFonts() async {
    if (_regular != null && _bold != null) return;
    final regular = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    final bold = await rootBundle.load('assets/fonts/Amiri-Bold.ttf');
    _regular = pw.Font.ttf(regular);
    _bold = pw.Font.ttf(bold);
  }

  /// إعادة تشكيل العربية ثم تحويلها إلى الترتيب المرئي المناسب لـ PDF.
  static String ar(String text) {
    if (text.trim().isEmpty) return '';
    try {
      final reshaped = ArabicReshaper.instance.reshape(text);
      return String.fromCharCodes(bidi.logicalToVisual(reshaped));
    } catch (_) {
      return text;
    }
  }

  static pw.TextStyle get _normal => pw.TextStyle(font: _regular, fontSize: 10);

  static pw.TextStyle get _small => pw.TextStyle(font: _regular, fontSize: 7.5);

  static pw.TextStyle get _titleStyle =>
      pw.TextStyle(font: _bold, fontSize: 18, fontWeight: pw.FontWeight.bold);

  static Future<String> _companyName() async {
    final name = await InventoryDb.instance.getSetting('company_name');
    return name.trim().isEmpty ? 'نظام إدارة المخازن SAM' : name.trim();
  }

  static Future<void> printDocument(
    Map<String, Object?> doc, {
    bool permit = false,
    int? warehouseId,
  }) async {
    await _loadFonts();
    final company = await _companyName();
    final currency = await InventoryDb.instance.getSetting('currency');
    final lines = <Map<String, Object?>>[];
    for (final raw in (doc['lines'] as List? ?? const [])) {
      if (raw is! Map) continue;
      final line = Map<String, Object?>.from(raw);
      if (warehouseId != null &&
          (line['warehouse_id'] as num?)?.toInt() != warehouseId) {
        continue;
      }
      lines.add(line);
    }
    final groups = <int?, List<Map<String, Object?>>>{};
    for (final line in lines) {
      final key = (line['warehouse_id'] as num?)?.toInt();
      groups.putIfAbsent(key, () => []).add(line);
    }
    if (!permit) {
      groups
        ..clear()
        ..[null] = lines;
    }

    final pdf = pw.Document();
    for (final entry in groups.entries) {
      final groupLines = entry.value;
      final warehouseName = groupLines.isEmpty
          ? '${doc['warehouseName'] ?? ''}'
          : '${groupLines.first['warehouseName'] ?? doc['warehouseName'] ?? ''}';
      final total = groupLines.fold<int>(
        0,
        (sum, line) => sum + ((line['pieces'] as num?)?.toInt() ?? 0),
      );
      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(28),
          textDirection: pw.TextDirection.rtl,
          header: (context) => _header(
            company,
            permit ? 'تصريح حركة مخزنية' : '${doc['kindAr'] ?? 'مستند'}',
          ),
          footer: (context) => _footer(context),
          build: (context) => [
            pw.SizedBox(height: 6),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  ar('رقم المستند: ${doc['doc_no'] ?? ''}'),
                  style: _normal,
                ),
                pw.Text(
                  ar('التاريخ: ${doc['doc_date'] ?? ''}'),
                  style: _normal,
                ),
              ],
            ),
            if ('${doc['external_no'] ?? ''}'.trim().isNotEmpty)
              pw.Text(
                ar('الرقم الخارجي: ${doc['external_no']}'),
                style: _normal,
              ),
            if ('${doc['partyName'] ?? ''}'.trim().isNotEmpty)
              pw.Text(ar('الطرف: ${doc['partyName']}'), style: _normal),
            pw.Text(ar('المخزن: $warehouseName'), style: _normal),
            if ('${doc['destWarehouseName'] ?? ''}'.trim().isNotEmpty)
              pw.Text(
                ar('إلى مخزن: ${doc['destWarehouseName']}'),
                style: _normal,
              ),
            if ('${doc['batchNo'] ?? ''}'.trim().isNotEmpty)
              pw.Text(ar('دفعة العميل: ${doc['batchNo']}'), style: _normal),
            if ('${doc['invoice_value'] ?? ''}'.trim().isNotEmpty)
              pw.Text(
                ar('قيمة الفاتورة: ${doc['invoice_value']} $currency'),
                style: _normal,
              ),
            if ('${doc['blowing_fee'] ?? ''}'.trim().isNotEmpty)
              pw.Text(
                ar('أجرة النفخ: ${doc['blowing_fee']} $currency'),
                style: _normal,
              ),
            pw.SizedBox(height: 10),
            pw.TableHelper.fromTextArray(
              headers: [
                ar('#'),
                ar('الصنف'),
                ar('الوحدة'),
                ar('الحالة'),
                ar('الكمية'),
                ar('كراتين'),
                ar('أكياس'),
                ar('ملاحظات'),
              ],
              data: [
                for (var i = 0; i < groupLines.length; i++)
                  [
                    '${i + 1}',
                    ar('${groupLines[i]['itemName'] ?? ''}'),
                    ar('${groupLines[i]['baseUnit'] ?? ''}'.toString()),
                    ar(
                      (groupLines[i]['bucket'] ?? 'good') == 'defect'
                          ? 'تالف'
                          : 'سليم',
                    ),
                    '${groupLines[i]['pieces'] ?? 0}',
                    '${groupLines[i]['cartons'] ?? 0}',
                    '${groupLines[i]['bags'] ?? 0}',
                    ar('${groupLines[i]['note'] ?? ''}'),
                  ],
              ],
              headerStyle: pw.TextStyle(
                font: _bold,
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
              ),
              cellStyle: _small,
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
              ),
              border: pw.TableBorder.all(width: .4),
              cellAlignment: pw.Alignment.centerRight,
              headerAlignment: pw.Alignment.center,
              columnWidths: {
                0: const pw.FixedColumnWidth(24),
                1: const pw.FlexColumnWidth(3),
                2: const pw.FixedColumnWidth(45),
                3: const pw.FixedColumnWidth(42),
                4: const pw.FixedColumnWidth(45),
                5: const pw.FixedColumnWidth(40),
                6: const pw.FixedColumnWidth(40),
                7: const pw.FlexColumnWidth(2),
              },
            ),
            pw.SizedBox(height: 6),
            pw.Align(
              alignment: pw.Alignment.centerLeft,
              child: pw.Text(ar('إجمالي القطع: $total'), style: _normal),
            ),
            if ('${doc['notes'] ?? ''}'.trim().isNotEmpty)
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 6),
                child: pw.Text(ar('ملاحظات: ${doc['notes']}'), style: _normal),
              ),
            pw.SizedBox(height: 28),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(ar('المستلم: ................'), style: _normal),
                pw.Text(ar('أمين المخزن: ................'), style: _normal),
                pw.Text(ar('المدير: ................'), style: _normal),
              ],
            ),
          ],
        ),
      );
    }
    await Printing.layoutPdf(
      onLayout: (format) => pdf.save(),
      name: '${doc['doc_no'] ?? 'document'}.pdf',
    );
  }

  static pw.Widget _header(String company, String title) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(ar(company), style: _titleStyle),
            pw.Text(ar('نظام SAM'), style: _normal),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.Center(child: pw.Text(ar(title), style: _titleStyle)),
        pw.Divider(color: PdfColors.grey500),
      ],
    );
  }

  static pw.Widget _footer(pw.Context context) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          ar('صفحة ${context.pageNumber} من ${context.pagesCount}'),
          style: _small,
        ),
        pw.Text(ar('طُبع من نظام إدارة المخازن SAM'), style: _small),
      ],
    );
  }

  static Future<void> printReport(ReportResult report) async {
    await _loadFonts();
    final company = await _companyName();
    final pdf = pw.Document();
    final font = report.rows.length > 40 ? 6.5 : 8.0;
    final cellStyle = pw.TextStyle(font: _regular, fontSize: font);
    pdf.addPage(
      pw.MultiPage(
        pageFormat: report.landscape
            ? PdfPageFormat.a4.landscape
            : PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        textDirection: pw.TextDirection.rtl,
        header: (context) => _header(company, report.title),
        footer: (context) => _footer(context),
        build: (context) => [
          if (report.note.trim().isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Text(ar(report.note), style: _normal),
            ),
          pw.TableHelper.fromTextArray(
            headers: report.columns.map(ar).toList(),
            data: [
              for (final row in report.rows) [for (final cell in row) ar(cell)],
            ],
            headerStyle: pw.TextStyle(
              font: _bold,
              fontSize: font + 1,
              fontWeight: pw.FontWeight.bold,
            ),
            cellStyle: cellStyle,
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            border: pw.TableBorder.all(width: .3),
            cellAlignment: pw.Alignment.centerRight,
            headerAlignment: pw.Alignment.center,
          ),
          if (report.totals.isNotEmpty) ...[
            pw.SizedBox(height: 8),
            pw.Wrap(
              spacing: 18,
              runSpacing: 4,
              children: [
                for (final entry in report.totals.entries)
                  pw.Text(
                    ar('${entry.key}: ${entry.value}'),
                    style: pw.TextStyle(
                      font: _bold,
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
    await Printing.layoutPdf(
      onLayout: (format) => pdf.save(),
      name: '${report.title}.pdf',
    );
  }

  static Future<void> printTemplate(Map<String, Object?> template) async {
    await _loadFonts();
    final company = await _companyName();
    final columns = <String>[];
    final rawColumns = template['columns_json'];
    if (rawColumns is String && rawColumns.trim().isNotEmpty) {
      try {
        final decoded = List<dynamic>.from(jsonDecode(rawColumns) as List);
        columns.addAll(decoded.map((e) => e.toString()));
      } catch (_) {}
    }
    if (columns.isEmpty) {
      columns.addAll(const ['م', 'البيان', 'الوحدة', 'الكمية', 'ملاحظات']);
    }
    final rowCount = (template['row_count'] as num?)?.toInt() ?? 8;
    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: (template['landscape'] as num?)?.toInt() == 1
            ? PdfPageFormat.a4.landscape
            : PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        textDirection: pw.TextDirection.rtl,
        header: (context) => _header(
          company,
          '${template['title'] ?? template['name'] ?? 'نموذج طباعة'}',
        ),
        footer: (context) => _footer(context),
        build: (context) => [
          if ('${template['subtitle'] ?? ''}'.trim().isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Text(ar('${template['subtitle']}'), style: _normal),
            ),
          pw.TableHelper.fromTextArray(
            headers: columns.map(ar).toList(),
            data: [
              for (var i = 0; i < rowCount; i++) [for (final _ in columns) ''],
            ],
            headerStyle: pw.TextStyle(
              font: _bold,
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
            ),
            cellStyle: pw.TextStyle(font: _regular, fontSize: 9),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            border: pw.TableBorder.all(width: .4),
            cellAlignment: pw.Alignment.centerRight,
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 4,
              vertical: 10,
            ),
          ),
          pw.SizedBox(height: 24),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(ar('التوقيع: ................'), style: _normal),
              pw.Text(ar('الختم: ................'), style: _normal),
            ],
          ),
        ],
      ),
    );
    await Printing.layoutPdf(
      onLayout: (format) => pdf.save(),
      name: '${template['name'] ?? 'template'}.pdf',
    );
  }

  static Future<Uint8List?> exportDocumentPdf(Map<String, Object?> doc) async {
    await _loadFonts();
    final company = await _companyName();
    final pdf = pw.Document();
    final lines = List<Map<String, Object?>>.from(
      ((doc['lines'] as List?) ?? const []).whereType<Map>().map(
        (e) => Map<String, Object?>.from(e),
      ),
    );
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        textDirection: pw.TextDirection.rtl,
        header: (context) => _header(company, '${doc['kindAr'] ?? 'مستند'}'),
        footer: (context) => _footer(context),
        build: (context) => [
          pw.Text(ar('رقم المستند: ${doc['doc_no'] ?? ''}'), style: _normal),
          pw.Text(ar('التاريخ: ${doc['doc_date'] ?? ''}'), style: _normal),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headers: [
              '#',
              'الصنف',
              'الوحدة',
              'الحالة',
              'الكمية',
            ].map(ar).toList(),
            data: [
              for (var i = 0; i < lines.length; i++)
                [
                  '${i + 1}',
                  ar((lines[i]['itemName'] ?? '').toString()),
                  ar('${lines[i]['baseUnit'] ?? ''}'.toString()),
                  ar(
                    (lines[i]['bucket'] ?? 'good') == 'defect'
                        ? 'تالف'
                        : 'سليم',
                  ),
                  '${lines[i]['pieces'] ?? 0}',
                ],
            ],
            headerStyle: pw.TextStyle(
              font: _bold,
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
            ),
            cellStyle: _small,
            border: pw.TableBorder.all(width: .4),
            cellAlignment: pw.Alignment.centerRight,
          ),
        ],
      ),
    );
    return pdf.save();
  }
}
