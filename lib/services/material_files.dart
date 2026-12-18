import 'package:flutter/services.dart';

typedef Attachment = ({String name, String key, int size});

class MaterialFiles {
  static const _channel = MethodChannel('studyflow/materials');

  static Future<Attachment?> pick() async {
    final data = await _channel.invokeMapMethod<String, dynamic>('pick');
    if (data == null) return null;
    return (
      name: data['name'] as String,
      key: data['key'] as String,
      size: data['size'] as int,
    );
  }

  static Future<void> open(String key) =>
      _channel.invokeMethod<void>('open', key);
  static Future<void> remove(String key) =>
      _channel.invokeMethod<void>('remove', key);
}
