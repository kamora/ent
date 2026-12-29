import 'package:ent/ent.dart';
import 'package:test/test.dart';

// The warnings logged while [body] runs.
List<String> warnings(void Function() body) {
  final logged = <String>[];
  final previous = getConsoleFunction();
  setConsoleFunction((type, message, params) {
    if (type == 'warn') {
      logged.add(message);
    }
  });

  try {
    body();
  } finally {
    setConsoleFunction(previous);
  }

  return logged;
}

// A scene holding a static group at the origin, with a child one metre along x.
(Scene, Group, Object3D) setUpBranch(String name) {
  final scene = Scene();
  final group = Group()
    ..name = name
    ..static = true;
  final child = Object3D()
    ..name = '$name child'
    ..position.x = 1;
  scene.add(group..add(child));
  return (scene, group, child);
}

void main() {
  group('Object3D.static', () {
    test('a static branch is walked at its first update, then only after refresh', () {
      final (scene, group, child) = setUpBranch('walked');
      scene.updateMatrixWorld();
      expect(child.matrixWorld.elements[12], 1);

      group.position.x = 5;
      warnings(scene.updateMatrixWorld);
      expect(child.matrixWorld.elements[12], 1, reason: 'the change waits for refresh');

      group.refresh();
      scene.updateMatrixWorld();
      expect(child.matrixWorld.elements[12], 6);
    });

    test('refresh on any object of the branch walks the branch again', () {
      final (scene, _, child) = setUpBranch('deep');
      scene.updateMatrixWorld();

      child
        ..position.x = 3
        ..refresh();
      scene.updateMatrixWorld();
      expect(child.matrixWorld.elements[12], 3);
    });

    test('static objects inside a refreshed branch are walked again too', () {
      final (scene, group, child) = setUpBranch('nested');
      final leaf = Object3D()..position.x = 1;
      child
        ..static = true
        ..add(leaf);
      scene.updateMatrixWorld();
      expect(leaf.matrixWorld.elements[12], 2);

      group
        ..position.x = 10
        ..refresh();
      scene.updateMatrixWorld();
      expect(leaf.matrixWorld.elements[12], 12);
    });

    test('a branch stays where it was when an ancestor outside it moves, until refresh', () {
      final scene = Scene();
      final parent = Group();
      final still = Object3D()..static = true;
      scene.add(parent..add(still));
      scene.updateMatrixWorld();

      parent.position.x = 4;
      scene.updateMatrixWorld();
      expect(parent.matrixWorld.elements[12], 4);
      expect(still.matrixWorld.elements[12], 0);

      still.refresh();
      scene.updateMatrixWorld();
      expect(still.matrixWorld.elements[12], 4);
    });

    test('an object made static is walked once more, and one made dynamic again every time', () {
      final scene = Scene();
      final object = Object3D();
      scene.add(object);
      scene.updateMatrixWorld();

      object
        ..position.x = 2
        ..static = true;
      scene.updateMatrixWorld();
      expect(object.matrixWorld.elements[12], 2, reason: 'walked once as it turned static');

      object
        ..static = false
        ..position.x = 3;
      scene.updateMatrixWorld();
      expect(object.matrixWorld.elements[12], 3);
    });

    test('switching static off and on again applies what changed meanwhile', () {
      final scene = Scene();
      final object = Object3D()..static = true;
      scene.add(object);
      scene.updateMatrixWorld();

      object
        ..position.x = 2
        ..static = false
        ..static = true;
      scene.updateMatrixWorld();
      expect(object.matrixWorld.elements[12], 2);
    });

    test('an object added to a static branch waits for refresh', () {
      final (scene, group, _) = setUpBranch('added');
      scene.updateMatrixWorld();

      final added = Object3D()..position.x = 7;
      group.add(added);
      warnings(scene.updateMatrixWorld);
      expect(added.matrixWorld.elements[12], 0);

      added.refresh();
      scene.updateMatrixWorld();
      expect(added.matrixWorld.elements[12], 7);
    });

    test('debug builds warn, once, about a change in a static branch left without refresh', () {
      final (scene, _, child) = setUpBranch('forgotten');
      expect(warnings(scene.updateMatrixWorld), isEmpty);

      child.rotation.y = 1;
      final logged = warnings(() {
        scene.updateMatrixWorld();
        scene.updateMatrixWorld();
      });
      expect(logged, [contains('"forgotten child" (Object3D) changed in a static branch without refresh()')]);

      child.refresh();
      expect(warnings(scene.updateMatrixWorld), isEmpty);
    });

    test('debug builds warn about hiding an object or adding one without refresh', () {
      final (scene, group, child) = setUpBranch('shown');
      scene.updateMatrixWorld();

      child.visible = false;
      expect(warnings(scene.updateMatrixWorld), [contains('"shown child"')]);

      group.refresh();
      scene.updateMatrixWorld();
      group.add(Object3D());
      expect(warnings(scene.updateMatrixWorld), [contains('"shown"')]);
    });

    test('animation tracks that target a static branch are not applied, with a warning', () {
      final (scene, _, child) = setUpBranch('animated');
      final moving = Object3D()..name = 'moving';
      scene.add(moving);
      final clip = AnimationClip('slide', 1, [
        VectorKeyframeTrack('animated child.position', [0, 1], [0, 0, 0, 2, 0, 0]),
        VectorKeyframeTrack('moving.position', [0, 1], [0, 0, 0, 2, 0, 0]),
      ]);
      final mixer = AnimationMixer(scene);

      final logged = warnings(() {
        mixer.clipAction(clip)!.play();
        mixer.update(0.5);
      });
      expect(logged, [contains('"animated child" is in a static branch; the track animated child.position')]);
      expect(child.position.x, 1);
      expect(moving.position.x, 1, reason: 'the track outside it is applied');
    });

    test('move, turn, face and scale tweens of a static branch are not applied, with a warning', () async {
      final (scene, group, child) = setUpBranch('tweened');
      final other = Object3D()..name = 'tweened other';
      group.add(other);
      final game = Game(scene);

      late final List<Task> tasks;
      final logged = warnings(() {
        tasks = [
          game.move(child, Vector3(5, 0, 0), 1),
          game.turn(child, Euler(0, 1, 0), 1),
          game.face(other, Vector3(0, 0, 5), 1),
          game.scale(child, Vector3(2, 2, 2), 1),
        ];
        game.update(1);
      });

      expect(logged, hasLength(4));
      expect(logged.first, contains('"tweened child" is in a static branch; its move tween is not applied'));
      expect(child.position.x, 1);
      expect(child.quaternion.w, 1);
      expect(other.quaternion.w, 1);
      expect(child.scale.x, 1);

      for (final task in tasks) {
        expect(await task.done, isFalse);
      }
    });

    test('copy and clone keep static', () {
      final object = Object3D()..static = true;
      expect(object.clone().static, isTrue);
      expect(Object3D().copy(object).static, isTrue);
    });
  });
}
