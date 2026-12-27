// Renders the store and website screenshots on the desktop, without an
// emulator: the demo shop from integration_test/demo_seed.dart, the app's
// real fonts, phone (1080 x 2340) and Windows (1920 x 1200) sizes, in
// English and Arabic. Run:
//   flutter test tool/screenshots/shots_test.dart --dart-define=SHOTS_OUT=/tmp/shots
// then python3 tool/screenshots_to_docs.py /tmp/shots
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pet_shop_manager/app_state.dart';
import 'package:pet_shop_manager/db.dart';
import 'package:pet_shop_manager/device.dart';
import 'package:pet_shop_manager/main.dart';
import 'package:pet_shop_manager/update_check.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../integration_test/demo_seed.dart';
import '../../integration_test/shot_list.dart';

const out = String.fromEnvironment('SHOTS_OUT', defaultValue: '/tmp/shots');

Future<void> loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    if (File(p).existsSync()) loader.addFont(Future.value(ByteData.sublistView(File(p).readAsBytesSync())));
  }
  await loader.load();
}

void main() {
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter';
  const emoji = '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf';

  setUpAll(() async {
    await initializeDateFormatting();
    // ignore: invalid_use_of_visible_for_testing_member
    PackageInfo.setMockInitialValues(
        appName: 'Quantum Pet Shop',
        packageName: 'pet_shop_manager',
        version: '1.0.0',
        buildNumber: '1',
        buildSignature: '');
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await loadFont('Cairo', ['assets/fonts/Cairo.ttf', emoji]);
    await loadFont('Lalezar', ['assets/fonts/Lalezar-Regular.ttf', 'assets/fonts/Cairo.ttf', emoji]);
    await loadFont('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
    await loadFont('NotoColorEmoji', [emoji]);
    Directory(out).createSync(recursive: true);
  });

  for (final lang in ['en', 'ar']) {
    for (final (device, size, ratio) in [
      ('phone', const Size(360, 780), 3.0),
      ('windows', const Size(1280, 800), 1.5)
    ]) {
      testWidgets('shots $lang $device', (t) async {
        // Tests draw shadows as black outlines unless told otherwise.
        debugDisableShadows = false;
        t.view.physicalSize = size * ratio;
        t.view.devicePixelRatio = ratio;
        addTearDown(t.view.reset);
        final key = GlobalKey();
        late Demo demo;
        await t.runAsync(() async {
          await Db.close();
          final dir = Directory.systemTemp.createTempSync('shots');
          Db.overridePath = '${dir.path}/shots_$lang.db';
          Device.overrideDir = dir.path;
          await Device.load();
          await app.load();
          demo = await seedDemo(lang);
          await t.pumpWidget(RepaintBoundary(key: key, child: const PetShopApp()));
        });
        Future<void> settle() async {
          for (var i = 0; i < 8; i++) {
            await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
            await t.pump(const Duration(milliseconds: 100));
          }
        }

        var n = 0;
        for (final (name, screen) in shotList(demo)) {
          if (screen != null) navKey.currentState!.push(MaterialPageRoute(builder: (_) => screen()));
          await settle();
          await t.pump(const Duration(seconds: 1));
          await settle();
          n++;
          final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await t.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: ratio);
            final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$out/${device}_${lang}_${n.toString().padLeft(2, '0')}_$name.png')
                .writeAsBytesSync(bytes!.buffer.asUint8List());
          });
          navKey.currentState!.popUntil((r) => r.isFirst);
          await settle();
        }
        expect(n, shotList(demo).length);
        debugDisableShadows = true;
      });
    }
  }
}
