import 'package:jujuba_svg/core/commander/command_result.dart';
import 'package:test/test.dart';

void main() {
  group('CommandResult.fromJavaScriptResult', () {
    test('parses a result returned as plain JSON by WebKit', () {
      final result = CommandResult.fromJavaScriptResult(
        '{"jujuba":1,"ok":true,"id":"circle_1"}',
      );

      expect(
        result,
        isA<CommandSucceeded>().having((it) => it.id, 'id', 'circle_1'),
      );
    });

    test('unwraps the JSON encoding Android adds to a string result', () {
      final result = CommandResult.fromJavaScriptResult(
        r'"{\"jujuba\":1,\"ok\":true,\"id\":\"circle_1\"}"',
      );

      expect(
        result,
        isA<CommandSucceeded>().having((it) => it.id, 'id', 'circle_1'),
      );
    });

    test('parses a result already decoded to a map', () {
      final result = CommandResult.fromJavaScriptResult(<String, Object?>{
        'jujuba': 1,
        'ok': true,
        'id': 'circle_1',
      });

      expect(
        result,
        isA<CommandSucceeded>().having((it) => it.id, 'id', 'circle_1'),
      );
    });

    test('parses a node-not-found failure', () {
      final result = CommandResult.fromJavaScriptResult(
        '{"jujuba":1,"ok":false,"error":"NODE_NOT_FOUND","id":"missing"}',
      );

      expect(result, isA<CommandFailed>());
      final failure = result! as CommandFailed;
      expect(failure.reason, CommandFailureReason.nodeNotFound);
      expect(failure.code, 'NODE_NOT_FOUND');
      expect(failure.id, 'missing');
    });

    test('parses an svg-not-found failure without an id', () {
      final result = CommandResult.fromJavaScriptResult(
        '{"jujuba":1,"ok":false,"error":"SVG_NOT_FOUND"}',
      );

      final failure = result! as CommandFailed;
      expect(failure.reason, CommandFailureReason.svgNotFound);
      expect(failure.code, 'SVG_NOT_FOUND');
      expect(failure.id, isNull);
    });

    test('maps an unknown error code to unknown and keeps the code', () {
      final result = CommandResult.fromJavaScriptResult(
        '{"jujuba":1,"ok":false,"error":"SOMETHING_NEW","id":"circle_1"}',
      );

      final failure = result! as CommandFailed;
      expect(failure.reason, CommandFailureReason.unknown);
      expect(failure.code, 'SOMETHING_NEW');
      expect(failure.id, 'circle_1');
    });

    test('returns null for a CustomCommand value', () {
      expect(CommandResult.fromJavaScriptResult('42'), isNull);
      expect(CommandResult.fromJavaScriptResult('not json'), isNull);
    });

    test('returns null for a CustomCommand value that looks like a result', () {
      expect(
        CommandResult.fromJavaScriptResult('{"ok":true,"id":"phantom"}'),
        isNull,
      );
      expect(
        CommandResult.fromJavaScriptResult(
          '{"ok":false,"error":"NODE_NOT_FOUND","id":"phantom"}',
        ),
        isNull,
      );
    });

    test('requires the jujuba discriminator to be the number one', () {
      expect(
        CommandResult.fromJavaScriptResult(
          '{"jujuba":2,"ok":true,"id":"circle_1"}',
        ),
        isNull,
      );
      expect(
        CommandResult.fromJavaScriptResult(
          '{"jujuba":"1","ok":true,"id":"circle_1"}',
        ),
        isNull,
      );
    });

    test('returns null for a payload that is not a result', () {
      expect(
        CommandResult.fromJavaScriptResult('{"jujuba":1,"id":"circle_1"}'),
        isNull,
      );
      expect(CommandResult.fromJavaScriptResult(''), isNull);
      expect(CommandResult.fromJavaScriptResult(null), isNull);
    });
  });
}
