import 'package:finepost_storage/finepost_storage.dart';
import 'package:test/test.dart';

void main() {
  test('storage adapter exports stage marker', () {
    expect(storageAdapterStage, equals('stage3-sqlite-vault'));
  });
}
