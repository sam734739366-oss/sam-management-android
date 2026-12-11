/// أنواع المستندات العشرة في SAM v0.15.0 مع بادئات الترقيم وإشارة الحركة.
library;

class SamDocKind {
  const SamDocKind({
    required this.key,
    required this.ar,
    required this.prefix,
    required this.sign,
    required this.group,
    this.perLineWarehouse = false,
  });

  final String key;
  final String ar;
  final String prefix;

  /// +1 يزيد المخزون، -1 ينقصه، 0 حسب السطر (نقل / تسوية).
  final int sign;
  final String group;

  /// كل سطر يختار مخزنه (صرف/استلام/أذونات/تسوية).
  final bool perLineWarehouse;

  bool get isTrade => group == 'تجاري';
  bool get needsParty => key == 'sale' || key == 'purchase';
}

const List<SamDocKind> samDocKinds = [
  SamDocKind(
    key: 'purchase',
    ar: 'مشتريات',
    prefix: 'PUR',
    sign: 1,
    group: 'تجاري',
  ),
  SamDocKind(
    key: 'sale',
    ar: 'مبيعات',
    prefix: 'SAL',
    sign: -1,
    group: 'تجاري',
  ),
  SamDocKind(
    key: 'sale_return',
    ar: 'مرتجع مبيعات',
    prefix: 'SRT',
    sign: 1,
    group: 'تجاري',
  ),
  SamDocKind(
    key: 'purchase_return',
    ar: 'مرتجع مشتريات',
    prefix: 'PRT',
    sign: -1,
    group: 'تجاري',
  ),
  SamDocKind(
    key: 'transfer',
    ar: 'نقل بين المخازن',
    prefix: 'TRF',
    sign: 0,
    group: 'مستودع',
  ),
  SamDocKind(
    key: 'prod_receipt',
    ar: 'استلام المنتج التام',
    prefix: 'PRC',
    sign: 1,
    group: 'مستودع',
    perLineWarehouse: true,
  ),
  SamDocKind(
    key: 'prod_issue',
    ar: 'صرف خام إلى الإنتاج',
    prefix: 'PRI',
    sign: -1,
    group: 'مستودع',
    perLineWarehouse: true,
  ),
  SamDocKind(
    key: 'gate_in',
    ar: 'إذن إدخال',
    prefix: 'GIN',
    sign: 1,
    group: 'بوابة',
    perLineWarehouse: true,
  ),
  SamDocKind(
    key: 'gate_out',
    ar: 'إذن خروج',
    prefix: 'GOT',
    sign: -1,
    group: 'بوابة',
    perLineWarehouse: true,
  ),
  SamDocKind(
    key: 'adjustment',
    ar: 'تسوية جرد',
    prefix: 'ADJ',
    sign: 0,
    group: 'مستودع',
    perLineWarehouse: true,
  ),
  SamDocKind(
    key: 'tolling_in',
    ar: 'استلام خام عميل',
    prefix: 'TOL',
    sign: 1,
    group: 'مستودع',
    perLineWarehouse: true,
  ),
];

SamDocKind? samDocKindOf(String? key) {
  for (final kind in samDocKinds) {
    if (kind.key == key) return kind;
  }
  return null;
}

String samDocKindLabel(String? key) {
  if (key == 'opening') return 'رصيد افتتاحي';
  if (key == 'issue') return 'صرف إنتاج (سجل قديم)';
  if (key == 'receipt') return 'استلام إنتاج (سجل قديم)';
  if (key == 'bags') return 'أكياس مستخدمة';
  if (key == 'tolling_out') return 'إصدار نفخ للغير';
  if (key == 'scrap') return 'هدر نفخ للغير';
  return samDocKindOf(key)?.ar ?? (key ?? '');
}

String samBucketLabel(String? bucket) => bucket == 'defect' ? 'تالف' : 'سليم';
