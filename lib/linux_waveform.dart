import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

// Loaded lazily and only on Linux. The UI and worker isolates both open the
// bundled library. Only the integer address crosses the isolate boundary.
final _library = DynamicLibrary.open(
  p.join(
    p.dirname(Platform.resolvedExecutable),
    'lib',
    'libhello_res_waveform.so',
  ),
);
final _newJob = _library
    .lookupFunction<Pointer<Void> Function(), Pointer<Void> Function()>(
      'waveform_new',
    );
final _cancel = _library
    .lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>(
      'waveform_cancel',
    );
final _free = _library
    .lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>(
      'waveform_free',
    );
final _analyze = _library
    .lookupFunction<
      Pointer<Double> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Size>),
      Pointer<Double> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Size>)
    >('waveform_analyze');

Float64List? _decode((int, String) request) => using((arena) {
  final length = arena<Size>();
  final data = _analyze(
    Pointer<Void>.fromAddress(request.$1),
    request.$2.toNativeUtf8(allocator: arena),
    length,
  );
  if (data == nullptr) return null;
  // Rust owns the slice. Copy before returning to the UI and freeing the job.
  return Float64List.fromList(data.asTypedList(length.value));
});

class LinuxWaveform {
  Pointer<Void>? _active;

  Future<Float64List?> analyze(String path) async {
    final job = _active = _newJob();
    try {
      return await compute(_decode, (job.address, path));
    } finally {
      if (_active == job) _active = null;
      _free(job);
    }
  }

  void cancel() {
    final job = _active;
    if (job != null) _cancel(job);
  }
}
