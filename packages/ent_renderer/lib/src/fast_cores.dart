// Keeps the thread that runs an EntView's frames on the phone's fastest cores, on Android only
// ([GpuRenderer.preferFastCores]). Android's scheduler mostly runs that thread on the efficient cores of a phone that
// mixes two kinds, where the same frame takes about twice as long (a Galaxy A22: ~20 ms of renderer work on cores
// 0–5, ~10 on cores 6–7).

import 'dart:ffi';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;

/// The cores to keep a thread on, given each core's max clock: those of the highest clock, with the next clock's added
/// until there are at least two, so one fast core is never left to do all the work alone. Empty when every core has
/// the same clock (nothing to choose).
@visibleForTesting
List<int> fastestCores(Map<int, int> clocks) {
  final tiers = clocks.values.toSet().toList()..sort((a, b) => b.compareTo(a));

  if (tiers.length < 2) {
    return [];
  }

  final cores = <int>[];

  for (final tier in tiers) {
    cores.addAll([
      for (final MapEntry(:key, :value) in clocks.entries)
        if (value == tier) key,
    ]);

    if (cores.length >= 2) {
      break;
    }
  }

  return cores..sort();
}

/// Holds the calling thread on the fastest cores while at least one holder wants it; the last release gives the
/// thread back the cores it had. Does nothing off Android, on a phone whose cores are all alike, or when the system
/// refuses.
class FastCores {
  FastCores._();

  static int _holders = 0;

  // Whether the thread's cores were changed, so the last release gives back the ones in [_sets]' first half.
  static bool _held = false;

  static final _libc = DynamicLibrary.open('libc.so');

  // sched_getaffinity and sched_setaffinity for the calling thread (pid 0).
  static final _get = _libc
      .lookupFunction<Int32 Function(Int32, Size, Pointer<Uint64>), int Function(int, int, Pointer<Uint64>)>(
        'sched_getaffinity',
        isLeaf: true,
      );

  static final _set = _libc
      .lookupFunction<Int32 Function(Int32, Size, Pointer<Uint64>), int Function(int, int, Pointer<Uint64>)>(
        'sched_setaffinity',
        isLeaf: true,
      );

  // Two cpu_set_t of 1024 bits each, never freed: the cores before the first hold, then the fast ones.
  static final Pointer<Uint64> _sets = _libc
      .lookupFunction<Pointer<Uint64> Function(Size, Size), Pointer<Uint64> Function(int, int)>('calloc', isLeaf: true)
      .call(2, _bytes);

  static const _bytes = 128;

  /// Keeps the calling thread on the fastest cores, from the first holder on.
  static void hold() {
    _holders += 1;

    if (_holders > 1) {
      return;
    }

    if (!Platform.isAndroid) {
      return;
    }

    final cores = fastestCores(_clocks());

    if (cores.isEmpty) {
      return;
    }

    if (_sets == nullptr) {
      return;
    }

    if (_get(0, _bytes, _sets) != 0) {
      return;
    }

    final fast = (_sets + _bytes ~/ 8).asTypedList(_bytes ~/ 8)..fillRange(0, _bytes ~/ 8, 0);

    for (final core in cores) {
      fast[core ~/ 64] |= 1 << (core % 64);
    }

    if (_set(0, _bytes, _sets + _bytes ~/ 8) != 0) {
      return;
    }

    _held = true;
  }

  /// Gives the thread back its cores once the last holder has released it.
  static void release() {
    _holders -= 1;

    if (_holders > 0) {
      return;
    }

    if (!_held) {
      return;
    }

    _set(0, _bytes, _sets);
    _held = false;
  }

  // Each core's max clock in kHz, read from cpufreq; cores without one are left out.
  static Map<int, int> _clocks() {
    final clocks = <int, int>{};

    for (var core = 0; core < 1024; core++) {
      if (!Directory('/sys/devices/system/cpu/cpu$core').existsSync()) {
        break;
      }

      // An offline core may have no cpufreq.
      final file = File('/sys/devices/system/cpu/cpu$core/cpufreq/cpuinfo_max_freq');

      if (!file.existsSync()) {
        continue;
      }

      final clock = int.tryParse(file.readAsStringSync().trim());

      if (clock != null) {
        clocks[core] = clock;
      }
    }

    return clocks;
  }
}
