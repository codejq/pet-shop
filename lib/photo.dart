import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import 'app_state.dart';

/// Pet photos are kept small (a 480 px JPEG, about 40 KB) inside the
/// database, so backups and the shop server carry them too.
const photoSide = 480;

/// Shrinks [bytes] (any picture) to a [photoSide] px JPEG, as base64.
/// Returns null if they are not a picture.
String? shrinkPhoto(Uint8List bytes) {
  final image = img.decodeImage(bytes);
  if (image == null) return null;
  final oriented = img.bakeOrientation(image);
  final big = oriented.width > oriented.height ? oriented.width : oriented.height;
  final out = big <= photoSide
      ? oriented
      : img.copyResize(oriented,
          width: oriented.width >= oriented.height ? photoSide : null,
          height: oriented.height > oriented.width ? photoSide : null,
          interpolation: img.Interpolation.average);
  return base64.encode(img.encodeJpg(out, quality: 82));
}

bool get _phone => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// Takes a photo with the camera or picks one from the gallery (phones),
/// or picks a picture file (computers). Returns base64 JPEG or null.
Future<String?> pickPhoto(BuildContext context) async {
  Uint8List? bytes;
  if (_phone) {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_rounded),
            title: Text(tr('take_photo')),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_rounded),
            title: Text(tr('choose_photo')),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ]),
      ),
    );
    if (source == null) return null;
    final f = await ImagePicker().pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 90);
    if (f == null) return null;
    bytes = await f.readAsBytes();
  } else {
    final r = await FilePicker.pickFiles(type: FileType.image);
    final file = r.firstOrNull;
    if (file == null) return null;
    bytes = file.path == null ? null : await File(file.path!).readAsBytes();
  }
  if (bytes == null) return null;
  return compute(shrinkPhoto, bytes);
}
