import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pet_shop_manager/strings.dart';

/// Every key the code passes to tr() as a literal, including both sides of
/// a condition, has an English and an Arabic text.
void main() {
  test('every literal key has English and Arabic', () {
    final keys = S.keys.toSet();
    final missing = <String>{};
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.endsWith('strings.dart')) continue;
      final t = f.readAsStringSync();
      for (final m in RegExp(r'\b(?:tr|t|tt)\(').allMatches(t)) {
        var depth = 1, j = m.end;
        while (j < t.length && depth > 0) {
          if (t[j] == '(') depth++;
          if (t[j] == ')') depth--;
          j++;
        }
        final inner = t.substring(m.end, j - 1);
        if (inner.length > 200) continue;
        for (final k in RegExp(r"'([a-z][a-z0-9_]*)'").allMatches(inner)) {
          if (!keys.contains(k.group(1))) missing.add('${k.group(1)} (${f.path})');
        }
      }
    }
    // Map lookups inside tr(), not keys.
    missing.removeWhere(
        (m) => m.startsWith('k ') || m.startsWith('type ') || m.startsWith('label ') || m.startsWith('approval '));
    expect(missing, isEmpty);
    for (final k in keys) {
      expect(S.t('ar', k), isNot(''), reason: k);
    }
  });
}
