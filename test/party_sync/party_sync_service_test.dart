import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:musify/services/party_sync/party_protocol.dart';
import 'package:musify/services/party_sync/party_sync_service.dart';

void main() {
  group('PartySyncService Integration', () {
    late PartySyncService service;

    setUp(() {
      service = PartySyncService.instance;
    });

    tearDown(() async {
      await service.leaveParty();
    });

    test('starts hosting and accepts client connection over WebSocket', () async {
      final hosted = await service.startHosting(customRoomName: 'Test Room');
      expect(hosted, isTrue);
      expect(service.isHost, isTrue);
      expect(service.currentRoom.value, isNotNull);
      expect(service.currentRoom.value!.name, 'Test Room');

      final port = service.currentRoom.value!.port;
      expect(port, greaterThan(0));

      // Connect a mock speaker client
      final clientSocket = await WebSocket.connect('ws://127.0.0.1:$port/party/ws');
      final receivedMessages = <PartyMessage>[];
      final welcomeCompleter = Completer<PartyMessage>();

      clientSocket.listen((data) {
        final msg = PartyMessage.tryDeserialize(data.toString());
        if (msg != null) {
          receivedMessages.add(msg);
          if (msg.type == PartyMessageType.welcome && !welcomeCompleter.isCompleted) {
            welcomeCompleter.complete(msg);
          }
          if (msg.type == PartyMessageType.reanchor || msg.type == PartyMessageType.seek) {
            clientSocket.add(
              const PartyMessage(
                type: PartyMessageType.ready,
                payload: {'status': 'ready', 'isReady': true},
              ).serialize(),
            );
          }
        }
      });

      // Send join
      const join = PartyMessage(
        type: PartyMessageType.join,
        payload: {
          'id': 'mock-speaker',
          'name': 'Mock iPhone',
          'platform': 'iOS',
          'ip': '127.0.0.1',
        },
      );
      clientSocket.add(join.serialize());

      // Wait for welcome
      final welcome = await welcomeCompleter.future.timeout(const Duration(seconds: 5));
      expect(welcome.type, PartyMessageType.welcome);

      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(service.connectedSpeakers.value, isNotEmpty);
      expect(service.connectedSpeakers.value.first.name, 'Mock iPhone');

      // Test Host Play broadcast
      service.coordinateHostPlay(positionMs: 500, leadTimeMs: 1000);
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(receivedMessages.any((m) => m.type == PartyMessageType.play), isTrue);

      // Test online song prepare does not share host's platform-specific streamUrl
      service.coordinateHostSongStart(
        {'ytid': 'abc123', 'title': 'Online Song', 'isOffline': false},
        streamUrl: 'https://host-ios-aac.example.com/audio.m4a',
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));

      final onlinePrepare = receivedMessages.lastWhere(
        (m) => m.type == PartyMessageType.prepare,
      );
      expect(onlinePrepare.payload['isHostStream'], isFalse);
      expect(onlinePrepare.payload['streamUrl'], isNull);

      // Test offline song prepare shares host HTTP streamUrl
      service.coordinateHostSongStart(
        {'ytid': 'off456', 'title': 'Offline Song', 'isOffline': true},
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));

      final offlinePrepare = receivedMessages.lastWhere(
        (m) => m.type == PartyMessageType.prepare,
      );
      expect(offlinePrepare.payload['isHostStream'], isTrue);
      expect(
        offlinePrepare.payload['streamUrl'].toString(),
        contains('/party/audio/off456'),
      );

      // Clean up client
      await clientSocket.close();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(service.connectedSpeakers.value, isEmpty);
    });
  });
}

