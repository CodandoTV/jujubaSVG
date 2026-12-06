import 'package:jujuba_svg/core/commander/jujuba_commander.dart';
import 'package:jujuba_svg/core/commander/command.dart';
import 'package:jujuba_svg/model/node_coordinate.dart';
import 'package:test/test.dart';

void main() {
  late JujubaCommander commander;

  setUp(() {
    commander = JujubaCommander();
  });

  tearDown(() {
    commander.dispose();
  });

  test('should emit correct JS for UpdateBackgroundColor', () async {
    final command = UpdateBackgroundColor(
      id: 'node1',
      colorHex: '#FFFFFF',
    );

    expectLater(
      commander.stream,
      emits('updateBackgroundColor("node1","#FFFFFF");'),
    );

    commander.execute(command);
  });

  test('should emit correct JS for UpdateStrokeColor', () async {
    final command = UpdateStrokeColor(
      id: 'node2',
      colorHex: '#000000',
    );

    expectLater(
      commander.stream,
      emits('updateStrokeColor("node2","#000000");'),
    );

    commander.execute(command);
  });

  test('should emit correct JS for UpdateStrokeWidth', () async {
    final command = UpdateStrokeWidth(
      id: 'node3',
      widthInPx: 5,
    );

    expectLater(
      commander.stream,
      emits('updateStrokeWidth("node3",5);'),
    );

    commander.execute(command);
  });

  test('should emit correct JS for RemoveNode', () async {
    final command = RemoveNode(id: 'node4');

    expectLater(
      commander.stream,
      emits('removeNode("node4");'),
    );

    commander.execute(command);
  });

  test('should emit correct JS for UpdateRootBackgroundColor', () async {
    final command = UpdateRootBackgroundColor(colorInHex: '#ABCDEF');

    expectLater(
      commander.stream,
      emits('updateRootBackgroundColor("#ABCDEF");'),
    );

    commander.execute(command);
  });

  test('should emit correct JS for CustomComamnd', () async {
    final jsCode = "console.log('Hello world!');";
    final command = CustomCommand(jsCode: jsCode);

    expectLater(
      commander.stream,
      emits(jsCode),
    );

    commander.execute(command);
  });

  test('should emit correct JS for AddRoundedImage', () async {
    final command = AddRoundedImage(
      elementId: 'container',
      imageId: 'img1',
      imageUrl: 'http://example.com/image.png',
      widthInPx: 100,
      heightInPx: 200,
      elementPosition: NodeCoordinate(x: 50, y: 75),
    );

    expectLater(
      commander.stream,
      emits('addRoundedImage("container","img1","http://example.com/image.png",'
          '100,200,50.0,75.0);'),
    );

    commander.execute(command);
  });

  group('argument escaping', () {
    test('keeps a single quote inside the string literal', () async {
      final emitted = expectLater(
        commander.stream,
        emits('updateBackgroundColor("d\'oeste","#FFFFFF");'),
      );

      commander.execute(
        UpdateBackgroundColor(id: "d'oeste", colorHex: '#FFFFFF'),
      );

      await emitted;
    });

    test('escapes a backslash instead of starting an escape sequence', () async {
      final emitted = expectLater(
        commander.stream,
        emits(r'updateBackgroundColor("a\\b","#FFFFFF");'),
      );

      commander.execute(
        UpdateBackgroundColor(id: r'a\b', colorHex: '#FFFFFF'),
      );

      await emitted;
    });

    test('escapes a newline instead of breaking the statement', () async {
      final emitted = expectLater(
        commander.stream,
        emits(r'updateBackgroundColor("line\nbreak","#FFFFFF");'),
      );

      commander.execute(
        UpdateBackgroundColor(id: 'line\nbreak', colorHex: '#FFFFFF'),
      );

      await emitted;
    });

    test('escapes the line separators U+2028 and U+2029', () async {
      final emitted = expectLater(
        commander.stream,
        emits(r'updateBackgroundColor("a\u2028b\u2029c","#FFFFFF");'),
      );

      commander.execute(
        UpdateBackgroundColor(id: 'a\u2028b\u2029c', colorHex: '#FFFFFF'),
      );

      await emitted;
    });

    test('escapes a double quote inside the literal', () async {
      final emitted = expectLater(
        commander.stream,
        emits(r'updateBackgroundColor("he said \"hi\"","#FFFFFF");'),
      );

      commander.execute(
        UpdateBackgroundColor(id: 'he said "hi"', colorHex: '#FFFFFF'),
      );

      await emitted;
    });

    test('keeps a </script> payload inside the string literal', () async {
      final emitted = expectLater(
        commander.stream,
        emits('updateBackgroundColor("</script>","#FFFFFF");'),
      );

      commander.execute(
        UpdateBackgroundColor(id: '</script>', colorHex: '#FFFFFF'),
      );

      await emitted;
    });

    test('treats an injected payload as data, not code', () async {
      final emitted = expectLater(
        commander.stream,
        emits(r'''updateBackgroundColor("x');alert(1);//","#FFFFFF");'''),
      );

      commander.execute(
        UpdateBackgroundColor(id: "x');alert(1);//", colorHex: '#FFFFFF'),
      );

      await emitted;
    });

    test('escapes an image URL without breaking the call', () async {
      final emitted = expectLater(
        commander.stream,
        emits(
          r'''addRoundedImage("container","img1","https://example.com/it's.png",'''
          '10,20,0.0,0.0);',
        ),
      );

      commander.execute(
        AddRoundedImage(
          elementId: 'container',
          imageId: 'img1',
          imageUrl: "https://example.com/it's.png",
          widthInPx: 10,
          heightInPx: 20,
          elementPosition: const NodeCoordinate(x: 0, y: 0),
        ),
      );

      await emitted;
    });
  });

  group('dispose', () {
    test('closes the stream, so listeners receive a done event', () async {
      final done = expectLater(commander.stream, emitsDone);

      commander.dispose();

      await done;
    });

    test('delivers a command executed before dispose', () async {
      final emitted = expectLater(
        commander.stream,
        emits('updateBackgroundColor("node1","#FFFFFF");'),
      );

      commander.execute(
        UpdateBackgroundColor(id: 'node1', colorHex: '#FFFFFF'),
      );
      commander.dispose();

      await emitted;
    });

    test('throws a StateError when executing after dispose', () {
      commander.dispose();

      expect(
        () => commander.execute(
          UpdateBackgroundColor(id: 'node1', colorHex: '#FFFFFF'),
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'JujubaCommander has been disposed and can no longer execute '
                'commands.',
          ),
        ),
      );
    });

    test('can be called more than once', () async {
      final done = expectLater(commander.stream, emitsDone);

      commander.dispose();

      expect(commander.dispose, returnsNormally);
      await done;
    });
  });
}
