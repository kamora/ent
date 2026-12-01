// Renders the scenarios of fixtures/audio/*.json and compares them with Chrome's rendering of the same graphs
// (tool/reference/audio/render.mjs): the output sample for sample, the sources that ended and the values read.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ent/ent.dart';
import 'package:ent_audio/ent_audio.dart';
import 'package:test/test.dart';

final _root = '../../fixtures/audio';

/// Sample i of channel c of a scenario's buffer, as render.mjs fills it.
double signal(int c, int i) => ((i * 7919 + c * 104729) % 2003) / 1001.5 - 1;

/// Sample i of a triangle wave of [period] frames, as render.mjs fills it.
double triangle(int period, int i) => ((i % period) / period * 4 - 2).abs() - 1;

/// What a scenario's analyses returned, one after another.
class Spectra {
  final bytes = <int>[];
  final decibels = <double>[];
  final bins = <int>[];
}

/// Renders [scenario] and returns its channels, the sources that ended, the parameter values it read and its analyses.
Future<(List<Float32List>, Set<String>, List<double>, Spectra)> run(
  Map<String, dynamic> doc,
  Map<String, dynamic> scenario,
) async {
  final rate = doc['rate'] as int;
  final context = NativeAudioContext.offline(sampleRate: rate, channels: doc['channels'] as int);

  double time(Object? frames) => (frames as num) / rate;
  final buffers = <String, AudioBuffer>{};
  final nodes = <String, AudioNode>{};
  final ended = <String>{};
  final values = <double>[];
  final spectra = Spectra();

  for (final MapEntry(:key, :value) in (scenario['buffers'] as Map<String, dynamic>).entries) {
    final b = value as Map<String, dynamic>;
    final buffer = context.createBuffer(b['channels'] as int, b['length'] as int, b['rate'] as int);

    for (var c = 0; c < buffer.numberOfChannels; c++) {
      final data = buffer.getChannelData(c);

      for (var i = 0; i < buffer.length; i++) {
        final wave = b['wave'] as int?;

        data[i] = (b['fill'] as num?)?.toDouble() ?? (wave != null ? triangle(wave, i) : signal(c, i));
      }
    }

    buffers[key] = buffer;
  }

  AudioParam param(Object? node, Object? name) {
    return switch ((node, name)) {
      (PannerNode node, 'positionX') => node.positionX,
      (PannerNode node, 'positionY') => node.positionY,
      (PannerNode node, 'positionZ') => node.positionZ,
      (PannerNode node, 'orientationX') => node.orientationX,
      (PannerNode node, 'orientationY') => node.orientationY,
      (PannerNode node, 'orientationZ') => node.orientationZ,
      (AudioContextListener node, 'positionX') => node.positionX,
      (AudioContextListener node, 'positionY') => node.positionY,
      (AudioContextListener node, 'positionZ') => node.positionZ,
      (AudioContextListener node, 'forwardX') => node.forwardX,
      (AudioContextListener node, 'forwardY') => node.forwardY,
      (AudioContextListener node, 'forwardZ') => node.forwardZ,
      (AudioContextListener node, 'upX') => node.upX,
      (AudioContextListener node, 'upY') => node.upY,
      (AudioContextListener node, 'upZ') => node.upZ,
      (GainNode node, 'gain') => node.gain,
      (AudioBufferSourceNode node, 'playbackRate') => node.playbackRate,
      (AudioBufferSourceNode node, 'detune') => node.detune,
      _ => throw ArgumentError('no parameter $name'),
    }!;
  }

  final channels = <Float32List>[for (var c = 0; c < context.channels; c++) Float32List(scenario['frames'] as int)];
  var rendered = 0;

  void render(int to) {
    final out = context.render(to - rendered);

    for (var c = 0; c < channels.length; c++) {
      channels[c].setAll(rendered, out[c]);
    }

    rendered = to;
  }

  for (final op in (scenario['ops'] as List).cast<List<dynamic>>()) {
    if (op[0] == 'at') {
      render(op[1] as int);
      continue;
    }

    final name = op[1] as String;
    final args = op.sublist(2);
    final Object? node = name == 'listener' ? context.listener : nodes[name];
    final source = node is AudioBufferSourceNode ? node : null;

    switch (op[0]) {
      case 'source':
        final source = context.createBufferSource();

        if (args[0] != null) {
          source.buffer = buffers[args[0]];
        }

        source.onended = () => ended.add(name);
        nodes[name] = source;
      case 'gain':
        nodes[name] = context.createGain();
      case 'panner':
        nodes[name] = context.createPanner();
      case 'analyser':
        nodes[name] = context.createAnalyser();
      case 'analyse':
        final analyser = node! as AnalyserNode;
        final bytes = Uint8List(analyser.frequencyBinCount);
        final decibels = Float32List(analyser.frequencyBinCount);

        analyser
          ..getByteFrequencyData(bytes)
          ..getFloatFrequencyData(decibels);
        spectra.bytes.addAll(bytes);
        spectra.decibels.addAll(decibels);
        spectra.bins.add(analyser.frequencyBinCount);
      case 'attr' when node is AnalyserNode:
        final value = args[1] as num;

        switch (args[0]) {
          case 'fftSize':
            node.fftSize = value.toInt();
          case 'smoothingTimeConstant':
            node.smoothingTimeConstant = value.toDouble();
          case 'minDecibels':
            node.minDecibels = value.toDouble();
          case 'maxDecibels':
            node.maxDecibels = value.toDouble();
        }
      case 'attr':
        final panner = node! as PannerNode;
        final value = args[1];

        switch (args[0]) {
          case 'panningModel':
            panner.panningModel = value as String;
          case 'distanceModel':
            panner.distanceModel = value as String;
          case 'refDistance':
            panner.refDistance = (value as num).toDouble();
          case 'maxDistance':
            panner.maxDistance = (value as num).toDouble();
          case 'rolloffFactor':
            panner.rolloffFactor = (value as num).toDouble();
          case 'coneInnerAngle':
            panner.coneInnerAngle = (value as num).toDouble();
          case 'coneOuterAngle':
            panner.coneOuterAngle = (value as num).toDouble();
          case 'coneOuterGain':
            panner.coneOuterGain = (value as num).toDouble();
        }
      case 'set':
        switch (args[0]) {
          case 'loop':
            source!.loop = args[1] as bool;
          case 'loopStart':
            source!.loopStart = time(args[1]);
          case 'loopEnd':
            source!.loopEnd = time(args[1]);
        }
      case 'param':
        param(node, args[0]).value = (args[1] as num).toDouble();
      case 'ramp':
        param(node, args[0]).linearRampToValueAtTime((args[1] as num).toDouble(), time(args[2]));
      case 'target':
        param(node, args[0]).setTargetAtTime((args[1] as num).toDouble(), time(args[2]), time(args[3]));
      case 'read':
        values.add(param(node, args[0]).value);
      case 'connect':
        (node! as AudioNode).connect(args.isEmpty ? context.destination : nodes[args[0]]!);
      case 'start':
        final times = args.map(time).toList();

        switch (times.length) {
          case 0:
            source!.start();
          case 1:
            source!.start(times[0]);
          case 2:
            source!.start(times[0], times[1]);
          default:
            source!.start(times[0], times[1], times[2]);
        }
      case 'stop':
        source!.stop(time(args[0]));
    }
  }

  render(scenario['frames'] as int);

  await Future<void>.delayed(Duration.zero);
  context.close();

  return (channels, ended, values, spectra);
}

