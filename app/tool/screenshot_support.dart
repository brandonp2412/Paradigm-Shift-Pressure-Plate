import 'dart:io';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

class Profile {
  const Profile(
    this.width,
    this.height,
    this.scale,
    this.label, {
    this.statusBar = true,
    this.existingInset = false,
  });
  final int width, height;
  final double scale;
  final String label;
  final bool statusBar, existingInset;
  int get appHeight => height - (statusBar && !existingInset ? 24 : 0);
  int get pixelWidth => (width * scale).round();
  int get pixelHeight => (height * scale).round();
}

const appName = "Pressure Plate";
const profiles = {
  "phoneScreenshots": Profile(
    450,
    800,
    2.4,
    "Phone",
    statusBar: true,
    existingInset: false,
  ),
};
const List<String> storeProfiles = ["phoneScreenshots"];
const List<String> storeFiles = [
  "overview.png",
  "availability.png",
  "controls.png",
];
const List<String> fullFiles = [];
const List<String> storeNames = [];
const Map<String, String> locales = {"en": "en-US"};
const Map<String, String> themes = {};
const Map<String, Map<String, String>> sceneGroups = {};
const localized = false;
const catalogue = false;
const cameraSupported = false;
Set<String> expectedNames(
  String theme,
  String profile,
  String locale,
  List<String> states,
  bool camera,
) {
  if (camera) return {for (var i = 1; i <= 4; i++) '${i}_en-US.png'};
  if (theme == 'store') {
    return localized
        ? {for (var i = 1; i <= 8; i++) '${i}_${locales[locale]}.png'}
        : storeFiles.toSet();
  }
  if (catalogue) {
    return {
      for (final group in sceneGroups.values)
        for (final scene in group.keys)
          if (scene != 'full-screen-board' || profile == 'phoneScreenshots')
            '$scene.png',
    };
  }
  if (states.isNotEmpty) return {for (final state in states) 'full-$state.png'};
  return fullFiles.toSet();
}

Directory captureDirectory(Directory root, String theme, String profile) =>
    Directory(
      p.join(
        root.path,
        theme == 'store' || catalogue
            ? ''
            : localized || theme != 'dark'
            ? p.join('full', theme)
            : 'full',
        profile,
      ),
    );
void validatePng(List<int> bytes, Profile profile) {
  if (bytes.length < 26 ||
      bytes.length > 8 * 1024 * 1024 ||
      !const [
        137,
        80,
        78,
        71,
        13,
        10,
        26,
        10,
      ].asMap().entries.every((e) => bytes[e.key] == e.value)) {
    throw FormatException('Invalid PNG or file size');
  }
  final header = ByteData.sublistView(Uint8List.fromList(bytes.sublist(0, 26)));
  if (header.getUint32(16) != profile.pixelWidth ||
      header.getUint32(20) != profile.pixelHeight ||
      bytes[24] != 8 ||
      bytes[25] != 2) {
    throw FormatException(
      'Invalid screenshot dimensions or RGB format: ${header.getUint32(16)}x${header.getUint32(20)}',
    );
  }
}

List<int> finishScreenshot(List<int> bytes, Profile profile) {
  final app = img.decodePng(Uint8List.fromList(bytes));
  if (app == null) throw const FormatException('Invalid browser PNG');
  final offset = profile.pixelHeight - app.height;
  final barHeight = profile.existingInset
      ? (24 * profile.scale).round()
      : offset;
  if (app.width != profile.pixelWidth ||
      (offset -
                  (profile.statusBar && !profile.existingInset
                      ? 24 * profile.scale
                      : 0))
              .abs() >
          1) {
    throw StateError(
      'Wrong browser viewport: ${app.width}x${app.height}, expected ${profile.pixelWidth}x${(profile.appHeight * profile.scale).round()}',
    );
  }
  final result = img.Image(
    width: profile.pixelWidth,
    height: profile.pixelHeight,
    numChannels: 3,
  );
  img.compositeImage(result, app, dstY: offset);
  if (profile.statusBar) {
    final pixel = app.getPixel(0, profile.existingInset ? barHeight - 1 : 0);
    final bg = img.ColorRgb8(pixel.r.toInt(), pixel.g.toInt(), pixel.b.toInt());
    final fg = pixel.r * .299 + pixel.g * .587 + pixel.b * .114 > 150
        ? img.ColorRgb8(32, 33, 36)
        : img.ColorRgb8(241, 243, 244);
    // Draw at 2x logical resolution and scale to the actual device pixels.
    final bar = img.Image(width: profile.width * 2, height: 48, numChannels: 3);
    img.fill(bar, color: bg);
    img.drawString(bar, '9:41', font: img.arial24, x: 32, y: 10, color: fg);
    final right = bar.width - 32;
    img.drawString(
      bar,
      '100%',
      font: img.arial24,
      x: right - 62,
      y: 10,
      color: fg,
    );
    final battery = right - 88;
    img.fillRect(
      bar,
      x1: battery + 6,
      y1: 8,
      x2: battery + 13,
      y2: 11,
      color: fg,
    );
    img.fillRect(
      bar,
      x1: battery + 2,
      y1: 12,
      x2: battery + 17,
      y2: 36,
      color: fg,
      radius: 3,
    );
    img.fillPolygon(
      bar,
      vertices: [
        img.Point(battery - 36, 36),
        img.Point(battery - 10, 10),
        img.Point(battery - 10, 36),
      ],
      color: fg,
    );
    img.fillPolygon(
      bar,
      vertices: [
        img.Point(battery - 76, 17),
        img.Point(battery - 68, 11),
        img.Point(battery - 52, 11),
        img.Point(battery - 44, 17),
        img.Point(battery - 60, 36),
      ],
      color: fg,
    );
    img.compositeImage(
      result,
      img.copyResize(
        bar,
        width: result.width,
        height: barHeight,
        interpolation: img.Interpolation.average,
      ),
    );
  }
  final encoded = img.encodePng(result);
  validatePng(encoded, profile);
  return encoded;
}
