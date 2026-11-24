import 'package:flutter_test/flutter_test.dart';
import 'package:pacemaker/core/conditions.dart';

void main() {
  const nw = Conditions(
    windFromDeg: 315,
    wind: WindStrength.medium,
    depth: WaterDepth.deep,
  );

  test('headwind, tailwind or crosswind relative to travel', () {
    // Water test: legs at ~316° and ~136°.
    expect(nw.effectFor(316), WindEffect.headwind); // paddling into the NW
    expect(nw.effectFor(136), WindEffect.tailwind);
    expect(nw.effectFor(45), WindEffect.crosswind);
    expect(nw.effectFor(null), isNull);
    // Still or unset wind has no effect.
    expect(
      const Conditions(windFromDeg: 0, wind: WindStrength.still).effectFor(0),
      isNull,
    );
    expect(const Conditions(wind: WindStrength.strong).effectFor(0), isNull);
  });

  test('describes and round-trips', () {
    expect(nw.describe(), 'Medium wind from NW · deep water');
    expect(
      const Conditions(
        wind: WindStrength.still,
        depth: WaterDepth.shallow,
      ).describe(),
      'Still · shallow water',
    );
    final back = Conditions.fromJson(nw.toJson())!;
    expect(back.windFromDeg, 315);
    expect(back.wind, WindStrength.medium);
    expect(back.depth, WaterDepth.deep);
    expect(Conditions.fromJson(const Conditions().toJson()), isNull);
    expect(Conditions.fromJson('junk'), isNull);
  });

  test('different conditions make a different set signature', () {
    expect(
      nw.signature,
      isNot(nw.copyWith(wind: WindStrength.strong).signature),
    );
    expect(nw.signature, isNot(nw.copyWith(clearWindFrom: true).signature));
  });
}
