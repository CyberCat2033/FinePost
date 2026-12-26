import 'package:finepost_platforms/finepost_platforms.dart';
import 'package:test/test.dart';

void main() {
  test('platforms skeleton exports stage marker', () {
    expect(platformsAdapterStage, equals('stage1-skeleton'));
  });
}
