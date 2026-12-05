import 'package:azm_app/core/ids/client_ids.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a client id is a canonical version-4 UUID', () {
    for (var i = 0; i < 200; i++) {
      final id = ClientIds.newId();
      expect(ClientIds.canonicalUuid.hasMatch(id), isTrue, reason: id);
      expect(id[14], '4', reason: 'version nibble');
      expect('89ab'.contains(id[19]), isTrue, reason: 'RFC 4122 variant');
    }
  });

  test('ids do not repeat', () {
    final ids = <String>{for (var i = 0; i < 2000; i++) ClientIds.newId()};
    expect(ids, hasLength(2000));
  });
}
