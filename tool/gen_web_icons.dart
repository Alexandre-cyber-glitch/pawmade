// Génère les icônes de la version web (écran d'accueil iPhone, onglet).
//   dart run tool/gen_web_icons.dart
// Une patte crème sur fond caramel, sans transparence : iOS arrondit les
// coins lui-même, et la patte reste dans la "zone sûre" des icônes maskable.
import 'dart:io';

import 'package:image/image.dart' as img;

final caramel = img.ColorRgb8(0xB5, 0x8A, 0x62);
final cream = img.ColorRgb8(0xFA, 0xF7, 0xF2);

/// Dessin sur un carré de 1 × 1 (coordonnées relatives), mis à l'échelle.
img.Image paw(int size) {
  // Dessiné 4× plus grand puis réduit : bords lisses.
  final s = size * 4;
  final image = img.Image(width: s, height: s);
  img.fill(image, color: caramel);

  void circle(double x, double y, double r) => img.fillCircle(
    image,
    x: (x * s).round(),
    y: (y * s).round(),
    radius: (r * s).round(),
    color: cream,
  );

  // Coussinet principal : trois cercles qui se chevauchent.
  circle(0.50, 0.63, 0.135);
  circle(0.40, 0.67, 0.10);
  circle(0.60, 0.67, 0.10);
  // Quatre doigts.
  circle(0.28, 0.47, 0.065);
  circle(0.41, 0.36, 0.07);
  circle(0.59, 0.36, 0.07);
  circle(0.72, 0.47, 0.065);

  return img.copyResize(
    image,
    width: size,
    height: size,
    interpolation: img.Interpolation.average,
  );
}

void main() {
  final targets = {
    'web/icons/Icon-192.png': 192,
    'web/icons/Icon-512.png': 512,
    'web/icons/Icon-maskable-192.png': 192,
    'web/icons/Icon-maskable-512.png': 512,
    'web/icons/apple-touch-icon.png': 180,
    'web/favicon.png': 64,
  };
  targets.forEach((path, size) {
    File(path).writeAsBytesSync(img.encodePng(paw(size)));
    stdout.writeln('$path ($size px)');
  });
}
