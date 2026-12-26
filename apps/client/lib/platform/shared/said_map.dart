import 'dart:convert';

/// What another program has said in JSON. That may be anything, and is empty when it is nothing that has names.
Map<String, Object?> readMap(String said) {
  try {
    return switch (jsonDecode(said)) {
      final Map<String, Object?> map => map,
      _ => const {},
    };
  } on FormatException {
    return const {};
  }
}