void main() {
  for (final file in ['sources', 'params', 'panner', 'analyser', 'hrtf', 'hrtf_44100']) {
    group(file, () {
      compare(file);
    });
  }
}

/// One test per scenario of fixtures/audio/[file].json.
void compare(String file) {
  final doc = jsonDecode(File('$_root/$file.json').readAsStringSync()) as Map<String, dynamic>;
  final meta = jsonDecode(File('$_root/$file/meta.json').readAsStringSync()) as Map<String, dynamic>;

  for (final MapEntry(:key, :value) in (doc['scenarios'] as Map<String, dynamic>).entries) {
    test(key, () async {
      final scenario = value as Map<String, dynamic>;
      final frames = scenario['frames'] as int;
      final expected = File('$_root/$file/$key.f32').readAsBytesSync().buffer.asFloat32List();
      final (channels, ended, values, spectra) = await run(doc, scenario);
      var worst = 0.0;
      var at = '';

      for (var c = 0; c < channels.length; c++) {
        for (var i = 0; i < frames; i++) {
          final d = (channels[c][i] - expected[c * frames + i]).abs();

          if (d > worst) {
            worst = d;
            at = 'channel $c frame $i: ${channels[c][i]} vs ${expected[c * frames + i]}';
          }
        }
      }

      var energy = 0.0;
      var error = 0.0;

      for (var c = 0; c < channels.length; c++) {
        for (var i = 0; i < frames; i++) {
          energy += expected[c * frames + i] * expected[c * frames + i];
          error += (channels[c][i] - expected[c * frames + i]) * (channels[c][i] - expected[c * frames + i]);
        }
      }

      final decibels = 10 * math.log(error / energy) / math.ln10;
      expect(ended, (meta['ended'][key] as List).toSet());
      expect(values, meta['values'][key]);
      expect(spectra.bins, meta['bins'][key] ?? []);

      if (spectra.bins.isNotEmpty) {
        final bytes = File('$_root/$file/$key.u8').readAsBytesSync();
        final decibels = File('$_root/$file/$key.db.f32').readAsBytesSync().buffer.asFloat32List();

        expect(spectra.bytes, bytes);

        // The FFT's rounding is not Chrome's (its FFT is another, in 32-bit floats), which shows only far below the
        // bytes' range: from -128 dB down, at magnitudes of 1e-7 and less. Above -100 dB the decibels agree closely.
        for (var i = 0; i < decibels.length; i++) {
          if (decibels[i] > -100) {
            expect(spectra.decibels[i], closeTo(decibels[i], 1e-3), reason: 'bin $i');
          } else {
            expect(spectra.decibels[i].isFinite, decibels[i].isFinite, reason: 'bin $i');
          }
        }
      }

      // HRTF convolves through FFTs, and the FFT is not Chrome's (its is a Rust FFT in 32-bit floats): the output
      // differs by the FFTs' rounding, 120 to 135 dB below the signal, which computing ours in 32-bit floats moves by
      // up to 10 dB either way. Everything else equals Chrome's sample for sample.
      if (file.startsWith('hrtf')) {
        expect(decibels, lessThan(-110), reason: 'worst $worst at $at');
      } else {
        expect(worst, 0, reason: at);
      }
    });
  }
}
