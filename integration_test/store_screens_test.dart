// Store and website screenshots: fills a demo pet shop and opens the main
// screens. Run by .github/workflows/screenshots.yml with
// --dart-define=SHOT_LANG=en or ar.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pet_shop_manager/app_state.dart';
import 'package:pet_shop_manager/db.dart';
import 'package:pet_shop_manager/device.dart';
import 'package:pet_shop_manager/main.dart';
import 'package:pet_shop_manager/update_check.dart';

import 'demo_seed.dart';
import 'shot_list.dart';

const lang = String.fromEnvironment('SHOT_LANG', defaultValue: 'en');

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('store screens $lang', (t) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/store_shots_$lang.db');
    if (f.existsSync()) f.deleteSync();
    Db.overridePath = f.path;
    Device.overrideDir = dir.path;
    await Device.load();
    await app.load();
    final demo = await seedDemo(lang);

    await t.pumpWidget(const PetShopApp());
    await binding.convertFlutterSurfaceToImage();

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 150));
      }
    }

    var n = 0;
    Future<void> shot(String name) async {
      await settle();
      n++;
      await binding.takeScreenshot('${lang}_${n.toString().padLeft(2, '0')}_$name');
    }

    Future<void> home() async {
      navKey.currentState?.popUntil((r) => r.isFirst);
      await settle();
    }

    Future<void> push(Widget w) async {
      navKey.currentState?.push(MaterialPageRoute(builder: (_) => w));
      await settle();
    }

    for (final (name, screen) in shotList(demo)) {
      if (screen != null) await push(screen());
      await shot(name);
      await home();
    }
  });
}
