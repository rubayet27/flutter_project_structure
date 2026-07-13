import 'package:flutter/material.dart';

import 'app initializer/my_app.dart';
import 'core/api base/api_helper/api_helper.dart';

void main() {
  ApiHelper.setup();
  runApp(const MyApp());
}