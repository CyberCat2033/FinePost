import 'package:finepost_storage/finepost_storage.dart';
import 'package:test/test.dart';

void main() {
  test('storage skeleton exports stage marker', () {
    expect(storageAdapterStage, equals('stage1-skeleton'));
  });
}
