import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'azkar_models.dart';

class AzkarRepository {
  const AzkarRepository();

  Future<AzkarDataset> loadDataset() async {
    final raw = await rootBundle.loadString('assets/data/azkar.json');
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return AzkarDataset.fromJson(map);
  }
}
