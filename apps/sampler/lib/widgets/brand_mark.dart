import 'package:material_ui/material_ui.dart';

import 'xmas_decor.dart';

/// Noel brand ornament that replaces the medieval quatrefoil after the
/// wordmark: a vector holly sprig with dark-green leaves and red berries.
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.width = 68,
    this.height = 30,
    this.color = const Color(0xFFF7EFDD),
  });

  final double width;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return HollySprig(width: width, height: height);
  }
}
