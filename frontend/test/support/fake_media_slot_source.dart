import 'dart:io';

import 'package:azm_app/core/media/media_selection.dart';
import 'package:azm_app/core/media/media_slot_source.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/ui/azm_media_slot.dart';

/// A slot source that answers from a table and counts its reads.
class FakeMediaSlotSource extends MediaSlotSource {
  FakeMediaSlotSource(this.table);

  final Map<String, List<MediaSlotFile>> table;
  final List<(AzmMediaSubject, List<String>)> reads =
      <(AzmMediaSubject, List<String>)>[];
  final List<String> signed = <String>[];
  bool offline = false;

  @override
  Future<Map<String, List<MediaSlotFile>>> fetchSlots(
    AzmMediaSubject subject,
    List<String> ids,
  ) async {
    reads.add((subject, List<String>.of(ids)));
    if (offline) throw const SocketException('offline');
    return <String, List<MediaSlotFile>>{
      for (final id in ids) id: table[id] ?? const <MediaSlotFile>[],
    };
  }

  @override
  Future<String> signedUrl(String objectPath) async {
    if (offline) throw const SocketException('offline');
    signed.add(objectPath);
    return 'https://signed.example/$objectPath';
  }
}

/// MEDIA1 goldens: every subject asking for [role] has one bound neutral
/// file (a stand-in for a real photo), so the resolved layout renders.
class AnyRoleMediaSlotSource extends MediaSlotSource {
  const AnyRoleMediaSlotSource(this.role);

  final String role;

  @override
  Future<Map<String, List<MediaSlotFile>>> fetchSlots(
    AzmMediaSubject subject,
    List<String> ids,
  ) async => <String, List<MediaSlotFile>>{
    for (final id in ids)
      id: <MediaSlotFile>[
        MediaSlotFile(
          variant: ModelVariant.neutral,
          role: role,
          objectPath: 'golden/${subject.name}/$id/$role-v01.webp',
          kind: MediaKind.image,
        ),
      ],
  };

  @override
  Future<String> signedUrl(String objectPath) async =>
      'https://golden.invalid/$objectPath';
}
